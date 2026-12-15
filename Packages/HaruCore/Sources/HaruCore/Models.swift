import Foundation

public enum RoutineID: String, CaseIterable, Codable, Identifiable, Hashable, Sendable {
    case water, sleep, walk, run, workout, routine

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .water: "Water"
        case .sleep: "Sleep"
        case .walk: "Walking"
        case .run: "Running"
        case .workout: "Workout"
        case .routine: "Routine"
        }
    }

    /// Whether the data can come from Apple Health.
    public var usesHealth: Bool { [.sleep, .walk, .run, .workout].contains(self) }
}

public struct Habit: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public init(id: UUID = UUID(), name: String) { self.id = id; self.name = name }
}

public struct WaterEntry: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var ml: Int
    public var date: Date
    public init(id: UUID = UUID(), ml: Int, date: Date) { self.id = id; self.ml = ml; self.date = date }
}

public struct RunEntry: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var km: Double
    public var seconds: Double
    public var date: Date
    public init(id: UUID = UUID(), km: Double, seconds: Double, date: Date) {
        self.id = id; self.km = km; self.seconds = seconds; self.date = date
    }
}

/// Minutes of workout logged by hand in one tap, so an undo removes exactly that tap.
public struct WorkoutEntry: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var minutes: Int
    public var date: Date
    public init(id: UUID = UUID(), minutes: Int, date: Date) { self.id = id; self.minutes = minutes; self.date = date }
}

public struct SleepWindow: Codable, Hashable, Sendable {
    public var start: Date
    public var end: Date
    public init(start: Date, end: Date) { self.start = start; self.end = end }
    public var minutes: Double { max(0, end.timeIntervalSince(start) / 60) }
}

/// Everything the person logs by hand for one calendar day.
public struct DayLog: Codable, Hashable, Sendable {
    public var water: [WaterEntry] = []
    public var runs: [RunEntry] = []
    public var workouts: [WorkoutEntry] = []
    public var habitsDone: Set<UUID> = []
    public var sleep: SleepWindow? = nil

    public init(water: [WaterEntry] = [], runs: [RunEntry] = [], workouts: [WorkoutEntry] = [],
                habitsDone: Set<UUID> = [], sleep: SleepWindow? = nil) {
        self.water = water; self.runs = runs; self.workouts = workouts; self.habitsDone = habitsDone; self.sleep = sleep
    }

    public var workoutMinutes: Double { Double(workouts.reduce(0) { $0 + $1.minutes }) }

    /// Nothing logged by hand on this day.
    public var isEmpty: Bool { water.isEmpty && runs.isEmpty && workouts.isEmpty && habitsDone.isEmpty && sleep == nil }
}

/// What Apple Health reported for one calendar day.
public struct HealthDay: Codable, Hashable, Sendable {
    public var sleep: SleepWindow? = nil
    public var sleepMinutes: Double = 0
    public var steps: Double = 0
    public var runKm: Double = 0
    public var runSeconds: Double = 0
    public var workoutMinutes: Double = 0
    /// Exercise minutes (the green Exercise ring), counted by Apple Watch even without a started workout.
    public var exerciseMinutes: Double = 0
    public init() {}

    /// Apple Health measured anything on this day.
    public var hasData: Bool { steps > 0 || sleepMinutes > 0 || runKm > 0 || workoutMinutes > 0 || exerciseMinutes > 0 }

    /// Minutes of exercise from Apple Health: the workouts recorded, or the Exercise ring when it says
    /// more (a brisk walk or a game the watch counted without a workout being started).
    public var activeMinutes: Double { max(workoutMinutes, exerciseMinutes) }
}

public struct Goals: Codable, Hashable, Sendable {
    public var waterML: Int = 2000
    public var sleepMinutes: Int = 450
    public var steps: Int = 8000
    public var runKm: Double = 6
    public var workoutMinutes: Int = 45
    public init() {}
}

/// Everything Settings holds for one routine.
public struct RoutineSettings: Codable, Hashable, Sendable {
    public var isOn: Bool
    public var remind: Bool
    /// Reminder times in minutes after midnight.
    public var times: [Int]
    /// Read from and write to Apple Health. Only meaningful where `RoutineID.usesHealth`.
    public var useHealth: Bool

