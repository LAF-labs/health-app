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
    /// True when there was any.
    @discardableResult
    static func takeWidgetWater(into store: AppStore) -> Bool {
        guard let shared, !store.storageBlocked else { return false }
        let pending = WidgetShare.takePending(from: shared)
        guard !pending.isEmpty else { return false }
        for glass in pending {
            let entry = WaterEntry(id: glass.id, ml: glass.ml, date: glass.date)
            store.injectWater(entry, on: glass.date)
            store.healthService?.saveWater(entry)
        }
        publish(store)
        return true
    }

    static func makeSnapshot(_ store: AppStore) -> WidgetSnapshot {
        store.refreshToday()
        return WidgetWords.snapshot(store.state(store.today), dayStart: store.calendar.startOfDay(for: store.today))
    }
}
