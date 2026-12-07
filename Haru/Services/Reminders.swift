import Foundation
import UserNotifications

/// Schedules the daily reminder times chosen in Settings.
@MainActor
enum Reminders {
    private static let center = UNUserNotificationCenter.current()

    static func sync(_ settings: AppSettings) {
        Task {
            let wantsAny = RoutineID.allCases.contains { settings.isOn($0) && (settings.remind[$0] ?? false) && !(settings.times[$0] ?? []).isEmpty }
            let status = await center.notificationSettings().authorizationStatus
            if wantsAny && status == .notDetermined {
                _ = try? await center.requestAuthorization(options: [.alert, .sound])
            }
            center.removeAllPendingNotificationRequests()
            guard wantsAny else { return }
            for id in RoutineID.allCases where settings.isOn(id) && (settings.remind[id] ?? false) {
                for minutes in settings.times[id] ?? [] {
                    let content = UNMutableNotificationContent()
                    content.title = id.label
                    content.body = message(for: id)
                    content.sound = .default
                    content.threadIdentifier = id.rawValue
                    content.userInfo = ["routine": id.rawValue]
                    var comps = DateComponents()
                    comps.hour = minutes / 60
                    comps.minute = minutes % 60
                    let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
                    let req = UNNotificationRequest(identifier: "\(id.rawValue)-\(minutes)", content: content, trigger: trigger)
                    try? await center.add(req)
                }
            }
        }
    }

    private static func message(for id: RoutineID) -> String {
        switch id {
        case .water: "A glass of water?"
        case .sleep: "Time to wind down."
        case .walk: "A short walk?"
        case .run: "Ready for a run?"
        case .workout: "Time to move."
        case .routine: "Your routine is waiting."
        }
    }
}
