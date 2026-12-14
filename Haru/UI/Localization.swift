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
    /// "7:30 AM" in English, "오전 7:30" in Korean, for an hour (0–23) and minute.
    static func ampm(_ hour: Int, _ minute: Int) -> String {
        let h12 = hour % 12 == 0 ? 12 : hour % 12
        let time = "\(h12):\(String(format: "%02d", minute))"
        let pm = (hour % 24) >= 12
        return isKorean ? "\(pm ? "오후" : "오전") \(time)" : "\(time) \(pm ? "PM" : "AM")"
    }
}
