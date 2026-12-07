import SwiftUI

enum RoutineID: String, CaseIterable, Codable, Identifiable, Hashable {
    case water, sleep, walk, run, workout, routine

    var id: String { rawValue }

    var label: String {
        switch self {
        case .water: "Water"
        case .sleep: "Sleep"
        case .walk: "Walking"
        case .run: "Running"
        case .workout: "Workout"
        case .routine: "Routine"
        }
    }

    var hue: Color {
        switch self {
        case .water: Color(hex: 0x7FA8FF)
        case .sleep: Color(hex: 0xA79BFF)
        case .walk: Color(hex: 0x8FE0BF)
        case .run: Color(hex: 0x7FD6EA)
        case .workout: Color(hex: 0xFF8F9C)
        case .routine: Color(hex: 0xDFE6F7)
        }
    }

    /// Soft background bloom behind each screen's hero.
    var bloom: Color {
        switch self {
        case .water, .routine: Color(hex: 0x14223D, alpha: 0x66)
        case .sleep: Color(hex: 0x1C1F4A, alpha: 0x66)
        case .walk: Color(hex: 0x12382D, alpha: 0x55)
        case .run: Color(hex: 0x12303D, alpha: 0x66)
        case .workout: Color(hex: 0x3A141C, alpha: 0x55)
        }
    }

    var icon: String {
        switch self {
        case .water: "M12 3C10.2 6.2 5.7 10.5 5.7 14.5a6.3 6.3 0 0 0 12.6 0C18.3 10.5 13.8 6.2 12 3ZM9 15.1a3 3 0 0 0 3 3"
        case .sleep: "M19.5 14.2A8 8 0 0 1 9.8 4.5a8 8 0 1 0 9.7 9.7Z"
        case .walk: "M8.2 4.5c1.6 0 2.6 1.6 2.6 4.2 0 1.8-.5 3-.6 4.3H6.6c-.2-1.3-1-2.5-1-4.3 0-2.6 1-4.2 2.6-4.2ZM6.7 15.5h3.4v1.2a1.7 1.7 0 0 1-3.4 0ZM15.8 8c1.6 0 2.6 1.6 2.6 4.2 0 1.8-.8 3-1 4.3h-3.6c-.1-1.3-.6-2.5-.6-4.3 0-2.6 1-4.2 2.6-4.2ZM13.9 19h3.4v1.2a1.7 1.7 0 0 1-3.4 0Z"
        case .run: "M16.5 4.5a1.5 1.5 0 1 1-3 0 1.5 1.5 0 0 1 3 0ZM7 11.5l2-2.5 3.5-.5 3 2 3-.5M12.5 8.5l-2 5 3 2.5-.5 4.5M10.5 13.5l-2 3.5-3.5.5"
        case .workout: "M3 12h2M19 12h2M5 8.5v7M19 15.5v-7M8 6.5v11M16 6.5v11M8 12h8"
        case .routine: "M12 3.5a8.5 8.5 0 1 0 0 17 8.5 8.5 0 0 0 0-17ZM8.3 12.2l2.6 2.6 4.8-5.2"
        }
    }

    /// Whether the data can come from Apple Health.
    var usesHealth: Bool { [.sleep, .walk, .run, .workout].contains(self) }
}