    public init(isOn: Bool = true, remind: Bool = false, times: [Int] = [], useHealth: Bool = true) {
        self.isOn = isOn; self.remind = remind; self.times = times; self.useHealth = useHealth
    }

    public static func defaults(_ id: RoutineID) -> RoutineSettings {
        switch id {
        case .water: RoutineSettings(remind: true, times: [540, 720, 900, 1080], useHealth: false)
        case .sleep: RoutineSettings(remind: true, times: [1380])
        case .walk: RoutineSettings(times: [1080])
        case .run: RoutineSettings(times: [420])
        case .workout: RoutineSettings(times: [1110])
        case .routine: RoutineSettings(remind: true, times: [1260], useHealth: false)
        }
    }
}

public struct AppSettings: Codable, Hashable, Sendable {
    /// One entry for every routine, always (see the subscript).
    public private(set) var routines: [RoutineID: RoutineSettings] =
        Dictionary(uniqueKeysWithValues: RoutineID.allCases.map { ($0, RoutineSettings.defaults($0)) })
    public var goals = Goals()
    public var habits: [Habit] = [Habit(name: "Stretch"), Habit(name: "Read 20 pages"), Habit(name: "Meditate")]
    public var waterAmount: Int = 250
    public var workoutAmount: Int = 30

    public static let maxHabits = 8

    public init(goals: Goals = Goals(), habits: [Habit]? = nil) {
        self.goals = goals
        if let habits { self.habits = habits }
    }

    public subscript(id: RoutineID) -> RoutineSettings {
        get { routines[id] ?? .defaults(id) }
        set { routines[id] = newValue }
    }

    public func isOn(_ id: RoutineID) -> Bool { self[id].isOn }
    public func healthOn(_ id: RoutineID) -> Bool { id.usesHealth && self[id].useHealth }
    public var enabledIDs: [RoutineID] { RoutineID.allCases.filter(isOn) }
}

public struct PersistedState: Codable, Sendable {
    public var settings = AppSettings()
    public var logs: [Day: DayLog] = [:]
    public var health: [Day: HealthDay] = [:]
    public init(settings: AppSettings = AppSettings(), logs: [Day: DayLog] = [:], health: [Day: HealthDay] = [:]) {
        self.settings = settings; self.logs = logs; self.health = health
    }
}

extension Calendar {
    /// `date(byAdding:)` without the optional: Gregorian day and month math never fails in practice,
    /// and a fixed-length fallback is safer than a crash.
    public func adding(_ component: Component, _ value: Int, to date: Date) -> Date {
        if let d = self.date(byAdding: component, value: value, to: date) { return d }
        let seconds: Double = switch component {
        case .minute: 60
        case .hour: 3600
        case .month: 30 * 86400
        default: 86400
        }
        return date.addingTimeInterval(Double(value) * seconds)
    }

    /// The wall-clock time `minutes` after midnight on `day`, correct on daylight-saving days.
    public func at(minutes: Int, on day: Date) -> Date {
        let m = ((minutes % 1440) + 1440) % 1440
        return self.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: startOfDay(for: day))
            ?? adding(.minute, m, to: startOfDay(for: day))
    }

    /// The first day of the month `offset` months from the one containing `date`.
    public func monthStart(_ offset: Int, from date: Date) -> Date {
        let base = self.date(from: dateComponents([.year, .month], from: date)) ?? startOfDay(for: date)
        return adding(.month, offset, to: base)
    }
}

// MARK: Tolerant decoding
// Saved state must survive app updates: a missing or unreadable field falls back
// to its default instead of throwing away everything the person has logged.

private extension KeyedDecodingContainer {
    func value<T: Decodable>(_ key: Key, _ fallback: T) -> T {
        (try? decodeIfPresent(T.self, forKey: key)) ?? fallback
    }
}

extension Goals {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Goals()
        self.init()
        waterML = c.value(.waterML, d.waterML)
        sleepMinutes = c.value(.sleepMinutes, d.sleepMinutes)
        steps = c.value(.steps, d.steps)
        runKm = c.value(.runKm, d.runKm)
        workoutMinutes = c.value(.workoutMinutes, d.workoutMinutes)
    }
}

extension RoutineSettings {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = RoutineSettings()
        self.init()
        isOn = c.value(.isOn, d.isOn)
        remind = c.value(.remind, d.remind)
        times = c.value(.times, d.times)
        useHealth = c.value(.useHealth, d.useHealth)
    }
}

