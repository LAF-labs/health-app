import XCTest
@testable import Haru

/// Day keys and wall-clock math across time zones and daylight saving.
final class CalendarTests: XCTestCase {
    private func tz(_ id: String) -> TimeZone { TimeZone(identifier: id)! }
    private func cal(_ id: String) -> Calendar {
        var c = Calendar(identifier: .gregorian); c.timeZone = tz(id); return c
    }

    func testDayKeyFollowsTheZone() {
        // 23:30 on the 7th in Seoul is already the 8th on Kiritimati (UTC+14).
        let instant = cal("Asia/Seoul").date(from: DateComponents(year: 2026, month: 3, day: 7, hour: 23, minute: 30))!
        XCTAssertEqual(DayKey.of(instant, in: tz("Asia/Seoul")), "2026-03-07")
        XCTAssertEqual(DayKey.of(instant, in: tz("Pacific/Kiritimati")), "2026-03-08")
    }

    func testStartOfDayKeyMatchesInEveryZone() {
        // Whatever the zone, that zone's start of today maps to today's key, never yesterday's.
        for id in ["Asia/Seoul", "America/Los_Angeles", "Pacific/Kiritimati", "Pacific/Pago_Pago"] {
            let c = cal(id), start = c.startOfDay(for: .now)
            let d = c.dateComponents([.year, .month, .day], from: .now)
            XCTAssertEqual(DayKey.of(start, in: tz(id)), String(format: "%04d-%02d-%02d", d.year!, d.month!, d.day!), id)
        }
    }

    func testDayKeyRoundTrips() {
        for key in ["2026-01-01", "2026-03-29", "2026-10-25", "2028-02-29"] {
            XCTAssertEqual(DayKey.of(DayKey.date(key, in: tz("Europe/Berlin"))!, in: tz("Europe/Berlin")), key)
        }
        XCTAssertNil(DayKey.date("garbage"))
    }

    func testConsecutiveDaysAcrossDSTAreOneDayApart() {
        let c = cal("America/New_York"), z = tz("America/New_York")
        let a = DayKey.date("2026-03-07", in: z)!, b = DayKey.date("2026-03-08", in: z)!, d = DayKey.date("2026-03-09", in: z)!
        XCTAssertEqual(c.dateComponents([.day], from: a, to: b).day, 1)
        XCTAssertEqual(c.dateComponents([.day], from: b, to: d).day, 1)
        XCTAssertEqual(DayKey.of(c.adding(.day, 1, to: b), in: z), "2026-03-09")
    }

    func testWallClockTimeOnSpringForwardDay() {
        // US clocks jump 2:00 → 3:00 on 2026-03-08. 7:00 AM must stay 7:00 AM, not 8:00.
        let c = cal("America/New_York")
        let wake = c.at(minutes: 7 * 60, on: DayKey.date("2026-03-08", in: c.timeZone)!)
        XCTAssertEqual(c.component(.hour, from: wake), 7)
        XCTAssertEqual(c.component(.minute, from: wake), 0)
        // Adding minutes to midnight, the old way, lands an hour late.
        let old = c.adding(.minute, 7 * 60, to: DayKey.date("2026-03-08", in: c.timeZone)!)
        XCTAssertEqual(c.component(.hour, from: old), 8)
    }

    func testWallClockTimeOnFallBackDay() {
        let c = cal("America/New_York")
        let t = c.at(minutes: 21 * 60 + 15, on: DayKey.date("2026-11-01", in: c.timeZone)!)
        XCTAssertEqual(c.component(.hour, from: t), 21)
        XCTAssertEqual(c.component(.minute, from: t), 15)
    }

    func testAtWrapsOutOfRangeMinutes() {
        let c = cal("Asia/Seoul"), day = c.startOfDay(for: .now)
        XCTAssertEqual(c.component(.hour, from: c.at(minutes: 1440 + 60, on: day)), 1)
        XCTAssertEqual(c.component(.hour, from: c.at(minutes: -60, on: day)), 23)
    }

    func testMonthStart() {
        let c = cal("Asia/Seoul"), z = c.timeZone
        let d = c.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 15))!
        XCTAssertEqual(DayKey.of(c.monthStart(0, from: d), in: z), "2026-12-01")
        XCTAssertEqual(DayKey.of(c.monthStart(1, from: d), in: z), "2027-01-01")
        XCTAssertEqual(DayKey.of(c.monthStart(-12, from: d), in: z), "2025-12-01")
    }
}

/// The hour drum rolls AM/PM over at 12, like the system picker.
final class TimeWheelTests: XCTestCase {
    func testRollingPastTwelveFlipsThePeriod() {
        XCTAssertEqual(TimeWheel.hour(from: 23, toIndex: 11), 0)   // 11 PM → 12 AM
        XCTAssertEqual(TimeWheel.hour(from: 0, toIndex: 0), 1)     // 12 AM → 1 AM
        XCTAssertEqual(TimeWheel.hour(from: 0, toIndex: 10), 23)   // 12 AM → 11 PM
        XCTAssertEqual(TimeWheel.hour(from: 11, toIndex: 11), 12)  // 11 AM → 12 PM
        XCTAssertEqual(TimeWheel.hour(from: 22, toIndex: 10), 23)  // 10 PM → 11 PM stays PM
        XCTAssertEqual(TimeWheel.hour(from: 23, toIndex: 2), 3)    // 11 PM → 3 AM in one fling
        XCTAssertEqual(TimeWheel.hour(from: 7, toIndex: 5), 6)     // 7 AM → 6 AM
    }
}
