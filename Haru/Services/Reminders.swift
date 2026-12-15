import Foundation
import HaruCore
import UserNotifications

/// Schedules the reminder times chosen in Settings as repeating notifications.
/// A routine whose goal is already met today gets no more reminders today.
@MainActor
enum Reminders {
    private static let center = UNUserNotificationCenter.current()
    private static var pending: Task<Void, Never>?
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
        let met = Set(RoutineID.allCases.filter { store.level($0, store.today) == .met })
        let clock = store.clock
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(nanoseconds: 400_000_000)
            if Task.isCancelled { return }
            await schedule(settings, met: met, now: clock.now, mayAsk: mayAsk)
        }
    }

    private static func schedule(_ settings: AppSettings, met: Set<RoutineID>, now: Date, mayAsk: Bool) async {
        let specs = ReminderPlan.plan(settings, met: met, now: now, calendar: .current)
        let status = await center.notificationSettings().authorizationStatus
        if !specs.isEmpty && status == .notDetermined {
            guard mayAsk else { return }
            do {
                let granted = try await center.requestAuthorization(options: [.alert, .sound])
                Log.reminders.info("notification permission \(granted ? "granted" : "declined")")
            } catch {
                Log.reminders.error("notification permission request failed: \(error)")
            }
        }
        if Task.isCancelled { return }
        center.removeAllPendingNotificationRequests()
        for spec in specs {
            // A newer sync has cleared the list: stop, or this one re-adds stale times.
            if Task.isCancelled { return }
            let content = UNMutableNotificationContent()
            content.title = spec.routine.name
            content.body = message(for: spec.routine)
            content.sound = .default
            content.threadIdentifier = spec.routine.rawValue
            content.userInfo = ["routine": spec.routine.rawValue]
            let trigger = UNCalendarNotificationTrigger(dateMatching: spec.components, repeats: spec.repeats)
            do {
                try await center.add(UNNotificationRequest(identifier: spec.identifier, content: content, trigger: trigger))
            } catch {
                Log.reminders.error("scheduling \(spec.identifier) failed: \(error)")
            }
        }
        #if DEBUG
        let pending = await center.pendingNotificationRequests()
        let next = pending.compactMap { r -> String? in
            guard let t = r.trigger as? UNCalendarNotificationTrigger, let d = t.nextTriggerDate() else { return nil }
            return "\(r.identifier) → \(d.formatted(date: .abbreviated, time: .shortened))"
        }.sorted()
        Log.reminders.debug("\(pending.count) pending\n\(next.joined(separator: "\n"))")
        #endif
    }

    private static func message(for id: RoutineID) -> String {
        switch id {
        case .water: L("A glass of water?")
        case .sleep: L("Time to wind down.")
        case .walk: L("A short walk?")
        case .run: L("Ready for a run?")
        case .workout: L("Time to move.")
        case .routine: L("Your routine is waiting.")
        }
    }
}
