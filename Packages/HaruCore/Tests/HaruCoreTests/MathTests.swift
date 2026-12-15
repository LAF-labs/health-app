import XCTest
@testable import HaruCore

final class MathTests: XCTestCase {
    private let cal: Calendar = {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Seoul")!; return c
    }()
    private func at(_ d: Int, _ h: Int, _ m: Int = 0) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 3, day: d, hour: h, minute: m))!
    }

    func testNightBoundsRunFrom6PMTo6PM() {
        for d in [at(7, 7), at(6, 23)] {
            let b = SleepMath.nightBounds(endingAround: d, calendar: cal)
            XCTAssertEqual(b.start, at(6, 18))
            XCTAssertEqual(b.end, at(7, 18))
        }
    }

    func testNightBelongsToTheDayItEnds() {
        XCTAssertEqual(SleepMath.nightDay(endingAt: at(7, 7), calendar: cal).key, "2026-03-07")
        // Ending after 6 PM counts toward the next day's night.
        XCTAssertEqual(SleepMath.nightDay(endingAt: at(6, 23), calendar: cal).key, "2026-03-07")
        XCTAssertEqual(SleepMath.nightDay(endingAt: at(6, 17), calendar: cal).key, "2026-03-06")
    }

    func testPhoneAndWatchOverlapCountsOnce() {
        let n = SleepMath.night([(at(6, 23), at(7, 3)), (at(7, 1), at(7, 7)), (at(7, 7, 30), at(7, 8))])!
        XCTAssertEqual(n.minutes, 8 * 60 + 30, accuracy: 0.001)
        XCTAssertEqual(n.window.start, at(6, 23))
        XCTAssertEqual(n.window.end, at(7, 8))
    }

    func testAfternoonNapDoesNotStretchTheNight() {
        let n = SleepMath.night([(at(6, 23), at(7, 7)), (at(7, 14), at(7, 15))])!
        XCTAssertEqual(n.minutes, 8 * 60, accuracy: 0.001)
        XCTAssertEqual(n.window.start, at(6, 23))
        XCTAssertEqual(n.window.end, at(7, 7))
    }

    func testInBedOnlyUsedWithoutAsleepSamples() {
        let asleep = [(start: at(6, 23), end: at(7, 6))]
        let bed = [(start: at(6, 22), end: at(7, 7)), (start: at(7, 22), end: at(8, 6))]
        let nights = SleepMath.nights(asleep: asleep, inBed: bed, calendar: cal)
        XCTAssertEqual(nights[Day(key: "2026-03-07")!]?.minutes ?? 0, 7 * 60, accuracy: 0.001)
        XCTAssertEqual(nights[Day(key: "2026-03-08")!]?.minutes ?? 0, 8 * 60, accuracy: 0.001)
    }

    func testStreak() {
        let today = at(10, 0)
        let met: Set<Int> = [10, 9, 8, 6]
        XCTAssertEqual(Stats.streak(today: today, calendar: cal) { met.contains(self.cal.component(.day, from: $0)) }, 3)
        // Today still open: counts from yesterday.
        let fromYesterday: Set<Int> = [9, 8]
        XCTAssertEqual(Stats.streak(today: today, calendar: cal) { fromYesterday.contains(self.cal.component(.day, from: $0)) }, 2)
        XCTAssertEqual(Stats.streak(today: today, calendar: cal) { _ in false }, 0)
        XCTAssertEqual(Stats.streak(today: today, calendar: cal) { _ in true }, 3650)
    }

    func testClockLabel() {
        XCTAssertEqual(Stats.clockLabel(hoursFromMidnight: 7.5), "7:30 AM")
        XCTAssertEqual(Stats.clockLabel(hoursFromMidnight: -1), "11:00 PM")
        XCTAssertEqual(Stats.clockLabel(hoursFromMidnight: 0), "12:00 AM")
        XCTAssertEqual(Stats.clockLabel(hoursFromMidnight: 12), "12:00 PM")
        XCTAssertEqual(Stats.clockLabel(hoursFromMidnight: 23.9999), "12:00 AM")
    }

    func testMeanAndFraction() {
        XCTAssertEqual(Stats.mean([]), 0)
        XCTAssertEqual(Stats.mean([1, 2, 3]), 2)
        XCTAssertEqual(Stats.fraction(met: 3, of: 0), 0)
        XCTAssertEqual(Stats.fraction(met: 3, of: 4), 0.75)
    }
}
