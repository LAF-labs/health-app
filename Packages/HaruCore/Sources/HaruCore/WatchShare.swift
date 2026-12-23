import Foundation

// What the iPhone and the watch tell each other.
//
// The iPhone owns the records. The watch keeps the last `PhoneState` it was sent and a list of taps the
// iPhone has not confirmed yet, and shows the two together. A tap is sent until its id comes back in
// `PhoneState.received`, so it is never lost, and the iPhone takes each id once, so it never counts twice.

/// One tap on the watch.
public struct WatchEvent: Codable, Sendable, Equatable, Identifiable {
    public enum Kind: Codable, Sendable, Equatable {
        case water(ml: Int)
        case workout(minutes: Int)
        case habit(UUID, done: Bool)
        /// Takes back an earlier water or workout tap.
        case undo(UUID)
    }

    public var id: UUID
    public var date: Date
    public var kind: Kind
    public init(id: UUID = UUID(), date: Date, kind: Kind) { self.id = id; self.date = date; self.kind = kind }
}

extension DayLog {
    /// Adds a tap to this day. Applying the same one again changes nothing.
    public mutating func apply(_ event: WatchEvent) {
        switch event.kind {
        case .water(let ml):
            if !water.contains(where: { $0.id == event.id }) { water.append(WaterEntry(id: event.id, ml: ml, date: event.date)) }
        case .workout(let minutes):
            if !workouts.contains(where: { $0.id == event.id }) {
                workouts.append(WorkoutEntry(id: event.id, minutes: minutes, date: event.date))
            }
        case .habit(let id, let done):
            if done { habitsDone.insert(id) } else { habitsDone.remove(id) }
        case .undo(let target):
            water.removeAll { $0.id == target }
            workouts.removeAll { $0.id == target }
        }
    }
}

/// Today as the iPhone has it.
public struct PhoneState: Codable, Sendable, Equatable {
    /// "yyyy-MM-dd" of the day `today` belongs to.
    public var dayKey: String
    public var today: DayState
    /// The language the app shows, such as "ko".
    public var language: String
    /// Taps the iPhone has taken in.
    public var received: [UUID]
    /// When this was written, so an older state arriving late is ignored.
    public var sentAt: Date

    public init(day: Day, today: DayState, language: String, received: [UUID], sentAt: Date) {
        dayKey = day.key; self.today = today; self.language = language; self.received = received; self.sentAt = sentAt
    }

    /// The same news as `other`, whenever each was written.
    public func sameNews(as other: PhoneState) -> Bool {
        var copy = other
        copy.sentAt = sentAt
        return self == copy
    }
}

/// The iPhone's record of which taps it has taken in.
public struct WatchInbox: Codable, Sendable, Equatable {
    public private(set) var received: [UUID] = []
    /// Far more taps than can wait on a watch; older ones are long confirmed.
    public static let limit = 300

    public init() {}

    /// The taps in `events` to act on now, oldest first: new ones only. The two ways a tap travels can
    /// deliver an undo before the tap it takes back; that tap is then skipped when it arrives.
    public mutating func accept(_ events: [WatchEvent]) -> [WatchEvent] {
        var fresh: [WatchEvent] = []
        for event in events.sorted(by: { $0.date < $1.date }) where !received.contains(event.id) {
            received.append(event.id)
            if case .undo(let target) = event.kind {
                if let i = fresh.firstIndex(where: { $0.id == target }) { fresh.remove(at: i); continue }
                if !received.contains(target) { received.append(target); continue }
            }
            fresh.append(event)
        }
        // Everything just delivered stays noted, however much of it there is: a tap forgotten here would be
        // sent again and counted again.
        let ids = Set(events.map(\.id))
        received = received.filter { !ids.contains($0) } + received.filter { ids.contains($0) }
        received = Array(received.suffix(max(Self.limit, ids.count)))
        return fresh
    }
}

/// Everything the watch keeps, and the one place that decides what it shows.
public struct WatchMemory: Codable, Sendable, Equatable {
    public private(set) var phone: PhoneState?
    /// Taps the iPhone has not confirmed, oldest first.
    public private(set) var pending: [WatchEvent] = []

    public init() {}

    public mutating func add(_ event: WatchEvent) { pending.append(event) }

    /// Takes in what the iPhone sent. False when it is older than what is already here. One written in the
    /// future does not count as newer: the iPhone's clock was ahead for a while and has been set right.
    @discardableResult
    public mutating func receive(_ state: PhoneState, now: Date = Date()) -> Bool {
        if let phone, state.sentAt < phone.sentAt, phone.sentAt < now.addingTimeInterval(60) { return false }
        phone = state
        let done = Set(state.received)
        pending.removeAll { done.contains($0.id) }
        return true
    }

    /// `day` with the unconfirmed taps on top. A state from an earlier day gives only its settings: a new
    /// day starts empty until the iPhone writes. Before the first one there are no habits to show, since
    /// only the iPhone knows their ids.
    public func state(on day: Day, measured: HealthDay = HealthDay()) -> DayState {
        let current = phone.flatMap { $0.dayKey == day.key ? $0.today : nil }
        var out = current ?? DayState(settings: phone?.today.settings ?? AppSettings(habits: []))
        for event in pending where Day(event.date) == day { out.log.apply(event) }
        out.health = out.health.merged(with: measured)
        return out
    }
}
