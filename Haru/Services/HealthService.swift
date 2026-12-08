import Foundation
import HealthKit

/// Reads sleep, steps, runs and workouts from Apple Health automatically and
/// writes what the person logs here (water, manual runs, adjusted sleep) back to it.
@MainActor
final class HealthService {
    private let hk = HKHealthStore()
    private weak var store: AppStore?
    private var observers: [HKObserverQuery] = []
    private var refreshTask: Task<Void, Never>?
    private var waterSamples: [UUID: HKQuantitySample] = [:]
    private var runWorkouts: [UUID: HKWorkout] = [:]

    static var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    init(store: AppStore) {
        self.store = store
        store.healthService = self
    }

    private var readTypes: Set<HKObjectType> {
        [HKCategoryType(.sleepAnalysis), HKQuantityType(.stepCount), HKQuantityType(.distanceWalkingRunning),
         HKObjectType.workoutType(), HKQuantityType(.dietaryWater)]
    }

    private var shareTypes: Set<HKSampleType> {
        [HKQuantityType(.dietaryWater), HKObjectType.workoutType(), HKQuantityType(.distanceWalkingRunning),
         HKCategoryType(.sleepAnalysis)]
    }

    /// Asks once for access, then starts listening for new data.
    func start() async {
        guard Self.isAvailable else { return }
        do {
            try await hk.requestAuthorization(toShare: shareTypes, read: readTypes)
        } catch {
            return
        }
        startObservers()
        await refresh(days: 60)
    }

    private func startObservers() {
        guard observers.isEmpty else { return }
        let types: [HKSampleType] = [HKCategoryType(.sleepAnalysis), HKQuantityType(.stepCount), HKObjectType.workoutType()]
        for type in types {
            let q = HKObserverQuery(sampleType: type, predicate: nil) { [weak self] _, completion, _ in
                Task { @MainActor in
                    await self?.refresh(days: 3)
                    completion()
                }
            }
            hk.execute(q)
            observers.append(q)
            hk.enableBackgroundDelivery(for: type, frequency: .hourly) { _, _ in }
        }
    }