extension AppSettings {
    private enum CodingKeys: String, CodingKey {
        case routines, goals, habits, waterAmount, workoutAmount
        // Before 1.1 the routine settings were four parallel dictionaries.
        case enabled, remind, times, health
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        let d = AppSettings()
        goals = c.value(.goals, d.goals)
        habits = c.value(.habits, d.habits)
        waterAmount = c.value(.waterAmount, d.waterAmount)
        workoutAmount = c.value(.workoutAmount, d.workoutAmount)
        if let saved = try? c.decodeIfPresent([RoutineID: RoutineSettings].self, forKey: .routines) {
            for (id, s) in saved { routines[id] = s }
        } else {
            let enabled: [RoutineID: Bool] = c.value(.enabled, [:])
            let remind: [RoutineID: Bool] = c.value(.remind, [:])
            let times: [RoutineID: [Int]] = c.value(.times, [:])
            let health: [RoutineID: Bool] = c.value(.health, [:])
            for id in RoutineID.allCases {
                var s = RoutineSettings.defaults(id)
                if let v = enabled[id] { s.isOn = v }
                if let v = remind[id] { s.remind = v }
                if let v = times[id] { s.times = v }
                if let v = health[id] { s.useHealth = v }
                routines[id] = s
            }
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(routines, forKey: .routines)
        try c.encode(goals, forKey: .goals)
        try c.encode(habits, forKey: .habits)
        try c.encode(waterAmount, forKey: .waterAmount)
        try c.encode(workoutAmount, forKey: .workoutAmount)
    }
}

extension DayLog {
    private enum CodingKeys: String, CodingKey {
        case water, runs, workouts, habitsDone, sleep
        // Before 1.1 workouts were one number per day.
        case workoutMinutes
    }

    /// Date given to a workout migrated from the old per-day total, until `PersistedState` sets its day.
    static let undatedWorkout = Date.distantPast

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        water = c.value(.water, [])
        runs = c.value(.runs, [])
        habitsDone = c.value(.habitsDone, [])
        sleep = c.value(.sleep, nil)
        if let saved = try? c.decodeIfPresent([WorkoutEntry].self, forKey: .workouts) {
            workouts = saved
        } else {
            let old: Double = c.value(.workoutMinutes, 0)
            if old > 0 { workouts = [WorkoutEntry(minutes: Int(old.rounded()), date: Self.undatedWorkout)] }
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(water, forKey: .water)
        try c.encode(runs, forKey: .runs)
        try c.encode(workouts, forKey: .workouts)
        try c.encode(habitsDone, forKey: .habitsDone)
        try c.encodeIfPresent(sleep, forKey: .sleep)
    }
}

extension HealthDay {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        sleep = c.value(.sleep, nil)
        sleepMinutes = c.value(.sleepMinutes, 0)
        steps = c.value(.steps, 0)
        runKm = c.value(.runKm, 0)
        runSeconds = c.value(.runSeconds, 0)
        workoutMinutes = c.value(.workoutMinutes, 0)
        exerciseMinutes = c.value(.exerciseMinutes, 0)
    }
}

extension PersistedState {
    private enum CodingKeys: String, CodingKey { case settings, logs, health }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        settings = c.value(.settings, AppSettings())
        // Days are saved as "yyyy-MM-dd" object keys. A malformed key drops only that day.
        let rawLogs: [String: DayLog] = c.value(.logs, [:])
        for (key, var log) in rawLogs {
            guard let day = Day(key: key) else { continue }
            // A workout migrated from the old per-day total belongs to midday of its day.
            for i in log.workouts.indices where log.workouts[i].date == DayLog.undatedWorkout {
                log.workouts[i].date = day.start().addingTimeInterval(12 * 3600)
            }
            logs[day] = log
        }
        let rawHealth: [String: HealthDay] = c.value(.health, [:])
        for (key, h) in rawHealth { if let day = Day(key: key) { health[day] = h } }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(settings, forKey: .settings)
        try c.encode(Dictionary(uniqueKeysWithValues: logs.map { ($0.key.key, $0.value) }), forKey: .logs)
        try c.encode(Dictionary(uniqueKeysWithValues: health.map { ($0.key.key, $0.value) }), forKey: .health)
    }
}
