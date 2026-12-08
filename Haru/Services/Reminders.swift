import Foundation
import UserNotifications

/// Schedules the reminder times chosen in Settings as repeating notifications.
/// A routine whose goal is already met today gets no more reminders today.
@MainActor
enum Reminders {
    private static let center = UNUserNotificationCenter.current()
    private static var pending: Task<Void, Never>?
    /// iOS keeps at most 64 pending requests per app.
    nonisolated private static let limit = 60
    /// Held back on first launch, so the notification prompt does not follow the Apple Health sheet
    /// before the person has done anything: it waits for the first hand log, a reminder switched on,
    /// or the second launch.
    static var mayAsk = false {
        didSet { if mayAsk, !oldValue, let store = lastStore { sync(store) } }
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

    /// One pending notification: a repeating time of day or weekday, or a single date.
    struct Spec: Equatable {
        var identifier: String
        var routine: RoutineID
        var components: DateComponents
        var repeats: Bool
    }

    /// What to schedule. Times repeat, so reminders keep coming however long the app stays closed.
    /// A routine not yet met today repeats daily: one request per time. A routine met today repeats
    /// on the other six weekdays, and today's weekday comes back as a single date one week out;
    /// the next sync (any app open or Apple Health delivery) puts the daily repeat back.
    /// iOS keeps at most 64 requests: if that is too many, a met routine gets single dates for as
    /// many coming days as fit instead.
    static func plan(_ settings: AppSettings, met: Set<RoutineID>, now: Date, calendar cal: Calendar = .current,
                     limit: Int = limit) -> [Spec] {
        let wanted = RoutineID.allCases.compactMap { id -> (RoutineID, [Int])? in
            guard settings.isOn(id), settings.remind[id] ?? false else { return nil }
            let times = Array(Set(settings.times[id] ?? [])).sorted()
            return times.isEmpty ? nil : (id, times)
        }
        let todayWeekday = cal.component(.weekday, from: now)
        let today = cal.startOfDay(for: now)
        let unmetCount = wanted.filter { !met.contains($0.0) }.reduce(0) { $0 + $1.1.count }
        let metCount = wanted.filter { met.contains($0.0) }.reduce(0) { $0 + $1.1.count }
        let weekly = unmetCount + metCount * 7 <= limit
        // Fallback: single dates for the next `days` days, starting tomorrow.
        let days = metCount == 0 ? 0 : max(1, min(7, (limit - unmetCount) / metCount))

        var out: [Spec] = []
        for (id, times) in wanted {
            for minutes in times {
                let hm = DateComponents(hour: minutes / 60, minute: minutes % 60)
                let base = "\(id.rawValue)-\(minutes)"
                if !met.contains(id) {
                    out.append(Spec(identifier: "\(base)-daily", routine: id, components: hm, repeats: true))
                } else if weekly {
                    for wd in 1...7 where wd != todayWeekday {
                        var c = hm; c.weekday = wd
                        out.append(Spec(identifier: "\(base)-w\(wd)", routine: id, components: c, repeats: true))
                    }
                    let next = cal.at(minutes: minutes, on: cal.adding(.day, 7, to: today))
                    out.append(Spec(identifier: "\(base)-once", routine: id,
                                    components: cal.dateComponents([.year, .month, .day, .hour, .minute], from: next), repeats: false))
                } else {
                    for offset in 1...days {
                        let fire = cal.at(minutes: minutes, on: cal.adding(.day, offset, to: today))
                        out.append(Spec(identifier: "\(base)-d\(offset)", routine: id,
                                        components: cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire), repeats: false))
                    }
                }
            }
        }
        return Array(out.prefix(limit))
    }

    private static func schedule(_ settings: AppSettings, met: Set<RoutineID>, today: Date, mayAsk: Bool) async {
        let specs = plan(settings, met: met, now: .now)
        let status = await center.notificationSettings().authorizationStatus
        if !specs.isEmpty && status == .notDetermined {
            guard mayAsk else { return }
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
        }
        if Task.isCancelled { return }
        center.removeAllPendingNotificationRequests()
        for spec in specs {
            // A newer sync has cleared the list: stop, or this one re-adds stale times.
            if Task.isCancelled { return }
            let content = UNMutableNotificationContent()
            content.title = spec.routine.label
            content.body = message(for: spec.routine)
            content.sound = .default
            content.threadIdentifier = spec.routine.rawValue
            content.userInfo = ["routine": spec.routine.rawValue]
            let trigger = UNCalendarNotificationTrigger(dateMatching: spec.components, repeats: spec.repeats)
            try? await center.add(UNNotificationRequest(identifier: spec.identifier, content: content, trigger: trigger))
        }
        #if DEBUG
        let pending = await center.pendingNotificationRequests()
        let next = pending.compactMap { r -> String? in
            guard let t = r.trigger as? UNCalendarNotificationTrigger, let d = t.nextTriggerDate() else { return nil }
            return "\(r.identifier) → \(d.formatted(date: .abbreviated, time: .shortened))"
        }.sorted()
        print("[Reminders] \(pending.count) pending\n" + next.joined(separator: "\n"))
        #endif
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