    /// Re-reads the last `days` days, debounced.
    func refreshSoon(days: Int = 3) {
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 250_000_000)
            if Task.isCancelled { return }
            await self?.refresh(days: days)
        }
    }

    func refresh(days: Int) async {
        guard Self.isAvailable, let store else { return }
        let cal = Calendar.current
        let end = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: .now))!
        let start = cal.date(byAdding: .day, value: -days, to: end)!

        async let steps = dailySteps(from: start, to: end)
        async let sleep = sleepByDay(from: start, to: end)
        async let workouts = workoutsByDay(from: start, to: end)
        let (s, sl, w) = await (steps, sleep, workouts)

        var out: [String: HealthDay] = [:]
        var day = start
        while day < end {
            let key = DayKey.of(day)
            var h = HealthDay()
            h.steps = s[key] ?? 0
            if let night = sl[key] { h.sleep = night.window; h.sleepMinutes = night.minutes }
            if let wk = w[key] { h.runKm = wk.runKm; h.runSeconds = wk.runSeconds; h.workoutMinutes = wk.otherMinutes }
            out[key] = h
            day = cal.date(byAdding: .day, value: 1, to: day)!
        }
        store.setHealth(out)
    }

    // MARK: Steps

    private func dailySteps(from start: Date, to end: Date) async -> [String: Double] {
        await withCheckedContinuation { cont in
            let q = HKStatisticsCollectionQuery(
                quantityType: HKQuantityType(.stepCount),
                quantitySamplePredicate: HKQuery.predicateForSamples(withStart: start, end: end),
                options: .cumulativeSum, anchorDate: start, intervalComponents: DateComponents(day: 1))
            q.initialResultsHandler = { _, results, _ in
                var out: [String: Double] = [:]
                results?.enumerateStatistics(from: start, to: end) { stat, _ in
                    out[DayKey.of(stat.startDate)] = stat.sumQuantity()?.doubleValue(for: .count()) ?? 0
                }
                cont.resume(returning: out)
            }
            hk.execute(q)
        }
    }

    // MARK: Sleep

    private struct Night { var window: SleepWindow; var minutes: Double }

    /// A night belongs to the day it ends on (window 6 PM the evening before → 6 PM).
    private func sleepByDay(from start: Date, to end: Date) async -> [String: Night] {
        let samples: [HKCategorySample] = await withCheckedContinuation { cont in
            let pred = HKQuery.predicateForSamples(withStart: start.addingTimeInterval(-6 * 3600), end: end)
            let q = HKSampleQuery(sampleType: HKCategoryType(.sleepAnalysis), predicate: pred, limit: HKObjectQueryNoLimit,
                                  sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]) { _, s, _ in
                cont.resume(returning: (s as? [HKCategorySample]) ?? [])
            }
            hk.execute(q)
        }
        let asleep: Set<Int> = [HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue, HKCategoryValueSleepAnalysis.asleepCore.rawValue,
                                HKCategoryValueSleepAnalysis.asleepDeep.rawValue, HKCategoryValueSleepAnalysis.asleepREM.rawValue]
        let cal = Calendar.current
        var buckets: [String: [(Date, Date)]] = [:]
        for s in samples where asleep.contains(s.value) {
            let key = DayKey.of(cal.startOfDay(for: s.endDate.addingTimeInterval(6 * 3600)))
            buckets[key, default: []].append((s.startDate, s.endDate))
        }
        var out: [String: Night] = [:]
        for (key, list) in buckets {
            // Union of intervals so phone + watch never double count.
            let sorted = list.sorted { $0.0 < $1.0 }
            var merged: [(Date, Date)] = []
            for iv in sorted {
                if let last = merged.last, iv.0 <= last.1 { merged[merged.count - 1].1 = max(last.1, iv.1) } else { merged.append(iv) }
            }
            let minutes = merged.reduce(0.0) { $0 + $1.1.timeIntervalSince($1.0) / 60 }
            if let first = merged.first, let last = merged.last {
                out[key] = Night(window: SleepWindow(start: first.0, end: last.1), minutes: minutes)
            }
        }
        return out
    }

    /// The 6 PM to 6 PM window a night is counted in.
    static func nightBounds(endingAround date: Date) -> (start: Date, end: Date) {
        let cal = Calendar.current
        let day = cal.startOfDay(for: date.addingTimeInterval(6 * 3600))
        return (day.addingTimeInterval(-6 * 3600), day.addingTimeInterval(18 * 3600))
    }

    // MARK: Workouts

    private struct WorkoutDay { var runKm = 0.0; var runSeconds = 0.0; var otherMinutes = 0.0 }

    private func workoutsByDay(from start: Date, to end: Date) async -> [String: WorkoutDay] {
        let workouts: [HKWorkout] = await withCheckedContinuation { cont in
            let pred = HKQuery.predicateForSamples(withStart: start, end: end)
            let q = HKSampleQuery(sampleType: HKObjectType.workoutType(), predicate: pred, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, s, _ in
                cont.resume(returning: (s as? [HKWorkout]) ?? [])
            }
            hk.execute(q)
        }
        let mine = HKSource.default()
        var out: [String: WorkoutDay] = [:]
        for w in workouts {
            // Runs added in this app are already counted from the local log.
            if w.sourceRevision.source == mine { continue }
            let key = DayKey.of(w.startDate)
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

    // MARK: Writing

    func saveWater(_ entry: WaterEntry) {
        guard Self.isAvailable, hk.authorizationStatus(for: HKQuantityType(.dietaryWater)) == .sharingAuthorized else { return }
        let q = HKQuantity(unit: .literUnit(with: .milli), doubleValue: Double(entry.ml))
        let sample = HKQuantitySample(type: HKQuantityType(.dietaryWater), quantity: q, start: entry.date, end: entry.date,
                                      metadata: [HKMetadataKeySyncIdentifier: entry.id.uuidString, HKMetadataKeySyncVersion: 1])
        waterSamples[entry.id] = sample
        hk.save(sample) { _, _ in }
    }

    func deleteWater(_ entry: WaterEntry) {
        guard Self.isAvailable else { return }
        if let s = waterSamples.removeValue(forKey: entry.id) {
            hk.delete(s) { _, _ in }
            return
        }
        let pred = HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeySyncIdentifier, allowedValues: [entry.id.uuidString])
        hk.deleteObjects(of: HKQuantityType(.dietaryWater), predicate: pred) { _, _, _ in }
    }

    func saveRun(_ run: RunEntry) {
        guard Self.isAvailable, hk.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized else { return }
        let config = HKWorkoutConfiguration()
        config.activityType = .running
        config.locationType = .outdoor
        let builder = HKWorkoutBuilder(healthStore: hk, configuration: config, device: .local())
        let start = run.date.addingTimeInterval(-run.seconds)
        let end = run.date
        Task {
            do {
                try await builder.beginCollection(at: start)
                let dist = HKQuantitySample(type: HKQuantityType(.distanceWalkingRunning),
                                            quantity: HKQuantity(unit: .meterUnit(with: .kilo), doubleValue: run.km),
                                            start: start, end: end)
                try await builder.addSamples([dist])
                try await builder.endCollection(at: end)
                if let w = try await builder.finishWorkout() { runWorkouts[run.id] = w }
            } catch {}
        }
    }

    func deleteRun(_ run: RunEntry) {
        guard Self.isAvailable else { return }
        if let w = runWorkouts.removeValue(forKey: run.id) {
            hk.delete(w) { _, _ in }
            return
        }
        // Not saved in this launch: find our own running workout with the same span.
        let start = run.date.addingTimeInterval(-run.seconds)
        let pred = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForObjects(from: HKSource.default()),
            HKQuery.predicateForSamples(withStart: start.addingTimeInterval(-1), end: run.date.addingTimeInterval(1), options: .strictStartDate),
            HKQuery.predicateForWorkouts(with: .running),
        ])
        hk.deleteObjects(of: HKObjectType.workoutType(), predicate: pred) { _, _, _ in }
    }

    func saveSleep(_ window: SleepWindow) {
        let type = HKCategoryType(.sleepAnalysis)
        guard Self.isAvailable, hk.authorizationStatus(for: type) == .sharingAuthorized else { return }
        let sample = HKCategorySample(type: type, value: HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue,
                                      start: window.start, end: window.end)
        // Replace an earlier adjustment of the same night instead of stacking samples.
        let night = Self.nightBounds(endingAround: window.end)
        let mine = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForObjects(from: HKSource.default()),
            HKQuery.predicateForSamples(withStart: night.start, end: night.end),
        ])
        hk.deleteObjects(of: type, predicate: mine) { [hk] _, _, _ in
            hk.save(sample) { _, _ in }
        }
    }
}
