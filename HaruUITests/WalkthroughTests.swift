import XCTest

/// The automated half of hands-on QA: walks through the app like a person would, on a pinned date
/// with demo data, and keeps a screenshot of every screen in the test result. It catches crashes and
/// dead taps; whether the screens still feel like the design is for a human to judge from the shots.
@MainActor
final class WalkthroughTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-demoData", "-fixedDate", "2026-03-14T09:41:00", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
    }

    private func shot(_ name: String) {
        // Let springs and fades settle so the picture is the resting state.
        Thread.sleep(forTimeInterval: 0.8)
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    private func tap(_ label: String, file: StaticString = #filePath, line: UInt = #line) {
        let button = app.buttons[label].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5), "no button \(label)", file: file, line: line)
        button.tap()
    }

    func testWalkThroughEveryScreen() {
        XCTAssertTrue(app.buttons["Show month calendar"].waitForExistence(timeout: 10))
        shot("01-water")

        // Log water from the sheet, then undo it from the toast.
        tap("Add water")
        shot("02-water-add")
        tap("250 ml")
        tap("Undo")

        // Every routine page, by swiping like a person does.
        let pages = ["03-sleep", "04-walk", "05-run", "06-workout", "07-routine"]
        for name in pages {
            app.swipeLeft()
            shot(name)
        }

        // Insights for the current routine, from the wheel's action.
        let wheel = app.otherElements["Routines"].firstMatch
        if wheel.waitForExistence(timeout: 2) {
            wheel.tap()
            wheel.tap()
            shot("08-insights")
            let close = app.buttons["Close"].firstMatch
            if close.exists { close.tap() } else { app.swipeDown(velocity: .fast) }
        }

        // Month calendar and back.
        tap("Show month calendar")
        shot("09-calendar")
        tap("Back to today")

        // Settings: list, one routine's detail, back out.
        tap("Settings")
        shot("10-settings")
        tap("Water settings")
        shot("11-settings-water")
        tap("Back")
        tap("Back")
        XCTAssertTrue(app.buttons["Show month calendar"].waitForExistence(timeout: 5), "back on the pages")
    }

    func testWorkoutLogAndUndo() {
        XCTAssertTrue(app.buttons["Show month calendar"].waitForExistence(timeout: 10))
        for _ in 0..<4 { app.swipeLeft() }
        let log = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Log '")).firstMatch
        XCTAssertTrue(log.waitForExistence(timeout: 5))
        log.tap()
        tap("Undo")
        XCTAssertTrue(log.exists)
    }
}
