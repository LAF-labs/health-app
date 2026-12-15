import Foundation
import HaruCore
import WidgetKit

/// Keeps the home and lock screen widgets in step with the app, and takes in water logged from them.
@MainActor
enum WidgetBridge {
    private static let shared = UserDefaults(suiteName: WidgetShare.appGroup)

    /// Writes today's numbers for the widgets, and reloads them only when something they show changed.
    static func publish(_ store: AppStore) {
        guard let shared else { return }
        let snapshot = makeSnapshot(store)
        do {
            if try WidgetShare.write(snapshot, to: shared) { WidgetCenter.shared.reloadAllTimelines() }
        } catch {
            Log.storage.error("widget snapshot not written: \(error.localizedDescription)")
        }
    }

    /// Water tapped in on a widget while the app was away: log it as if tapped here, at the time it was tapped.
    static func takeWidgetWater(into store: AppStore) {
        guard let shared else { return }
        let pending = WidgetShare.takePending(from: shared)
        guard !pending.isEmpty else { return }
        for glass in pending {
            let entry = WaterEntry(id: glass.id, ml: glass.ml, date: glass.date)
            store.injectWater(entry, on: glass.date)
            store.healthService?.saveWater(entry)
        }
        publish(store)
    }

    static func makeSnapshot(_ store: AppStore) -> WidgetSnapshot {
        store.refreshToday()
        let day = store.today
        let items = RoutineID.allCases.map { item($0, store: store, day: day) }
        return WidgetSnapshot(
            dayStart: store.calendar.startOfDay(for: day),
            localeID: Format.locale.identifier,
            items: items,
            waterML: store.waterML(day),
            waterGoalML: Int(store.goal(.water)),
            waterStepML: store.settings.waterAmount,
            waterOfGoal: L(" of \(Format.int(store.goal(.water))) ml"))
    }

    private typealias Part = WidgetSnapshot.Part

    private static func item(_ id: RoutineID, store: AppStore, day: Date) -> WidgetSnapshot.Item {
        let goal = store.goal(id)
        let value = store.value(id, day)
        let (parts, empty, detail) = words(id, value: value, goal: goal, store: store, day: day)
        return WidgetSnapshot.Item(
            id: id, on: store.settings.isOn(id), label: L(String.LocalizationValue(id.label)),
            parts: parts, emptyParts: empty, detail: detail, progress: store.progress(id, day))
    }

    /// The hero number and the line under it, worded as on the routine's own screen.
    private static func words(_ id: RoutineID, value: Double, goal: Double, store: AppStore, day: Date) -> ([Part], [Part], String) {
        switch id {
        case .water:
            let pct = Int((value / max(1, goal) * 100).rounded())
            return ([Part("\(pct)"), Part("%", small: true)], [Part("0"), Part("%", small: true)],
                    Format.int(value) + L(" of \(Format.int(goal)) ml"))
        case .sleep:
            let t = Int(value.rounded())
            let hm = { (t: Int) in [Part("\(t / 60)"), Part(L("h"), small: true), Part(String(format: "%02d", t % 60)), Part(L("m"), small: true)] }
            return (hm(t), hm(0), L("of ") + Format.hm(goal).replacingOccurrences(of: L("h 00m"), with: L("h")) + L(" goal"))
        case .walk:
            return ([Part(Format.int(value))], [Part("0")], L("of ") + L("\(Format.int(goal)) steps"))
        case .run:
            let g = goal.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(goal)) : String(goal)
            return ([Part(Format.km(value)), Part("km", small: true)], [Part(Format.km(0)), Part("km", small: true)],
                    L("of ") + "\(g) km" + L(" goal"))
        case .workout:
            return ([Part("\(Int(value.rounded()))"), Part(L("min"), small: true)], [Part("0"), Part(L("min"), small: true)],
                    L("of ") + L("\(Int(goal)) min") + L(" goal"))
        case .routine:
            let n = store.settings.habits.count
            let done = store.habitsDone(day)
            return ([Part("\(done)"), Part(L("of \(n)"), small: true)], [Part("0"), Part(L("of \(n)"), small: true)], L("done today"))
        }
    }
}
