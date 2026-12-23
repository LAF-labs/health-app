import Foundation
import HaruCore
import HealthKit

/// Reads what moves during the day (steps, exercise minutes, runs, workouts) from Apple Health, by the
/// same rules on the iPhone and on the watch.
struct HealthReader: Sendable {
    let hk: HKHealthStore

    static var types: Set<HKObjectType> {
        [HKQuantityType(.stepCount), HKQuantityType(.distanceWalkingRunning), HKObjectType.workoutType(),
         HKQuantityType(.appleExerciseTime)]
    }

    /// The identifiers of the iPhone app and its watch app begin with this.
    private static let family = "com.laflabs.haru"

    /// Every day from `start` up to `end`, without sleep; nil when a read failed.
    func activity(from start: Date, to end: Date) async -> [Day: HealthDay]? {
        async let steps = dailySum(.stepCount, unit: .count(), from: start, to: end)
        async let exercise = dailySum(.appleExerciseTime, unit: .minute(), from: start, to: end)
        async let workouts = workoutsByDay(from: start, to: end)
        guard let s = await steps, let ex = await exercise, let w = await workouts else { return nil }
        var out: [Day: HealthDay] = [:]
        var day = start
        while day < end {
            let key = Day(day)
            var h = HealthDay()
            h.steps = s[key] ?? 0
            h.exerciseMinutes = ex[key] ?? 0
            if let wk = w[key] { h.runKm = wk.runKm; h.runSeconds = wk.runSeconds; h.workoutMinutes = wk.otherMinutes }
            out[key] = h
            day = Calendar.current.adding(.day, 1, to: day)
        }
        return out
    }

    /// Whether a query error means the read failed, rather than that there is simply no data.
    static func failed(_ error: Error?, _ what: String) -> Bool {
        guard let error else { return false }
        if let hk = error as? HKError, hk.code == .errorNoData { return false }
        Log.health.error("\(what) read failed: \(error)")
        return true
    }

    // MARK: Steps

    /// One day's total of a cumulative quantity (steps, exercise minutes); HealthKit merges the
    /// phone's and the watch's samples so nothing counts twice.
    private func dailySum(_ id: HKQuantityTypeIdentifier, unit: HKUnit, from start: Date, to end: Date) async -> [Day: Double]? {
        await withCheckedContinuation { cont in
            let q = HKStatisticsCollectionQuery(
                quantityType: HKQuantityType(id),
                quantitySamplePredicate: HKQuery.predicateForSamples(withStart: start, end: end),
                options: .cumulativeSum, anchorDate: start, intervalComponents: DateComponents(day: 1))
            q.initialResultsHandler = { _, results, error in
                if Self.failed(error, id.rawValue) { cont.resume(returning: nil); return }
                var out: [Day: Double] = [:]
                results?.enumerateStatistics(from: start, to: end) { stat, _ in
                    out[Day(stat.startDate)] = stat.sumQuantity()?.doubleValue(for: unit) ?? 0
                }
                cont.resume(returning: out as [Day: Double]?)
            }
            hk.execute(q)
        }
    }

    // MARK: Workouts

    private struct WorkoutDay { var runKm = 0.0; var runSeconds = 0.0; var otherMinutes = 0.0 }

    private func workoutsByDay(from start: Date, to end: Date) async -> [Day: WorkoutDay]? {
        let fetched: [HKWorkout]? = await withCheckedContinuation { cont in
            let pred = HKQuery.predicateForSamples(withStart: start, end: end)
            let q = HKSampleQuery(sampleType: HKObjectType.workoutType(), predicate: pred, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, s, error in
                cont.resume(returning: Self.failed(error, "workouts") ? nil : ((s as? [HKWorkout]) ?? []))
            }
            hk.execute(q)
        }
        guard let workouts = fetched else { return nil }
        var out: [Day: WorkoutDay] = [:]
        // The same session is often saved twice: by the watch and by an app such as Strava or Nike Run
        // Club. A workout that mostly overlaps one already counted (of the same kind) is that same one.
        var counted: [(start: Date, end: Date, run: Bool)] = []
        for w in workouts.sorted(by: { $0.duration > $1.duration }) {
            // Runs added in this app are already counted from the local log. The watch reads the same ones
            // under its own name, so both go by the family of identifiers.
            if w.sourceRevision.source.bundleIdentifier.hasPrefix(Self.family) { continue }
            let isRun = w.workoutActivityType == .running
            let duplicate = counted.contains { c in
                guard c.run == isRun else { return false }
                let overlap = min(c.end, w.endDate).timeIntervalSince(max(c.start, w.startDate))
                return overlap > 0.5 * min(c.end.timeIntervalSince(c.start), max(1, w.duration))
            }
            if duplicate { continue }
            counted.append((w.startDate, w.endDate, isRun))
            let key = Day(w.startDate)
            var d = out[key] ?? WorkoutDay()
            switch w.workoutActivityType {
            case .running:
                let dist = w.statistics(for: HKQuantityType(.distanceWalkingRunning))?.sumQuantity()?.doubleValue(for: .meterUnit(with: .kilo)) ?? 0
                d.runKm += dist
                d.runSeconds += w.duration
            case .walking:
                break
            default:
                d.otherMinutes += w.duration / 60
            }
            out[key] = d
        }
        return out
    }
}
