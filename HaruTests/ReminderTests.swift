import XCTest
@testable import Haru

/// Reminder plans keep firing however long the app stays closed, and skip a routine already met today.
@MainActor
final class ReminderTests: XCTestCase {
    private var cal: Calendar = {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Seoul")!; return c
    }()
    private func date(_ d: Int, _ h: Int, _ m: Int = 0) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: d, hour: h, minute: m))!
    }

    /// Every time the plan fires between `from` and `to`, as iOS would deliver it.
    private func fires(_ specs: [Reminders.Spec], from: Date, to: Date) -> [(RoutineID, Date)] {
        var out: [(RoutineID, Date)] = []
        for s in specs {
            if s.repeats {
                var t = from
                while let n = cal.nextDate(after: t, matching: s.components, matchingPolicy: .nextTime), n <= to {
                    out.append((s.routine, n)); t = n
                }
            } else if let n = cal.date(from: s.components), n > from, n <= to {
                out.append((s.routine, n))
            }
        }
        return out.sorted { $0.1 < $1.1 }
    }

    func testRemindersKeepComingAfterTwoWeeksAway() {
        let s = AppSettings() // water 4×, sleep and routine 1× a day
        let now = date(8, 8)
        let specs = Reminders.plan(s, met: [], now: now, calendar: cal)
        XCTAssertEqual(specs.count, 6)
        let late = fires(specs, from: date(22, 0), to: date(23, 0))
        XCTAssertEqual(late.filter { $0.0 == .water }.count, 4)
        XCTAssertEqual(late.filter { $0.0 == .sleep }.count, 1)
    }

    func testMetRoutineSkipsTodayOnlyAndComesBackNextWeek() {
        let s = AppSettings()
        let now = date(8, 10) // Tuesday 10:00, water goal met
        let specs = Reminders.plan(s, met: [.water], now: now, calendar: cal)
        let today = fires(specs, from: now, to: date(9, 0)).filter { $0.0 == .water }
        XCTAssertTrue(today.isEmpty, "no water reminders for the rest of a met day")
        let tomorrow = fires(specs, from: date(9, 0), to: date(10, 0)).filter { $0.0 == .water }
        XCTAssertEqual(tomorrow.count, 4)
        // Never opened again: next Tuesday still gets its reminders.
        let nextWeek = fires(specs, from: date(15, 0), to: date(16, 0)).filter { $0.0 == .water }
        XCTAssertEqual(nextWeek.count, 4)
        XCTAssertLessThanOrEqual(specs.count, 64)
    }

    func testEverythingMetStaysUnderTheLimit() {
        var s = AppSettings()
        for id in RoutineID.allCases {
            s.enabled[id] = true; s.remind[id] = true
            s.times[id] = [420, 540, 660, 780, 900, 1020]
        }
        let now = date(8, 6)
        let specs = Reminders.plan(s, met: Set(RoutineID.allCases), now: now, calendar: cal)
        XCTAssertLessThanOrEqual(specs.count, 64)
        XCTAssertEqual(Set(specs.map(\.identifier)).count, specs.count, "identifiers are unique")
        XCTAssertTrue(fires(specs, from: now, to: date(9, 0)).isEmpty)
        XCTAssertEqual(fires(specs, from: date(9, 0), to: date(10, 0)).count, 36)
    }

    func testRemindersOffOrNoTimesPlanNothing() {
        var s = AppSettings()
        for id in RoutineID.allCases { s.remind[id] = false }
        XCTAssertTrue(Reminders.plan(s, met: [], now: date(8, 8), calendar: cal).isEmpty)
    }
}
