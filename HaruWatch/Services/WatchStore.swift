import Foundation
import HaruCore
import HealthKit
import Observation
import WatchKit
import WidgetKit

/// Today on the watch: what the iPhone last sent, the taps it has not confirmed yet, and the steps and
/// workouts the watch itself can see. The iPhone keeps the records; this only ever holds one day.
@MainActor
@Observable
final class WatchStore {
    private(set) var memory: WatchMemory
    private var measured = HealthDay()
    private var measuredOn: Day?
    private(set) var today = Day(Date())
    /// The last glass or workout, while it can still be taken back.
    private(set) var undoable: WatchEvent?

    @ObservationIgnored var onTap: (() -> Void)?
    @ObservationIgnored private let demo: Bool
    @ObservationIgnored private let hk = HKHealthStore()
    @ObservationIgnored private let shared = UserDefaults(suiteName: WidgetShare.appGroup)
    @ObservationIgnored private var undoTask: Task<Void, Never>?

    @ObservationIgnored private var asked = false

    private static let key = "watchMemory"

    init(demo: Bool = false) {
        self.demo = demo
        memory = WatchMemory()
        if demo {
            memory.receive(WatchDemo.phone(on: today))
        } else if let data = shared?.data(forKey: Self.key) {
            do {
                memory = try JSONDecoder().decode(WatchMemory.self, from: data)
            } catch {
                Log.storage.error("saved day does not decode: \(error)")
            }
        }
    }

    // MARK: What shows

    var day: DayState { memory.state(on: today, measured: measuredOn == today ? measured : HealthDay()) }

    /// One page per routine that is on. Habits have no page until the iPhone has named them.
    var pages: [RoutineID] {
        let settings = day.settings
        let pages = settings.pages.filter { $0 != .routine || !settings.habits.isEmpty }
        return pages.isEmpty ? [.water] : pages
    }

    // MARK: Taps

    /// What a tap on + logs, in ml. Holding the button chooses another amount.
    static let glass = 100

    /// True when this glass reached the day's goal.
    @discardableResult
    func addWater(_ ml: Int = glass) -> Bool { log(.water(ml: ml), .water) }

    @discardableResult
    func addWorkout() -> Bool { log(.workout(minutes: day.settings.workoutAmount), .workout) }

    /// True when this was the last habit of the day.
    @discardableResult
    func toggle(_ habit: Habit) -> Bool {
        let done = !day.log.habitsDone.contains(habit.id)
        return tap(WatchEvent(date: Date(), kind: .habit(habit.id, done: done)), .routine) && done
    }

    func undo() {
        guard let event = undoable else { return }
        forgetUndo()
        tap(WatchEvent(date: Date(), kind: .undo(event.id)), .water)
    }

    private func log(_ kind: WatchEvent.Kind, _ id: RoutineID) -> Bool {
        let event = WatchEvent(date: Date(), kind: kind)
        let reached = tap(event, id)
        undoable = event
        undoTask?.cancel()
        undoTask = Task { [weak self] in
            // VoiceOver needs longer to reach Undo.
            try? await Task.sleep(for: .seconds(WKAccessibilityIsVoiceOverRunning() ? 12 : 5))
            if !Task.isCancelled { self?.undoable = nil }
        }
        return reached
    }

    /// Records a tap; true when it brought `id` to its goal.
    @discardableResult
    private func tap(_ event: WatchEvent, _ id: RoutineID) -> Bool {
        today = Day(Date())
        let before = day.progress(id)
        memory.add(event)
        save()
        onTap?()
        return before < 1 && day.progress(id) >= 1
    }

    private func turnDay() {
        let now = Day(Date())
        if now != today { today = now; forgetUndo() }
    }

    private func forgetUndo() {
        undoTask?.cancel()
        undoable = nil
    }

    // MARK: From the iPhone

    func receive(_ state: PhoneState) {
        guard memory.receive(state) else { return }
        // Often the first thing to happen after midnight, with the app still in memory from yesterday.
        turnDay()
        // The watch speaks the language chosen on the iPhone.
        let before = Lang.code
        if let language = AppLanguage(rawValue: state.language) { Lang.apply(language) }
        save()
        // The names of the ready-made widgets follow it too.
        if Lang.code != before { WidgetCenter.shared.invalidateConfigurationRecommendations() }
    }

    private func save() {
        guard !demo else { return publish() }
        do {
            shared?.set(try JSONEncoder().encode(memory), forKey: Self.key)
        } catch {
            Log.storage.error("day not saved: \(error)")
        }
        publish()
    }

    /// Gives the watch face the same numbers, and redraws it only when one of them changed.
    private func publish() {
        guard let shared else { return }
        do {
            if try WidgetShare.write(WidgetWords.snapshot(day, dayStart: today.start()), to: shared) {
                WidgetCenter.shared.reloadAllTimelines()
            }
        } catch {
            Log.storage.error("watch face numbers not written: \(error)")
        }
    }

    // MARK: Apple Health

    /// Steps and workouts as the watch counts them, ahead of the iPhone.
    func refresh() async {
        turnDay()
        let now = today
        let settings = day.settings
        // Not before the iPhone has said which routines read from Apple Health.
        guard !demo, memory.phone != nil, HKHealthStore.isHealthDataAvailable(),
              [RoutineID.walk, .run, .workout].contains(where: { settings.isOn($0) && settings.healthOn($0) }) else { return publish() }
        if !asked {
            // Once per launch: a sheet that was put away must not come back every few seconds.
            asked = true
            do {
                try await hk.requestAuthorization(toShare: [], read: HealthReader.types)
            } catch {
                asked = false
                Log.health.error("authorization request failed: \(error)")
                return publish()
            }
        }
        let start = now.start()
        if let days = await HealthReader(hk: hk).activity(from: start, to: Calendar.current.adding(.day, 1, to: start)),
           let found = days[now] {
            measured = found
            measuredOn = now
        }
        publish()
    }
}

/// A sample day for screenshots and trying the watch app on its own (`-demoData`).
enum WatchDemo {
    static func phone(on day: Day) -> PhoneState {
        var settings = AppSettings()
        settings.goals.waterML = 2000
        let start = day.start()
        var log = DayLog(water: [500, 250, 250, 200].enumerated().map { i, ml in
            WaterEntry(ml: ml, date: start.addingTimeInterval(Double(7 * 3600 + i * 1800)))
        })
        log.habitsDone = Set(settings.habits.prefix(2).map(\.id))
        var health = HealthDay()
        health.sleep = SleepWindow(start: start.addingTimeInterval(-2400), end: start.addingTimeInterval(24_100))
        health.sleepMinutes = 425
        health.steps = 6482
        health.runKm = 5.2; health.runSeconds = 1778
        health.workoutMinutes = 30
        return PhoneState(day: day, today: DayState(settings: settings, log: log, health: health),
                          language: Lang.code, received: [], sentAt: Date())
    }
}
