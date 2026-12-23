import Foundation
import HaruCore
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
    /// When every day up to today was last read, so a return after a long absence fills the gap.
    private var lastFullRefresh: Date?

    static var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    init(store: AppStore) {
        self.store = store
        store.healthService = self
    }

    private var readTypes: Set<HKObjectType> {
        HealthReader.types.union([HKCategoryType(.sleepAnalysis)])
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
            Log.health.error("authorization request failed: \(error)")
            return
        }
        UserDefaults.standard.set(true, forKey: Self.askedKey)
        store?.healthAsked = true
        startObservers()
        await refresh(days: 60)
    }

    private static let askedKey = "healthAsked"

    /// The access sheet was answered on an earlier launch (or 1.0, which asked on every launch).
    static var askedBefore: Bool {
        UserDefaults.standard.bool(forKey: askedKey) || UserDefaults.standard.bool(forKey: "launchedBefore")
    }

    /// Called at launch, before any view: when Apple Health wakes the app in the background to deliver
    /// new samples, the observer queries must already be there to receive them, or the delivery is lost
    /// and HealthKit slows its retries. Only once access was asked for, so launch never shows the sheet.
    func resumeObservers() {
        guard Self.isAvailable, Self.askedBefore else { return }
        store?.healthAsked = true
        startObservers()
    }

    /// Whether the person has already answered the Apple Health access sheet. Read access itself
    /// cannot be seen (HealthKit hides it); the Health app is where they change it.
    func hasAsked() async -> Bool {
        guard Self.isAvailable else { return false }
        do {
            return try await hk.statusForAuthorizationRequest(toShare: shareTypes, read: readTypes) == .unnecessary
        } catch {
            Log.health.error("authorization status failed: \(error)")
            return false
        }
    }

    private func startObservers() {
        guard observers.isEmpty else { return }
        let types: [HKSampleType] = [HKCategoryType(.sleepAnalysis), HKQuantityType(.stepCount), HKObjectType.workoutType()]
        for type in types {
            let name = type.identifier
            let q = HKObserverQuery(sampleType: type, predicate: nil) { [weak self] _, completion, error in
                if let error { Log.health.error("observer for \(name) failed: \(error)") }
                // HealthKit allows the completion handler on any thread; it is just not marked Sendable.
                let done = UncheckedSendable(completion)
                Task { @MainActor in
                    await self?.refresh(days: 3)
                    done.value()
                }
            }
            hk.execute(q)
            observers.append(q)
            hk.enableBackgroundDelivery(for: type, frequency: .hourly) { ok, error in
                if !ok { Log.health.error("background delivery for \(name) not enabled: \(String(describing: error))") }
            }
        }
    }

    /// Re-reads the last `days` days, debounced.
    func refreshSoon(days: Int = 3) {
        var days = days
        if let last = lastFullRefresh, let now = store?.clock.now {
            let gap = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: last), to: now).day ?? 0
            days = max(days, min(60, gap + 2))
        }
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 250_000_000)
            if Task.isCancelled { return }
            await self?.refresh(days: days)
        }
    }

    func refresh(days: Int) async {
        guard Self.isAvailable, let store else { return }
        let signpost = Log.signposter.beginInterval("health refresh", "\(days) days")
        defer { Log.signposter.endInterval("health refresh", signpost) }
        let cal = Calendar.current
        let end = cal.adding(.day, 1, to: cal.startOfDay(for: store.clock.now))
        let start = cal.adding(.day, -days, to: end)

        async let activity = HealthReader(hk: hk).activity(from: start, to: end)
        async let sleep = sleepByDay(from: start, to: end)
        // A failed read (for example while the phone is locked, when Apple Health is unreadable)
        // must not replace good cached days with zeros.
        guard var out = await activity, let nights = await sleep else {
            Log.health.notice("refresh skipped: a read failed (phone locked?), keeping cached days")
            return
        }
        for (day, night) in nights where out[day] != nil {
            out[day]?.sleep = night.window
            out[day]?.sleepMinutes = night.minutes
        }
        store.setHealth(out)
        lastFullRefresh = store.clock.now
    }

    // MARK: Sleep

    /// A night belongs to the day it ends on (window 6 PM the evening before → 6 PM); see `SleepMath`.
    private func sleepByDay(from start: Date, to end: Date) async -> [Day: (window: SleepWindow, minutes: Double)]? {
        let fetched: [HKCategorySample]? = await withCheckedContinuation { cont in
            let pred = HKQuery.predicateForSamples(withStart: start.addingTimeInterval(-6 * 3600), end: end)
            let q = HKSampleQuery(sampleType: HKCategoryType(.sleepAnalysis), predicate: pred, limit: HKObjectQueryNoLimit,
                                  sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]) { _, s, error in
                cont.resume(returning: HealthReader.failed(error, "sleep") ? nil : ((s as? [HKCategorySample]) ?? []))
            }
            hk.execute(q)
        }
        guard let fetchedSamples = fetched else { return nil }
        let asleepValues: Set<Int> = [HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue, HKCategoryValueSleepAnalysis.asleepCore.rawValue,
                                      HKCategoryValueSleepAnalysis.asleepDeep.rawValue, HKCategoryValueSleepAnalysis.asleepREM.rawValue]
        let inBedValue = HKCategoryValueSleepAnalysis.inBed.rawValue
        // This app's own samples are sleep adjusted here, which the local log already holds (and shows
        // first); reading them back would bring an adjustment back after Erase all records.
        let mine = HKSource.default().bundleIdentifier
        let samples = fetchedSamples.filter { $0.sourceRevision.source.bundleIdentifier != mine }
        let asleep = samples.filter { asleepValues.contains($0.value) }.map { (start: $0.startDate, end: $0.endDate) }
        let inBed = samples.filter { $0.value == inBedValue }.map { (start: $0.startDate, end: $0.endDate) }
        return SleepMath.nights(asleep: asleep, inBed: inBed, calendar: Calendar.current)
    }

    /// The 6 PM to 6 PM window a night is counted in.
    static func nightBounds(endingAround date: Date) -> (start: Date, end: Date) {
        SleepMath.nightBounds(endingAround: date, calendar: Calendar.current)
    }

    // MARK: Writing

    func saveWater(_ entry: WaterEntry) {
        guard Self.isAvailable, hk.authorizationStatus(for: HKQuantityType(.dietaryWater)) == .sharingAuthorized else { return }
        let q = HKQuantity(unit: .literUnit(with: .milli), doubleValue: Double(entry.ml))
        let sample = HKQuantitySample(type: HKQuantityType(.dietaryWater), quantity: q, start: entry.date, end: entry.date,
                                      metadata: [HKMetadataKeySyncIdentifier: entry.id.uuidString, HKMetadataKeySyncVersion: 1])
        waterSamples[entry.id] = sample
        hk.save(sample) { ok, error in
            if !ok { Log.health.error("saving water failed: \(String(describing: error))") }
        }
    }

    func deleteWater(_ entry: WaterEntry) {
        guard Self.isAvailable else { return }
        if let s = waterSamples.removeValue(forKey: entry.id) {
            hk.delete(s) { ok, error in
                if !ok { Log.health.error("deleting water failed: \(String(describing: error))") }
            }
            return
        }
        let pred = HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeySyncIdentifier, allowedValues: [entry.id.uuidString])
        hk.deleteObjects(of: HKQuantityType(.dietaryWater), predicate: pred) { ok, _, error in
            if !ok { Log.health.error("deleting water failed: \(String(describing: error))") }
        }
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
                // Tagged like water, so the run can be found again to delete it after a relaunch.
                try await builder.addMetadata([HKMetadataKeySyncIdentifier: run.id.uuidString, HKMetadataKeySyncVersion: 1])
                try await builder.endCollection(at: end)
                if let w = try await builder.finishWorkout() { runWorkouts[run.id] = w }
            } catch {
                Log.health.error("saving run failed: \(error)")
            }
        }
    }

    func deleteRun(_ run: RunEntry) {
        guard Self.isAvailable else { return }
        if let w = runWorkouts.removeValue(forKey: run.id) {
            hk.delete(w) { ok, error in
                if !ok { Log.health.error("deleting run failed: \(String(describing: error))") }
            }
            return
        }
        // Not saved in this launch: find it by its sync identifier.
        let tagged = HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeySyncIdentifier, allowedValues: [run.id.uuidString])
        // Runs saved before 1.1 carry no identifier: our own running workout with the same span.
        let start = run.date.addingTimeInterval(-run.seconds), end = run.date
        hk.deleteObjects(of: HKObjectType.workoutType(), predicate: tagged) { [hk] ok, count, error in
            if !ok { Log.health.error("deleting run failed: \(String(describing: error))") }
            guard ok, count == 0 else { return }
            let sameSpan = NSCompoundPredicate(andPredicateWithSubpredicates: [
                HKQuery.predicateForObjects(from: HKSource.default()),
                HKQuery.predicateForSamples(withStart: start.addingTimeInterval(-1), end: end.addingTimeInterval(1), options: .strictStartDate),
                HKQuery.predicateForWorkouts(with: .running),
            ])
            hk.deleteObjects(of: HKObjectType.workoutType(), predicate: sameSpan) { ok, _, error in
                if !ok { Log.health.error("deleting older run failed: \(String(describing: error))") }
            }
        }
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
        hk.deleteObjects(of: type, predicate: mine) { [hk] ok, _, error in
            if !ok { Log.health.error("replacing adjusted sleep failed: \(String(describing: error))") }
            hk.save(sample) { ok, error in
                if !ok { Log.health.error("saving adjusted sleep failed: \(String(describing: error))") }
            }
        }
    }

    /// Removes this app's own adjustment of that night; samples from other sources stay.
    func deleteSleep(_ window: SleepWindow) {
        let type = HKCategoryType(.sleepAnalysis)
        guard Self.isAvailable, hk.authorizationStatus(for: type) == .sharingAuthorized else { return }
        let night = Self.nightBounds(endingAround: window.end)
        let mine = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForObjects(from: HKSource.default()),
            HKQuery.predicateForSamples(withStart: night.start, end: night.end),
        ])
        hk.deleteObjects(of: type, predicate: mine) { ok, _, error in
            if !ok { Log.health.error("deleting adjusted sleep failed: \(String(describing: error))") }
        }
    }
}
