import Foundation

/// One calendar day, named by its "yyyy-MM-dd" key in the Gregorian calendar.
/// Keys follow the device's current time zone, so they match `Calendar.current` days even after
/// the person travels or changes their calendar. A `Day` is always valid: a malformed key cannot
/// be built, so it cannot reach the saved logs.
public struct Day: Hashable, Comparable, Sendable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    private static func calendar(_ zone: TimeZone) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = zone
        return c
    }

    /// The day `date` falls on in `zone`.
    public init(_ date: Date, in zone: TimeZone = .current) {
        let c = Self.calendar(zone).dateComponents([.year, .month, .day], from: date)
        year = c.year ?? 0; month = c.month ?? 0; day = c.day ?? 0
    }

    /// Parses "yyyy-MM-dd"; nil for anything that is not a real Gregorian date.
    public init?(key: String) {
        let parts = key.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]),
              (1...12).contains(m), (1...31).contains(d) else { return nil }
        // Rejects 2026-02-30 and the like: the date must come back as the same day.
        let utc = TimeZone(identifier: "UTC") ?? .current
        guard let date = Self.calendar(utc).date(from: DateComponents(year: y, month: m, day: d)),
              Day(date, in: utc) == Day(uncheckedYear: y, month: m, day: d) else { return nil }
        year = y; month = m; day = d
    }

    private init(uncheckedYear: Int, month: Int, day: Int) {
        self.year = uncheckedYear; self.month = month; self.day = day
    }

    public var key: String { String(format: "%04d-%02d-%02d", year, month, day) }
    public var description: String { key }

    /// Midnight at the start of this day in `zone`.
    public func start(in zone: TimeZone = .current) -> Date {
        Self.calendar(zone).date(from: DateComponents(year: year, month: month, day: day))
            ?? Date(timeIntervalSince1970: 0)
    }

    public static func < (a: Day, b: Day) -> Bool { (a.year, a.month, a.day) < (b.year, b.month, b.day) }
}

/// Whether a day reached its goal. Replaces the old magic -1/0/1/2.
public enum Level: Int, Comparable, Sendable {
    /// After today: nothing to show yet.
    case future = -1
    /// Nothing logged.
    case none = 0
    /// Something, but under the goal.
    case some = 1
    /// Goal met.
    case met = 2

    public static func < (a: Level, b: Level) -> Bool { a.rawValue < b.rawValue }

    public init(value: Double, goal: Double, isFuture: Bool = false) {
        if isFuture { self = .future; return }
        if value <= 0 { self = .none; return }
        self = value >= goal - 0.0001 ? .met : .some
    }
}

/// Where "now" comes from. The app uses the system clock; tests and screenshots pin it.
public struct AppClock: Sendable {
    private let read: @Sendable () -> Date

    public init(_ read: @escaping @Sendable () -> Date) { self.read = read }

    public var now: Date { read() }

    public static let system = AppClock { Date() }

    /// Always the same instant.
    public static func fixed(_ date: Date) -> AppClock { AppClock { date } }

    /// Starts at `date` and runs forward in real time, so a pinned screenshot still animates normally.
    public static func starting(at date: Date) -> AppClock {
        let offset = date.timeIntervalSinceNow
        return AppClock { Date().addingTimeInterval(offset) }
    }
}
