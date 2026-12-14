import Foundation

/// What the home and lock screen widgets show. The app writes it into the shared App Group whenever
/// its data or settings change; the widgets only read it. Text arrives already worded in the app's
/// language, so the widgets need no formatting rules of their own.
public struct WidgetSnapshot: Codable, Sendable, Equatable {
    /// One run of the hero number: "73" large, "%" small.
    public struct Part: Codable, Sendable, Equatable, Hashable {
        public var text: String
        public var small: Bool
        public init(_ text: String, small: Bool = false) { self.text = text; self.small = small }
    }

    public struct Item: Codable, Sendable, Equatable, Identifiable {
        public var id: RoutineID
        public var on: Bool
        public var label: String
        public var parts: [Part]
        /// The same hero with nothing logged, for a widget that outlives the day it was written on.
        public var emptyParts: [Part]
        public var detail: String
        public var progress: Double
        public init(id: RoutineID, on: Bool, label: String, parts: [Part], emptyParts: [Part], detail: String, progress: Double) {
            self.id = id; self.on = on; self.label = label; self.parts = parts
            self.emptyParts = emptyParts; self.detail = detail; self.progress = progress
        }
    }

    /// Midnight of the day the numbers belong to.
    public var dayStart: Date
    public var localeID: String
    public var items: [Item]
    public var waterML: Int
    public var waterGoalML: Int
    /// One tap of the widget's + adds this much, the same as the app's own button.
    public var waterStepML: Int
    /// The words after the amount under the water number: " of 2,000 ml".
    public var waterOfGoal: String

    public init(dayStart: Date, localeID: String, items: [Item], waterML: Int, waterGoalML: Int, waterStepML: Int, waterOfGoal: String = "") {
        self.dayStart = dayStart; self.localeID = localeID; self.items = items
        self.waterML = waterML; self.waterGoalML = waterGoalML; self.waterStepML = waterStepML
        self.waterOfGoal = waterOfGoal
    }

    public func item(_ id: RoutineID) -> Item? { items.first { $0.id == id } }
}

/// A glass logged from a widget, waiting for the app to take it in (and pass it to Apple Health).
public struct PendingWater: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var ml: Int
    public var date: Date
    public init(id: UUID = UUID(), ml: Int, date: Date) { self.id = id; self.ml = ml; self.date = date }
}

/// The App Group the app and its widgets share, and what lives there.
public enum WidgetShare {
    public static let appGroup = "group.com.laflabs.haru"
    public static let snapshotKey = "widgetSnapshot"
    public static let pendingKey = "widgetPendingWater"

    public static func snapshot(in defaults: UserDefaults) -> WidgetSnapshot? {
        guard let data = defaults.data(forKey: snapshotKey) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    /// False when nothing changed, so callers can skip reloading the widgets.
    @discardableResult
    public static func write(_ snapshot: WidgetSnapshot, to defaults: UserDefaults) throws -> Bool {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let data = try encoder.encode(snapshot)
        if defaults.data(forKey: snapshotKey) == data { return false }
        defaults.set(data, forKey: snapshotKey)
        return true
    }

    public static func pending(in defaults: UserDefaults) -> [PendingWater] {
        guard let data = defaults.data(forKey: pendingKey) else { return [] }
        return (try? JSONDecoder().decode([PendingWater].self, from: data)) ?? []
    }

    public static func addPending(_ water: PendingWater, to defaults: UserDefaults) throws {
        let data = try JSONEncoder().encode(pending(in: defaults) + [water])
        defaults.set(data, forKey: pendingKey)
    }

    /// Everything logged from widgets so far, removed from the queue.
    public static func takePending(from defaults: UserDefaults) -> [PendingWater] {
        let all = pending(in: defaults)
        if !all.isEmpty { defaults.removeObject(forKey: pendingKey) }
        return all
    }

    /// Water to show for `day`: what the app last wrote plus what widgets have logged since.
    public static func waterML(_ snapshot: WidgetSnapshot, pending: [PendingWater], on dayStart: Date, calendar: Calendar) -> Int {
        let base = calendar.isDate(snapshot.dayStart, inSameDayAs: dayStart) ? snapshot.waterML : 0
        return base + pending.filter { calendar.isDate($0.date, inSameDayAs: dayStart) }.reduce(0) { $0 + $1.ml }
    }
}
