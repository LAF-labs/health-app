import XCTest
@testable import HaruCore

/// Reminder plans keep firing however long the app stays closed, and skip a routine already met today.
final class ReminderPlanTests: XCTestCase {
    private let cal: Calendar = {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Seoul")!; return c
    }()
    private func date(_ d: Int, _ h: Int, _ m: Int = 0) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: d, hour: h, minute: m))!
    }

    /// Every time the plan fires between `from` and `to`, as iOS would deliver it.
    private func fires(_ specs: [ReminderPlan.Spec], from: Date, to: Date) -> [(RoutineID, Date)] {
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
        let specs = ReminderPlan.plan(s, met: [], now: date(8, 8), calendar: cal)
        XCTAssertEqual(specs.count, 6)
        let late = fires(specs, from: date(22, 0), to: date(23, 0))
        XCTAssertEqual(late.filter { $0.0 == .water }.count, 4)
        XCTAssertEqual(late.filter { $0.0 == .sleep }.count, 1)
    }

    func testMetRoutineSkipsTodayOnlyAndComesBackNextWeek() {
        let s = AppSettings()
        let now = date(8, 10) // Tuesday 10:00, water goal met
        let specs = ReminderPlan.plan(s, met: [.water], now: now, calendar: cal)
        let today = fires(specs, from: now, to: date(9, 0)).filter { $0.0 == .water }
        XCTAssertTrue(today.isEmpty, "no water reminders for the rest of a met day")
        XCTAssertEqual(fires(specs, from: date(9, 0), to: date(10, 0)).filter { $0.0 == .water }.count, 4)
        // Never opened again: next Tuesday still gets its reminders.
        XCTAssertEqual(fires(specs, from: date(15, 0), to: date(16, 0)).filter { $0.0 == .water }.count, 4)
        XCTAssertLessThanOrEqual(specs.count, 64)
    }

    func testEverythingMetStaysUnderTheLimit() {
        var s = AppSettings()
        for id in RoutineID.allCases {
            s[id].isOn = true; s[id].remind = true
            s[id].times = [420, 540, 660, 780, 900, 1020]
        }
        let now = date(8, 6)
        let specs = ReminderPlan.plan(s, met: Set(RoutineID.allCases), now: now, calendar: cal)
        XCTAssertLessThanOrEqual(specs.count, 64)
        XCTAssertEqual(Set(specs.map(\.identifier)).count, specs.count, "identifiers are unique")
        // Only sleep still reminds today: last night's sleep says nothing about tonight.
        XCTAssertTrue(fires(specs, from: now, to: date(9, 0)).allSatisfy { $0.0 == .sleep })
        XCTAssertEqual(fires(specs, from: now, to: date(9, 0)).count, 6)
        XCTAssertEqual(fires(specs, from: date(9, 0), to: date(10, 0)).count, 36)
    }

    func testRemindersOffOrNoTimesPlanNothing() {
        var s = AppSettings()
        for id in RoutineID.allCases { s[id].remind = false }
        XCTAssertTrue(ReminderPlan.plan(s, met: [], now: date(8, 8), calendar: cal).isEmpty)
    }

    func testTurnedOffRoutineGetsNoReminders() {
        var s = AppSettings()
        s[.water].isOn = false
        XCTAssertFalse(ReminderPlan.plan(s, met: [], now: date(8, 8), calendar: cal).contains { $0.routine == .water })
    }

    /// Last night's sleep meets today's goal, but tonight's wind-down reminder is for the next night.
    func testGoodNightDoesNotSilenceTonightsSleepReminder() {
        let s = AppSettings()
        let specs = ReminderPlan.plan(s, met: [.sleep], now: date(8, 9), calendar: cal)
        let tonight = fires(specs, from: date(8, 9), to: date(9, 0))
        XCTAssertEqual(tonight.filter { $0.0 == .sleep }.count, 1)
    }
}
