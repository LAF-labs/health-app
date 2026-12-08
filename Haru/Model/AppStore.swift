import Foundation
import Observation

/// Single source of truth: settings, hand logs, and the Apple Health cache.
@MainActor
@Observable
final class AppStore {
    var settings: AppSettings { didSet { save(); onSettingsChange?() } }
    private(set) var logs: [String: DayLog] { didSet { save(); onDataChange?() } }
    private(set) var health: [String: HealthDay] { didSet { save(); onDataChange?() } }

    /// Bumps when the calendar day rolls over so views recompute "today".
    var today = Calendar.current.startOfDay(for: .now)

    @ObservationIgnored var onSettingsChange: (() -> Void)?
    @ObservationIgnored var onDataChange: (() -> Void)?
    @ObservationIgnored weak var healthService: HealthService?
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private let url: URL
    @ObservationIgnored private let inMemory: Bool

    init(inMemory: Bool = false) {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        url = dir.appendingPathComponent("haru-state.json")
        self.inMemory = inMemory
        var state = PersistedState()
        if !inMemory, let data = try? Data(contentsOf: url) {
            if let decoded = try? JSONDecoder().decode(PersistedState.self, from: data) {
                state = decoded
            } else {
                // Keep the unreadable file rather than overwrite it on the next save.
                let backup = dir.appendingPathComponent("haru-state-\(Int(Date().timeIntervalSince1970)).broken.json")
                try? FileManager.default.copyItem(at: url, to: backup)
            }
        }
        settings = state.settings
        logs = state.logs
        health = state.health
    }

    private func save() {
        if inMemory { return }
        saveTask?.cancel()
        let snapshot = PersistedState(settings: settings, logs: logs, health: health)
        let url = url
        saveTask = Task.detached(priority: .utility) {
            try? await Task.sleep(nanoseconds: 300_000_000)
            if Task.isCancelled { return }
            if let data = try? JSONEncoder().encode(snapshot) {
                try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            }
        }
    }

    // MARK: Days

    var calendar: Calendar { Calendar.current }

    func refreshToday() {
        let d = calendar.startOfDay(for: .now)
        if d != today { today = d; onDataChange?() }
    }

    func log(_ day: Date) -> DayLog { logs[DayKey.of(day)] ?? DayLog() }
    func healthDay(_ day: Date) -> HealthDay { health[DayKey.of(day)] ?? HealthDay() }

    private func mutate(_ day: Date, _ body: (inout DayLog) -> Void) {
        let key = DayKey.of(day)
        var l = logs[key] ?? DayLog()
        body(&l)
        logs[key] = l
    }

    func setHealth(_ days: [String: HealthDay]) {
        var next = health
        for (k, v) in days { next[k] = v }
        if next != health { health = next }
    }

    /// Never empty: the wheel and pager need at least one routine.
    var enabledIDs: [RoutineID] {
        let on = RoutineID.allCases.filter { settings.isOn($0) }
        return on.isEmpty ? [.water] : on
    }

    // MARK: Actions

    @discardableResult
    func addWater(_ ml: Int) -> WaterEntry {
        let entry = WaterEntry(ml: ml, date: .now)
        mutate(today) { $0.water.append(entry) }
        healthService?.saveWater(entry)
        return entry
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

    func undoLastWater() {
        guard let last = log(today).water.last else { return }
        mutate(today) { $0.water.removeLast() }
        healthService?.deleteWater(last)
    }

    @discardableResult
    func addRun(km: Double, seconds: Double, at date: Date) -> RunEntry {
        let entry = RunEntry(km: km, seconds: seconds, date: date)
        mutate(date) { $0.runs.append(entry) }
        if settings.healthOn(.run) { healthService?.saveRun(entry) }
        return entry
    }

    /// Negative minutes undo an earlier log.
    func addWorkout(minutes: Double) {
        mutate(today) { $0.workoutMinutes = max(0, $0.workoutMinutes + minutes) }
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
        mutate(day) { $0.sleep = window }
        if settings.healthOn(.sleep) { healthService?.saveSleep(window) }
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
        log(day).workoutMinutes + (settings.healthOn(.workout) ? healthDay(day).workoutMinutes : 0)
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
        min(1, value(id, day) / max(0.0001, goal(id)))
    }

    /// 0 nothing, 1 some, 2 goal met. Days in the future return -1.
    func level(_ id: RoutineID, _ day: Date) -> Int {
        if day > today { return -1 }
        let v = value(id, day)
        if v <= 0 { return 0 }
        return v >= goal(id) - 0.0001 ? 2 : 1
    }
}
