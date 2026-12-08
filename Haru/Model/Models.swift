import Foundation

struct Habit: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
}

struct WaterEntry: Codable, Identifiable, Hashable {
    var id = UUID()
    var ml: Int
    var date: Date
}

struct RunEntry: Codable, Identifiable, Hashable {
    var id = UUID()
    var km: Double
    var seconds: Double
    var date: Date
}

struct SleepWindow: Codable, Hashable {
    var start: Date
    var end: Date
    var minutes: Double { max(0, end.timeIntervalSince(start) / 60) }
}

/// Everything the person logs by hand for one calendar day.
struct DayLog: Codable, Hashable {
    var water: [WaterEntry] = []
    var runs: [RunEntry] = []
    var workoutMinutes: Double = 0
    var habitsDone: Set<UUID> = []
    var sleep: SleepWindow? = nil
}

/// What Apple Health reported for one calendar day.
struct HealthDay: Codable, Hashable {
    var sleep: SleepWindow? = nil
    var sleepMinutes: Double = 0
    var steps: Double = 0
    var runKm: Double = 0
    var runSeconds: Double = 0
    var workoutMinutes: Double = 0
}

struct Goals: Codable, Hashable {
    var waterML: Int = 2000
    var sleepMinutes: Int = 450
    var steps: Int = 8000
    var runKm: Double = 6
    var workoutMinutes: Int = 45
}

struct AppSettings: Codable, Hashable {
    var enabled: [RoutineID: Bool] = Dictionary(uniqueKeysWithValues: RoutineID.allCases.map { ($0, true) })
    var goals = Goals()
    var remind: [RoutineID: Bool] = [.water: true, .sleep: true, .walk: false, .run: false, .workout: false, .routine: true]
    var times: [RoutineID: [Int]] = [.water: [540, 720, 900, 1080], .sleep: [1380], .walk: [1080], .run: [420], .workout: [1110], .routine: [1260]]
    var health: [RoutineID: Bool] = [.sleep: true, .walk: true, .run: true, .workout: true]
    var habits: [Habit] = [Habit(name: "Stretch"), Habit(name: "Read 20 pages"), Habit(name: "Meditate")]
    var waterAmount: Int = 250
    var workoutAmount: Int = 30

    func isOn(_ id: RoutineID) -> Bool { enabled[id] ?? true }
    func healthOn(_ id: RoutineID) -> Bool { health[id] ?? true }
}

struct PersistedState: Codable {
    var settings = AppSettings()
    var logs: [String: DayLog] = [:]
    var health: [String: HealthDay] = [:]
}

enum DayKey {
    private static let fmt: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
    static func of(_ date: Date) -> String { fmt.string(from: date) }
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
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Goals.init()
        self.init()
        waterML = c.value(.waterML, d.waterML)
        sleepMinutes = c.value(.sleepMinutes, d.sleepMinutes)
        steps = c.value(.steps, d.steps)
        runKm = c.value(.runKm, d.runKm)
        workoutMinutes = c.value(.workoutMinutes, d.workoutMinutes)
    }
}

extension AppSettings {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppSettings.init()
        self.init()
        enabled = c.value(.enabled, d.enabled)
        goals = c.value(.goals, d.goals)
        remind = c.value(.remind, d.remind)
        times = c.value(.times, d.times)
        health = c.value(.health, d.health)
        habits = c.value(.habits, d.habits)
        waterAmount = c.value(.waterAmount, d.waterAmount)
        workoutAmount = c.value(.workoutAmount, d.workoutAmount)
    }
}

extension DayLog {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        water = c.value(.water, [])
        runs = c.value(.runs, [])
        workoutMinutes = c.value(.workoutMinutes, 0)
        habitsDone = c.value(.habitsDone, [])
        sleep = c.value(.sleep, nil)
    }
}

extension HealthDay {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        sleep = c.value(.sleep, nil)
        sleepMinutes = c.value(.sleepMinutes, 0)
        steps = c.value(.steps, 0)
        runKm = c.value(.runKm, 0)
        runSeconds = c.value(.runSeconds, 0)
        workoutMinutes = c.value(.workoutMinutes, 0)
    }
}

extension PersistedState {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        settings = c.value(.settings, AppSettings())
        logs = c.value(.logs, [:])
        health = c.value(.health, [:])
    }
}
