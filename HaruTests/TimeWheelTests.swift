import XCTest
@testable import Haru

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
