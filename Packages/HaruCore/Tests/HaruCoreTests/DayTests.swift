import XCTest
@testable import HaruCore

/// Day keys and wall-clock math across time zones and daylight saving.
final class DayTests: XCTestCase {
    private func tz(_ id: String) -> TimeZone { TimeZone(identifier: id)! }
    private func cal(_ id: String) -> Calendar {
        var c = Calendar(identifier: .gregorian); c.timeZone = tz(id); return c
    }
    private func day(_ key: String) -> Day { Day(key: key)! }

    func testDayFollowsTheZone() {
        // 23:30 on the 7th in Seoul is already the 8th on Kiritimati (UTC+14).
        let instant = cal("Asia/Seoul").date(from: DateComponents(year: 2026, month: 3, day: 7, hour: 23, minute: 30))!
        XCTAssertEqual(Day(instant, in: tz("Asia/Seoul")).key, "2026-03-07")
        XCTAssertEqual(Day(instant, in: tz("Pacific/Kiritimati")).key, "2026-03-08")
    }

    func testStartOfDayMatchesInEveryZone() {
        // Whatever the zone, that zone's start of today maps to today, never yesterday.
        for id in ["Asia/Seoul", "America/Los_Angeles", "Pacific/Kiritimati", "Pacific/Pago_Pago"] {
            let c = cal(id), start = c.startOfDay(for: .now)
            let d = c.dateComponents([.year, .month, .day], from: .now)
            XCTAssertEqual(Day(start, in: tz(id)).key, String(format: "%04d-%02d-%02d", d.year!, d.month!, d.day!), id)
        }
    }

    func testKeysRoundTrip() {
        for key in ["2026-01-01", "2026-03-29", "2026-10-25", "2028-02-29"] {
            XCTAssertEqual(Day(day(key).start(in: tz("Europe/Berlin")), in: tz("Europe/Berlin")).key, key)
        }
    }

    func testMalformedKeysAreRejected() {
        for key in ["garbage", "", "2026-3-7", "2026-13-01", "2026-02-30", "2027-02-29", "2026-00-10", "2026-01-32", "20260-01-01", "2026-01-01-"] {
            XCTAssertNil(Day(key: key), key)
        }
    }

    func testOrderFollowsTheCalendar() {
        XCTAssertLessThan(day("2026-01-31"), day("2026-02-01"))
        XCTAssertLessThan(day("2025-12-31"), day("2026-01-01"))
    }

    func testConsecutiveDaysAcrossDSTAreOneDayApart() {
        let c = cal("America/New_York"), z = tz("America/New_York")
        let a = day("2026-03-07").start(in: z), b = day("2026-03-08").start(in: z), d = day("2026-03-09").start(in: z)
        XCTAssertEqual(c.dateComponents([.day], from: a, to: b).day, 1)
        XCTAssertEqual(c.dateComponents([.day], from: b, to: d).day, 1)
        XCTAssertEqual(Day(c.adding(.day, 1, to: b), in: z).key, "2026-03-09")
    }

    func testWallClockTimeOnSpringForwardDay() {
        // US clocks jump 2:00 → 3:00 on 2026-03-08. 7:00 AM must stay 7:00 AM, not 8:00.
        let c = cal("America/New_York")
        let wake = c.at(minutes: 7 * 60, on: day("2026-03-08").start(in: c.timeZone))
        XCTAssertEqual(c.component(.hour, from: wake), 7)
        XCTAssertEqual(c.component(.minute, from: wake), 0)
        // Adding minutes to midnight, the old way, lands an hour late.
        let old = c.adding(.minute, 7 * 60, to: day("2026-03-08").start(in: c.timeZone))
        XCTAssertEqual(c.component(.hour, from: old), 8)
    }

    func testWallClockTimeOnFallBackDay() {
        let c = cal("America/New_York")
        let t = c.at(minutes: 21 * 60 + 15, on: day("2026-11-01").start(in: c.timeZone))
        XCTAssertEqual(c.component(.hour, from: t), 21)
        XCTAssertEqual(c.component(.minute, from: t), 15)
    }

    func testAtWrapsOutOfRangeMinutes() {
        let c = cal("Asia/Seoul"), d = c.startOfDay(for: .now)
        XCTAssertEqual(c.component(.hour, from: c.at(minutes: 1440 + 60, on: d)), 1)
        XCTAssertEqual(c.component(.hour, from: c.at(minutes: -60, on: d)), 23)
    }

    func testMonthStart() {
        let c = cal("Asia/Seoul"), z = c.timeZone
        let d = c.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 15))!
        XCTAssertEqual(Day(c.monthStart(0, from: d), in: z).key, "2026-12-01")
        XCTAssertEqual(Day(c.monthStart(1, from: d), in: z).key, "2027-01-01")
        XCTAssertEqual(Day(c.monthStart(-12, from: d), in: z).key, "2025-12-01")
    }

    func testLevels() {
        XCTAssertEqual(Level(value: 0, goal: 2000), .none)
        XCTAssertEqual(Level(value: 100, goal: 2000), .some)
        XCTAssertEqual(Level(value: 2000, goal: 2000), .met)
        XCTAssertEqual(Level(value: 5000, goal: 2000, isFuture: true), .future)
        XCTAssertLessThan(Level.some, Level.met)
    }

    func testClocks() {
        let t = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertEqual(AppClock.fixed(t).now, t)
        let running = AppClock.starting(at: t)
        XCTAssertEqual(running.now.timeIntervalSince(t), 0, accuracy: 5)
    }
}
