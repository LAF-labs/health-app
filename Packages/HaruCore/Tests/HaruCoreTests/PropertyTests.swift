import XCTest
@testable import HaruCore

/// Seeded random inputs: the same failures reproduce on every run and every machine.
struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        // SplitMix64
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

final class PropertyTests: XCTestCase {
    private let runs = 500
    private let zones = ["Asia/Seoul", "America/New_York", "Europe/Berlin", "Pacific/Kiritimati",
                         "Pacific/Pago_Pago", "Australia/Lord_Howe", "Asia/Kathmandu", "UTC"]

    private func calendar(_ zone: String) -> Calendar {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: zone)!; return c
    }

    private func randomDate(_ rng: inout SeededRandom) -> Date {
        // 2020 through 2035
        Date(timeIntervalSince1970: .random(in: 1_577_836_800...2_082_758_400, using: &rng))
    }

    func testDayRoundTripsForAnyDateAndZone() {
        var rng = SeededRandom(seed: 1)
        for _ in 0..<runs {
            let zone = TimeZone(identifier: zones.randomElement(using: &rng)!)!
            let date = randomDate(&rng)
            let day = Day(date, in: zone)
            XCTAssertEqual(Day(key: day.key), day, day.key)
            let start = day.start(in: zone)
            XCTAssertLessThanOrEqual(start, date)
            XCTAssertEqual(Day(start, in: zone), day, "start of \(day.key) in \(zone.identifier)")
        }
    }

    func testReminderPlanInvariants() {
        var rng = SeededRandom(seed: 2)
        for _ in 0..<runs {
            var s = AppSettings()
            for id in RoutineID.allCases {
                s[id].isOn = Bool.random(using: &rng)
                s[id].remind = Bool.random(using: &rng)
                s[id].times = (0..<Int.random(in: 0...8, using: &rng)).map { _ in Int.random(in: 0..<1440, using: &rng) }
            }
            let met = Set(RoutineID.allCases.filter { _ in Bool.random(using: &rng) })
            let cal = calendar(zones.randomElement(using: &rng)!)
            let limit = Int.random(in: 1...64, using: &rng)
            let specs = ReminderPlan.plan(s, met: met, now: randomDate(&rng), calendar: cal, limit: limit)

            XCTAssertLessThanOrEqual(specs.count, limit)
            XCTAssertEqual(Set(specs.map(\.identifier)).count, specs.count, "identifiers are unique")
            for spec in specs {
                XCTAssertTrue(s.isOn(spec.routine) && s[spec.routine].remind, "only routines that want reminders")
            }
            // Within the limit, every unmet time is a daily repeat.
            let unmet = RoutineID.allCases.filter { s.isOn($0) && s[$0].remind && !met.contains($0) }
            let unmetTimes = unmet.flatMap { id in Set(s[id].times).map { (id, $0) } }
            if unmetTimes.count <= limit {
                let planned = Set(specs.filter(\.repeats).map(\.identifier))
                for (id, minutes) in unmetTimes {
                    XCTAssertTrue(planned.contains("\(id.rawValue)-\(minutes)-daily"))
                }
            }
        }
    }

    func testSleepUnionInvariants() {
        var rng = SeededRandom(seed: 3)
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        for _ in 0..<runs {
            let intervals = (0..<Int.random(in: 0...12, using: &rng)).map { _ -> (start: Date, end: Date) in
                let a = base.addingTimeInterval(.random(in: 0...(12 * 3600), using: &rng))
                return (a, a.addingTimeInterval(.random(in: 0...(4 * 3600), using: &rng)))
            }
            let merged = SleepMath.union(intervals)
            let total = merged.reduce(0) { $0 + $1.end.timeIntervalSince($1.start) }
            let summed = intervals.reduce(0) { $0 + $1.end.timeIntervalSince($1.start) }
            XCTAssertLessThanOrEqual(total, summed + 0.001, "never double counts")
            if let lo = intervals.map(\.start).min(), let hi = intervals.map(\.end).max() {
                XCTAssertLessThanOrEqual(total, hi.timeIntervalSince(lo) + 0.001, "never longer than the span")
            }
            for i in merged.indices.dropFirst() {
                XCTAssertLessThan(merged[i - 1].end, merged[i].start, "sorted and disjoint")
            }
            // Every input instant stays covered.
            for iv in intervals {
                XCTAssertTrue(merged.contains { $0.start <= iv.start && iv.end <= $0.end })
            }
            let shuffled = SleepMath.union(intervals.shuffled(using: &rng))
            XCTAssertEqual(shuffled.map(\.start), merged.map(\.start), "order does not matter")
            XCTAssertEqual(shuffled.map(\.end), merged.map(\.end))
        }
    }

    func testSavedStateRoundTripsForAnyContent() throws {
        var rng = SeededRandom(seed: 4)
        for _ in 0..<100 {
            var state = PersistedState()
            state.settings.goals.waterML = .random(in: 250...5000, using: &rng)
            state.settings.waterAmount = .random(in: 50...1000, using: &rng)
            for id in RoutineID.allCases {
                state.settings[id] = RoutineSettings(isOn: .random(using: &rng), remind: .random(using: &rng),
                                                     times: [Int.random(in: 0..<1440, using: &rng)], useHealth: .random(using: &rng))
            }
            for _ in 0..<Int.random(in: 0...10, using: &rng) {
                // Whole seconds: JSON keeps Date as a Double, exact for these.
                let date = Date(timeIntervalSince1970: Double(Int(randomDate(&rng).timeIntervalSince1970)))
                var log = DayLog()
                log.water = [WaterEntry(ml: .random(in: 1...1000, using: &rng), date: date)]
                log.runs = Bool.random(using: &rng) ? [RunEntry(km: 5, seconds: 1800, date: date)] : []
                log.workouts = [WorkoutEntry(minutes: .random(in: 1...120, using: &rng), date: date)]
                log.habitsDone = Set(state.settings.habits.prefix(Int.random(in: 0...3, using: &rng)).map(\.id))
                log.sleep = Bool.random(using: &rng) ? SleepWindow(start: date, end: date.addingTimeInterval(25_200)) : nil
                state.logs[Day(date)] = log
                var h = HealthDay(); h.steps = Double(Int.random(in: 0...20_000, using: &rng))
                state.health[Day(date)] = h
            }
            let back = try JSONDecoder().decode(PersistedState.self, from: JSONEncoder().encode(state))
            XCTAssertEqual(back.settings, state.settings)
            XCTAssertEqual(back.logs, state.logs)
            XCTAssertEqual(back.health, state.health)
        }
    }
}
