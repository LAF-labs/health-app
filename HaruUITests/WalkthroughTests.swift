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
        app.launchArguments = ["-uiTesting", "-demoData", "-fixedDate", "2026-03-14T09:41:00", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
                              // Every test starts on the iPhone's language, whatever an earlier one picked.
                              "-appLanguage", "system"]
        app.launch()
    }

    /// The first-launch tour: every stop by its button, then the choice, then the app itself.
    func testFirstLaunchTour() {
        app.terminate()
        app.launchArguments += ["-onboarding", "YES"]
        app.launch()
        XCTAssertTrue(app.buttons["Look around"].waitForExistence(timeout: 10))
        shot("20-tour-hello")
        tap("Look around")
        // The tour glides on by itself until the first tap, so a slow machine may skip ahead a stop or two.
        for stop in 1...8 where app.buttons["Next"].waitForExistence(timeout: 3) {
            shot("21-tour-\(stop)")
            app.buttons["Next"].firstMatch.tap()
        }
        XCTAssertTrue(app.buttons["Connect Apple Health"].waitForExistence(timeout: 5))
        tap("Workout")
        shot("22-tour-choose")
        tap("Later")
        XCTAssertTrue(app.buttons["Add water"].waitForExistence(timeout: 5), "the app itself")
        XCTAssertFalse(app.buttons["Later"].exists, "the tour is gone")
    }

    /// Left alone, the tour glides to the month by itself; the title there goes back to the page it came from.
    func testTourGlidesToTheMonthAndBack() {
        app.terminate()
        app.launchArguments += ["-onboarding", "YES"]
        app.launch()
        tap("Look around")
        XCTAssertTrue(app.buttons["Back to today"].waitForExistence(timeout: 60), "the month comes by itself")
        shot("23-tour-glided-month")
        tap("Back to today")
        XCTAssertTrue(app.staticTexts["Small habits, one tap each"].waitForExistence(timeout: 5), "back on the last page")

        // Held still on the water page, so a slow machine does not glide past it before the tap.
        app.terminate()
        app.launchArguments += ["-tourStop", "water"]
        app.launch()
        tap("Show month calendar")
        tap("Back to today")
        XCTAssertTrue(app.staticTexts["One tap for every glass"].waitForExistence(timeout: 5), "back on the water page")
    }

    /// Settings → Look around plays the tour again and comes back to Settings.
    func testTourAgainFromSettings() {
        XCTAssertTrue(app.buttons["Show month calendar"].waitForExistence(timeout: 10))
        tap("Settings")
        Thread.sleep(forTimeInterval: 0.8)
        app.swipeUp()
        app.swipeUp()
        app.buttons["Look around"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 5))
        tap("Close")
        XCTAssertTrue(app.staticTexts["Settings"].waitForExistence(timeout: 5))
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
        tap("Apple Health")
        shot("12-settings-health")
        tap("Back")
        tap("Erase all records")
        shot("13-settings-erase")
        tap("Cancel")
        // Let the sheet finish closing, or the swipe lands on it and the list never moves.
        Thread.sleep(forTimeInterval: 1)
        app.swipeUp()
        app.swipeUp()
        shot("14-settings-bottom")
        app.swipeDown()
        tap("Back")
        XCTAssertTrue(app.buttons["Show month calendar"].waitForExistence(timeout: 5), "back on the pages")
    }

    /// Settings → Language switches the app's words at once, without a relaunch, and back.
    func testLanguageSwitchesInPlace() {
        XCTAssertTrue(app.buttons["Show month calendar"].waitForExistence(timeout: 10))
        tap("Settings")
        tap("Language")
        tap("한국어")
        // The page's own title (built in code) and the list behind it (SwiftUI text) both follow.
        XCTAssertTrue(app.staticTexts["언어"].waitForExistence(timeout: 3), "language page title in Korean")
        shot("15-language-korean")
        tap("뒤로")
        XCTAssertTrue(app.staticTexts["설정"].waitForExistence(timeout: 3), "settings title in Korean")
        XCTAssertTrue(app.staticTexts["물"].exists, "routine names in Korean")
        shot("16-settings-korean")
        tap("뒤로")
        XCTAssertTrue(app.buttons["월간 달력 보기"].waitForExistence(timeout: 3), "pages in Korean")
        shot("17-water-korean")

        tap("설정") // the settings button is read out in the app's language too
        tap("언어")
        tap("English")
        XCTAssertTrue(app.staticTexts["Language"].waitForExistence(timeout: 3), "back to English")
        tap("Back")
        XCTAssertTrue(app.staticTexts["Water"].exists)
    }

    /// An edge swipe that starts over a row goes back; it never opens that row.
    func testEdgeSwipeOverARowGoesBack() {
        XCTAssertTrue(app.buttons["Show month calendar"].waitForExistence(timeout: 10))
        tap("Settings")
        let walking = app.buttons["Walking settings"].firstMatch
        XCTAssertTrue(walking.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.8)
        let y = walking.frame.midY / app.frame.height
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.005, dy: y))
        start.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: y)))
        XCTAssertTrue(app.buttons["Show month calendar"].waitForExistence(timeout: 3), "back on the pages")
        XCTAssertFalse(app.staticTexts["Walking"].isHittable && app.buttons["Lower goal"].exists, "the Walking page did not open")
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
