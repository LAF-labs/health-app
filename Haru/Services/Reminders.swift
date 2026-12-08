import Foundation
import UserNotifications

/// Schedules the reminder times chosen in Settings for the next few days.
/// A routine whose goal is already met today gets no more reminders today.
@MainActor
enum Reminders {
    private static let center = UNUserNotificationCenter.current()
    private static var pending: Task<Void, Never>?
    /// iOS keeps at most 64 pending requests per app.
    private static let limit = 60
    /// Held back until the Apple Health sheet is answered, so two system prompts never stack on first launch.
    static var mayAsk = false {
        didSet { if mayAsk, let store = lastStore { sync(store) } }
    }
    private static weak var lastStore: AppStore?

    static func sync(_ store: AppStore) {
        lastStore = store
        // Settings are not loaded yet (started before the first unlock): keep what is scheduled.
        guard !store.storageBlocked else { return }
        let settings = store.settings
        let today = store.today
        let met = Set(RoutineID.allCases.filter { store.level($0, today) == 2 })
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(nanoseconds: 400_000_000)
            if Task.isCancelled { return }
            await schedule(settings, met: met, today: today, mayAsk: mayAsk)
        }
    }

    private static func schedule(_ settings: AppSettings, met: Set<RoutineID>, today: Date, mayAsk: Bool) async {
        let wanted = RoutineID.allCases.compactMap { id -> (RoutineID, [Int])? in
            guard settings.isOn(id), settings.remind[id] ?? false else { return nil }
            let times = (settings.times[id] ?? []).sorted()
            return times.isEmpty ? nil : (id, times)
        }
        let perDay = wanted.reduce(0) { $0 + $1.1.count }
        let status = await center.notificationSettings().authorizationStatus
        if perDay > 0 && status == .notDetermined {
            guard mayAsk else { return }
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
        }
        if Task.isCancelled { return }
        center.removeAllPendingNotificationRequests()
        guard perDay > 0 else { return }

        let cal = Calendar.current
        let days = max(1, min(7, limit / perDay))
        let now = Date()
        for offset in 0..<days {
            guard let day = cal.date(byAdding: .day, value: offset, to: today) else { continue }
            for (id, times) in wanted {
                if offset == 0 && met.contains(id) { continue }
                for minutes in times {
                    // A newer sync has cleared the list: stop, or this one re-adds stale times.
                    if Task.isCancelled { return }
                    let fire = cal.at(minutes: minutes, on: day)
                    guard fire > now else { continue }
                    let content = UNMutableNotificationContent()
                    content.title = id.label
                    content.body = message(for: id)
                    content.sound = .default
                    content.threadIdentifier = id.rawValue
                    content.userInfo = ["routine": id.rawValue]
                    let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                    let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                    let req = UNNotificationRequest(identifier: "\(id.rawValue)-\(DayKey.of(day))-\(minutes)", content: content, trigger: trigger)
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
