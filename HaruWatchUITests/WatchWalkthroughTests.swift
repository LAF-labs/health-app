import XCTest

/// The water page used as a wrist would use it, on the sample day (1,200 of 2,000 ml).
@MainActor
final class WatchWalkthroughTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-demoData", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        XCTAssertTrue(plus.waitForExistence(timeout: 20))
        percent(60)
    }

    private var plus: XCUIElement { app.buttons["Add water"].firstMatch }

    private func percent(_ value: Int, line: UInt = #line) {
        XCTAssertTrue(says("Water, \(value)").waitForExistence(timeout: 5), "\(value)% shows\n\(app.debugDescription)", line: line)
    }

    /// The number is one element of its own kind, not a plain text.
    private func says(_ words: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", words)).firstMatch
    }

    private func shot(_ name: String) {
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
    }

    func testATapLogsAHundredAndUndoTakesItBack() {
        plus.tap()
        percent(65)
        shot("tap")
        app.buttons["Undo"].firstMatch.tap()
        percent(60)
    }

    func testHoldingChoosesTheAmount() {
        plus.press(forDuration: 1)
        let more = app.buttons["More Water"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 5), "the sheet is up")
        more.tap()
        more.tap()
        XCTAssertTrue(says("Water, 200").waitForExistence(timeout: 5))
        shot("amount")
        // The page's + stays in the tree under the sheet; the sheet's check comes after it.
        let named = app.buttons.matching(identifier: "Add water")
        XCTAssertEqual(named.count, 2, "the page's + and the sheet's check")
        named.element(boundBy: named.count - 1).tap()
        XCTAssertTrue(more.waitForNonExistence(timeout: 5), "the sheet is gone")
        // 1,400 ml: the hold itself logged nothing.
        percent(70)

        // The next light tap works again.
        plus.tap()
        percent(75)
    }

    func testClosingTheSheetLogsNothing() {
        plus.press(forDuration: 1)
        XCTAssertTrue(app.buttons["More Water"].firstMatch.waitForExistence(timeout: 5))
        // The system's X, whose name changes between versions of watchOS.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.155, dy: 0.145)).tap()
        XCTAssertTrue(app.buttons["More Water"].firstMatch.waitForNonExistence(timeout: 5), "the sheet is gone")
        percent(60)
    }
}
