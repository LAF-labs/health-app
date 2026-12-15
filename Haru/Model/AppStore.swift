import Foundation
import HaruCore
import Observation
import UIKit

/// Single source of truth: settings, hand logs, and the Apple Health cache.
@MainActor
@Observable
final class AppStore {
    var settings: AppSettings { didSet { save(); onSettingsChange?() } }
    private(set) var logs: [Day: DayLog] { didSet { save(); onDataChange?() } }
    private(set) var health: [Day: HealthDay] { didSet { save(); onDataChange?() } }

    /// Where "now" comes from: the system clock, or a pinned one for tests and screenshots.
    @ObservationIgnored let clock: AppClock

    /// Bumps when the calendar day rolls over so views recompute "today".
    var today: Date

    /// Settings → Language. Kept in UserDefaults, not the saved state: words are needed before the
    /// state file can be read (prewarm before the first unlock).
    var language: AppLanguage = .saved {
        didSet {
            guard language != oldValue else { return }
            Lang.apply(language)
            // Reminders already scheduled carry their words: schedule them again in the new language.
            onSettingsChange?()
        }
    }

    /// The Apple Health access sheet has been answered (on this launch or an earlier one). Read access
    /// itself stays hidden by HealthKit; see `healthSilent`.
    var healthAsked = false

    /// Settings → Haptics.
    var haptics: Bool = Haptics.saved { didSet { Haptics.enabled = haptics } }

    @ObservationIgnored var onSettingsChange: (() -> Void)?
    @ObservationIgnored var onDataChange: (() -> Void)?
    /// Something was logged by hand (not an Apple Health delivery).
    @ObservationIgnored var onHandLog: (() -> Void)?
    @ObservationIgnored weak var healthService: HealthService?
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private let url: URL
    @ObservationIgnored private let inMemory: Bool
    /// The saved file exists but could not be read yet: the app was started (prewarmed or woken by
    /// Apple Health) before the first unlock after a restart. Nothing is saved until it is read, so
    /// the empty state in memory never overwrites the person's history.
    @ObservationIgnored private(set) var storageBlocked = false

