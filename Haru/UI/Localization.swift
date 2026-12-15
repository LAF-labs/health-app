import Foundation
import HaruCore

// HaruCore stays Foundation-only and English; the app shows its words in the user's language here.

extension RoutineID {
    /// The routine's name in the app's language.
    var name: String {
        switch self {
        case .water: L("Water")
        case .sleep: L("Sleep")
        case .walk: L("Walking")
        case .run: L("Running")
        case .workout: L("Workout")
        case .routine: L("Routine")
        }
    }
}

extension Habit {
    /// The three starter routines are saved in English; show them in the app's language. Names the
    /// user typed are shown as typed.
    var displayName: String {
        switch name {
        case "Stretch": L("Stretch")
        case "Read 20 pages": L("Read 20 pages")
        case "Meditate": L("Meditate")
        default: name
        }
    }
}

extension Format {
    /// A wall-clock time for an hour (0–23) and minute in the app's language: "7:30 AM", "오전 7:30", "07:30".
    static func ampm(_ hour: Int, _ minute: Int) -> String {
        let p = clockParts(hour, minute)
        guard let period = p.period else { return p.time }
        return p.periodFirst ? "\(period) \(p.time)" : "\(p.time) \(period)"
    }

    /// The pieces of a wall-clock time, for layouts that set the AM/PM word smaller:
    /// "07:30" alone where clocks run to 24, else "7:30" with its period, which Korean, Japanese and
    /// Chinese put first (오전 7:30, 午前7:30).
    static func clockParts(_ hour: Int, _ minute: Int) -> (time: String, period: String?, periodFirst: Bool) {
        if uses24Hour { return (String(format: "%02d:%02d", hour % 24, minute), nil, false) }
        let h12 = hour % 12 == 0 ? 12 : hour % 12
        let time = "\(h12):\(String(format: "%02d", minute))"
        let word = (hour % 24) >= 12 ? L("PM") : L("AM")
        return (time, word, periodFirst)
    }

    /// Korean, Japanese and Chinese put 오전/午前/上午 before the time.
    static var periodFirst: Bool { ["ko", "ja", "zh"].contains(locale.language.languageCode?.identifier ?? "") }
}
