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
        let shown = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Water, \(value)")).firstMatch
        XCTAssertTrue(shown.waitForExistence(timeout: 5), "\(value)% shows", line: line)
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
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "200")).firstMatch.waitForExistence(timeout: 5))
        shot("amount")
        plus.tap()
        // 1,400 ml: the hold itself logged nothing.
        percent(70)

        // The next light tap works again.
        plus.tap()
        percent(75)
    }

    func testClosingTheSheetLogsNothing() {
        plus.press(forDuration: 1)
        XCTAssertTrue(app.buttons["More Water"].firstMatch.waitForExistence(timeout: 5))
        app.swipeDown()
        if app.buttons["More Water"].firstMatch.exists { app.buttons.element(boundBy: 0).tap() }
        percent(60)
    }
}