    init(inMemory: Bool = false, clock: AppClock = .system) {
        let dir = URL.applicationSupportDirectory
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        } catch {
            Log.storage.error("cannot create the app support folder: \(error)")
        }
        url = dir.appendingPathComponent("haru-state.json")
        self.inMemory = inMemory
        self.clock = clock
        today = Calendar.current.startOfDay(for: clock.now)
        var state = PersistedState()
        var blocked = false
        if !inMemory {
            switch Self.load(url) {
            case .loaded(let decoded): state = decoded
            case .unreadable: blocked = true
            case .missing: break
            }
        }
        settings = state.settings
        logs = state.logs
        health = state.health
        storageBlocked = blocked
        if blocked {
            NotificationCenter.default.addObserver(forName: UIApplication.protectedDataDidBecomeAvailableNotification,
                                                   object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.reloadIfBlocked() }
            }
        }
    }

    private enum Loaded { case loaded(PersistedState), unreadable, missing }

    private static func load(_ url: URL) -> Loaded {
        guard FileManager.default.fileExists(atPath: url.path) else { return .missing }
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            // Expected before the first unlock after a restart; retried when protected data arrives.
            Log.storage.notice("saved state not readable yet: \(error)")
            return .unreadable
        }
        do {
            return .loaded(try JSONDecoder().decode(PersistedState.self, from: data))
        } catch {
            Log.storage.fault("saved state does not decode, keeping a backup: \(error)")
        }
        // Keep the undecodable file rather than overwrite it on the next save.
        let backup = url.deletingLastPathComponent()
            .appendingPathComponent("haru-state-\(Int(Date().timeIntervalSince1970)).broken.json")
        do {
            try FileManager.default.copyItem(at: url, to: backup)
        } catch {
            Log.storage.fault("cannot back up the undecodable state: \(error)")
        }
        return .missing
    }

    /// Reads the saved file once protected data is available, if it could not be read at launch.
    func reloadIfBlocked() {
        guard storageBlocked else { return }
        let result = Self.load(url)
        if case .unreadable = result { return }
        storageBlocked = false
        guard case .loaded(let saved) = result else { return }
        // Apple Health days read while blocked are newer than the saved cache.
        var mergedHealth = saved.health
        for (k, v) in health { mergedHealth[k] = v }
        settings = saved.settings
        logs = saved.logs
        health = mergedHealth
    }

    private func save() {
        if inMemory || storageBlocked { return }
        saveTask?.cancel()
        generation += 1
        let snapshot = PersistedState(settings: settings, logs: logs, health: health)
        let url = url, gen = generation
        saveTask = Task.detached(priority: .utility) {
            try? await Task.sleep(nanoseconds: 300_000_000)
            if Task.isCancelled { return }
            Self.writer.write(snapshot, generation: gen, to: url)
        }
    }

    /// Counts every change, so a slow write of an older snapshot can never land after a newer one.
    @ObservationIgnored private var generation = 0
    nonisolated private static let writer = StateWriter()

    /// Writes now, without the debounce: the app is going to the background and may be
    /// suspended or killed before a pending save runs.
    func flush() {
        if inMemory || storageBlocked { return }
        saveTask?.cancel()
        saveTask = nil
        generation += 1
        Self.writer.write(PersistedState(settings: settings, logs: logs, health: health), generation: generation, to: url)
    }

    // MARK: Data

    /// Settings → Erase all records: every hand log and the Apple Health cache. Settings stay, and
    /// Apple Health keeps its own data, which is read again.
    func eraseHistory() {
        logs = [:]
        health = [:]
        healthService?.refreshSoon(days: 60)
        Log.storage.notice("history erased from Settings")
    }

    /// Every day with anything on it, as CSV, one row a day, oldest first. Values are what the app
    /// shows: hand logs plus Apple Health where it is on.
    func exportCSV() -> String {
        var rows = ["date,water_ml,sleep_min,steps,run_km,run_min,workout_min,routines_done"]
        let days = Set(logs.keys).union(health.keys).sorted()
        let habitIDs = Set(settings.habits.map(\.id))
        for day in days {
            let d = day.start()
            let done = log(d).habitsDone.intersection(habitIDs).count
            let cols: [String] = [
                day.key,
                "\(waterML(d))",
                "\(Int(sleepMinutes(d).rounded()))",
                "\(Int(steps(d).rounded()))",
                String(format: "%.2f", runKm(d)),
                "\(Int((runSeconds(d) / 60).rounded()))",
                "\(Int(workoutMinutes(d).rounded()))",
                "\(done)",
            ]
            rows.append(cols.joined(separator: ","))
        }
        return rows.joined(separator: "\n") + "\n"
    }

    // MARK: Days

    var calendar: Calendar { Calendar.current }

    func refreshToday() {
        let d = calendar.startOfDay(for: clock.now)
        if d != today { today = d; onDataChange?() }
    }

    func log(_ day: Date) -> DayLog { logs[Day(day)] ?? DayLog() }
    func healthDay(_ day: Date) -> HealthDay { health[Day(day)] ?? HealthDay() }

    private func mutate(_ day: Date, _ body: (inout DayLog) -> Void) {
        let key = Day(day)
        var l = logs[key] ?? DayLog()
        body(&l)
        logs[key] = l
        onHandLog?()
    }

    func setHealth(_ days: [Day: HealthDay]) {
        var next = health
        for (k, v) in days { next[k] = v }
        if next != health { health = next }
    }

    /// The first day with anything in it, hand-logged or from Apple Health (today when there is none).
    /// Days before it are before the person started: no "missed" ring, and not in averages.
    var firstDay: Date {
        let logged = logs.compactMap { k, l in l.isEmpty ? nil : k }
        let measured = health.compactMap { k, h in h.hasData ? k : nil }
        guard let first = (logged + measured).min() else { return today }
        return min(first.start(), today)
    }

    /// Never empty: the wheel and pager need at least one routine.
    var enabledIDs: [RoutineID] {
        let on = settings.enabledIDs
        return on.isEmpty ? [.water] : on
    }

    // MARK: Actions

    @discardableResult
    func addWater(_ ml: Int) -> WaterEntry {
        assert(ml > 0, "water amounts are positive")
        refreshToday()
        let entry = WaterEntry(ml: ml, date: clock.now)
        mutate(today) { $0.water.append(entry) }
        healthService?.saveWater(entry)
        return entry
    }

    /// A glass forgotten on an earlier day (from the calendar), dated at this time of day on that day.
    @discardableResult
    func addWater(_ ml: Int, on day: Date) -> WaterEntry {
        let entry = WaterEntry(ml: ml, date: sameTime(on: day))
        mutate(day) { $0.water.append(entry) }
        healthService?.saveWater(entry)
        return entry
    }

    /// Now's wall-clock time on `day`, or now itself when `day` is today (never in the future).
    private func sameTime(on day: Date) -> Date {
        refreshToday()
        if calendar.isDate(day, inSameDayAs: today) { return clock.now }
        let minutes = calendar.component(.hour, from: clock.now) * 60 + calendar.component(.minute, from: clock.now)
        return min(clock.now, calendar.at(minutes: minutes, on: day))
    }

    /// Removes one specific drink, even if the day has rolled over since it was logged.
    func removeWater(_ entry: WaterEntry) {
        mutate(entry.date) { $0.water.removeAll { $0.id == entry.id } }
        healthService?.deleteWater(entry)
    }

    /// Adds a past entry without touching Apple Health (demo data only).
    func injectWater(_ entry: WaterEntry, on day: Date) {
        mutate(day) { $0.water.append(entry) }
    }

    @discardableResult
    func addRun(km: Double, seconds: Double, at date: Date) -> RunEntry {
        assert(km > 0 && seconds > 0, "a run has a distance and a time")
        let entry = RunEntry(km: km, seconds: seconds, date: date)
        mutate(date) { $0.runs.append(entry) }
        if settings.healthOn(.run) { healthService?.saveRun(entry) }
        return entry
    }

    @discardableResult
    func addWorkout(minutes: Int) -> WorkoutEntry {
        assert(minutes > 0, "workout minutes are positive")
        refreshToday()
        let entry = WorkoutEntry(minutes: minutes, date: clock.now)
        mutate(today) { $0.workouts.append(entry) }
        return entry
    }

    /// Minutes forgotten on an earlier day (from the calendar).
    @discardableResult
    func addWorkout(minutes: Int, on day: Date) -> WorkoutEntry {
        let entry = WorkoutEntry(minutes: minutes, date: sameTime(on: day))
        mutate(day) { $0.workouts.append(entry) }
        return entry
    }

    /// Removes one specific log, even if the day has rolled over since.
    func removeWorkout(_ entry: WorkoutEntry) {
        mutate(entry.date) { $0.workouts.removeAll { $0.id == entry.id } }
    }

    func removeRun(_ run: RunEntry) {
        mutate(run.date) { $0.runs.removeAll { $0.id == run.id } }
        healthService?.deleteRun(run)
    }

    func toggleHabit(_ habit: Habit, on day: Date) {
        mutate(day) { l in
            if l.habitsDone.contains(habit.id) { l.habitsDone.remove(habit.id) } else { l.habitsDone.insert(habit.id) }
        }
    }

    func setSleep(_ window: SleepWindow, for day: Date) {
        assert(window.end > window.start, "a night ends after it starts")
        mutate(day) { $0.sleep = window }
        if settings.healthOn(.sleep) { healthService?.saveSleep(window) }
    }

    /// Undo of an adjustment: back to the earlier one, or to none (Apple Health's own value shows again).
    func restoreSleep(_ window: SleepWindow?, for day: Date) {
        let current = log(day).sleep
        mutate(day) { $0.sleep = window }
        guard settings.healthOn(.sleep) else { return }
        if let window { healthService?.saveSleep(window) } else if let current { healthService?.deleteSleep(current) }
    }

    /// Apple Health is switched on for this routine and the access sheet was answered, yet Apple Health
    /// has never given it a single value. HealthKit never says whether reading was refused, but an
    /// iPhone counts steps by itself, so for steps this almost always means access was turned off.
    func healthSilent(_ id: RoutineID) -> Bool {
        guard settings.healthOn(id), healthAsked else { return false }
        switch id {
        case .walk: return !health.values.contains { $0.steps > 0 }
        case .sleep: return !health.values.contains { $0.sleepMinutes > 0 }
        case .run: return !health.values.contains { $0.runKm > 0 }
        case .workout: return !health.values.contains { $0.activeMinutes > 0 }
        case .water, .routine: return false
        }
    }

    // MARK: Values (hand logs + Apple Health)

    func waterML(_ day: Date) -> Int { log(day).water.reduce(0) { $0 + $1.ml } }

    func sleep(_ day: Date) -> SleepWindow? {
        if let manual = log(day).sleep { return manual }
        return settings.healthOn(.sleep) ? healthDay(day).sleep : nil
    }

    func sleepMinutes(_ day: Date) -> Double {
        if let manual = log(day).sleep { return manual.minutes }
        return settings.healthOn(.sleep) ? healthDay(day).sleepMinutes : 0
    }

    func steps(_ day: Date) -> Double { settings.healthOn(.walk) ? healthDay(day).steps : 0 }

    func runKm(_ day: Date) -> Double {
        log(day).runs.reduce(0) { $0 + $1.km } + (settings.healthOn(.run) ? healthDay(day).runKm : 0)
    }

    func runSeconds(_ day: Date) -> Double {
        log(day).runs.reduce(0) { $0 + $1.seconds } + (settings.healthOn(.run) ? healthDay(day).runSeconds : 0)
    }

    func workoutMinutes(_ day: Date) -> Double {
        log(day).workoutMinutes + (settings.healthOn(.workout) ? healthDay(day).activeMinutes : 0)
    }

    func habitsDone(_ day: Date) -> Int {
        let ids = Set(settings.habits.map(\.id))
        return log(day).habitsDone.intersection(ids).count
    }

    func value(_ id: RoutineID, _ day: Date) -> Double {
        switch id {
        case .water: Double(waterML(day))
        case .sleep: sleepMinutes(day)
        case .walk: steps(day)
        case .run: runKm(day)
        case .workout: workoutMinutes(day)
        case .routine: Double(habitsDone(day))
        }
    }

    func goal(_ id: RoutineID) -> Double {
        let g = settings.goals
        switch id {
        case .water: return Double(g.waterML)
        case .sleep: return Double(g.sleepMinutes)
        case .walk: return Double(g.steps)
        case .run: return g.runKm
        case .workout: return Double(g.workoutMinutes)
        case .routine: return Double(max(1, settings.habits.count))
        }
    }

    func progress(_ id: RoutineID, _ day: Date) -> Double {
        let g = goal(id)
        assert(g > 0, "goals are positive")
        return min(1, value(id, day) / max(0.0001, g))
    }

    func level(_ id: RoutineID, _ day: Date) -> Level {
        Level(value: day > today ? 0 : value(id, day), goal: goal(id), isFuture: day > today)
    }
}

/// Every save goes through one serial queue in order, and a snapshot older than the last one written
/// is dropped: a debounced write still encoding when the app flushes on its way to the background
/// cannot overwrite the newer state afterwards.
final class StateWriter: @unchecked Sendable {
    private let queue = DispatchQueue(label: "haru.state-writer", qos: .utility)
    private var written = 0   // only touched on `queue`

    func write(_ snapshot: PersistedState, generation: Int, to url: URL) {
        queue.sync {
            guard generation > written else { return }
            do {
                let data = try JSONEncoder().encode(snapshot)
                try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                written = generation
            } catch {
                Log.storage.error("save failed: \(error)")
            }
        }
    }
}
