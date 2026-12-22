import Foundation

/// One day as the screens show it: what was logged by hand plus what Apple Health measured, against the
/// goals. The iPhone and the watch both count from here, so they can never disagree.
public struct DayState: Codable, Sendable, Equatable {
    public var settings: AppSettings
    public var log: DayLog
    public var health: HealthDay

    public init(settings: AppSettings = AppSettings(), log: DayLog = DayLog(), health: HealthDay = HealthDay()) {
        self.settings = settings; self.log = log; self.health = health
    }

    public var waterML: Int { log.water.reduce(0) { $0 + $1.ml } }

    public var sleep: SleepWindow? {
        log.sleep ?? (settings.healthOn(.sleep) ? health.sleep : nil)
    }

    public var sleepMinutes: Double {
        if let manual = log.sleep { return manual.minutes }
        return settings.healthOn(.sleep) ? health.sleepMinutes : 0
    }

    public var steps: Double { settings.healthOn(.walk) ? health.steps : 0 }

    public var runKm: Double {
        log.runs.reduce(0) { $0 + $1.km } + (settings.healthOn(.run) ? health.runKm : 0)
    }

    public var runSeconds: Double {
        log.runs.reduce(0) { $0 + $1.seconds } + (settings.healthOn(.run) ? health.runSeconds : 0)
    }

    public var workoutMinutes: Double {
        log.workoutMinutes + (settings.healthOn(.workout) ? health.activeMinutes : 0)
    }

    public var habitsDone: Int {
        log.habitsDone.intersection(settings.habits.map(\.id)).count
    }

    public func value(_ id: RoutineID) -> Double {
        switch id {
        case .water: Double(waterML)
        case .sleep: sleepMinutes
        case .walk: steps
        case .run: runKm
        case .workout: workoutMinutes
        case .routine: Double(habitsDone)
        }
    }

    public func progress(_ id: RoutineID) -> Double {
        min(1, value(id) / max(0.0001, settings.goal(id)))
    }
}

extension AppSettings {
    /// The day's goal for one routine, in the unit its value is counted in.
    public func goal(_ id: RoutineID) -> Double {
        switch id {
        case .water: Double(goals.waterML)
        case .sleep: Double(goals.sleepMinutes)
        case .walk: Double(goals.steps)
        case .run: goals.runKm
        case .workout: Double(goals.workoutMinutes)
        case .routine: Double(max(1, habits.count))
        }
    }

    /// The routines with a page of their own. Never empty: there is always something to turn to.
    public var pages: [RoutineID] { enabledIDs.isEmpty ? [.water] : enabledIDs }
}

extension HealthDay {
    /// Today as two devices measured it. Each may be behind the other (the watch counts a step first,
    /// the iPhone hears of it later), and a day only ever grows, so the larger number is the newer one.
    public func merged(with other: HealthDay) -> HealthDay {
        var out = self
        if other.sleepMinutes > sleepMinutes { out.sleep = other.sleep; out.sleepMinutes = other.sleepMinutes }
        out.steps = max(steps, other.steps)
        // Distance and time belong together: never the distance of one with the time of the other.
        if other.runKm > runKm { out.runKm = other.runKm; out.runSeconds = other.runSeconds }
        out.workoutMinutes = max(workoutMinutes, other.workoutMinutes)
        out.exerciseMinutes = max(exerciseMinutes, other.exerciseMinutes)
        return out
    }
}
