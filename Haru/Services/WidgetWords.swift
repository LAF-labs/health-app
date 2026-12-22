import Foundation
import HaruCore

/// Words a day for the widgets, on the iPhone and on the watch, as on each routine's own screen.
enum WidgetWords {
    typealias Part = WidgetSnapshot.Part

    static func snapshot(_ day: DayState, dayStart: Date) -> WidgetSnapshot {
        WidgetSnapshot(
            dayStart: dayStart,
            localeID: Format.locale.identifier,
            items: RoutineID.allCases.map { item($0, day) },
            waterML: day.waterML,
            waterGoalML: Int(day.settings.goal(.water)),
            waterStepML: day.settings.waterAmount,
            waterOfGoal: L(" of \(Format.int(day.settings.goal(.water))) ml"))
    }

    private static func item(_ id: RoutineID, _ day: DayState) -> WidgetSnapshot.Item {
        let (parts, empty, detail) = words(id, day)
        return WidgetSnapshot.Item(
            id: id, on: day.settings.isOn(id), label: L(String.LocalizationValue(id.label)),
            parts: parts, emptyParts: empty, detail: detail, progress: day.progress(id))
    }

    /// The hero number, the same with nothing logged, and the line under it.
    static func words(_ id: RoutineID, _ day: DayState) -> (parts: [Part], empty: [Part], detail: String) {
        let value = day.value(id), goal = day.settings.goal(id)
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
            let n = day.settings.habits.count
            return ([Part("\(day.habitsDone)"), Part(L("of \(n)"), small: true)], [Part("0"), Part(L("of \(n)"), small: true)], L("done today"))
        }
    }
}
