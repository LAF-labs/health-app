import XCTest
import HaruCore
@testable import Haru

/// A clock the test moves by hand.
final class TestTime: @unchecked Sendable {
    var now: Date
    init(_ now: Date) { self.now = now }
    var clock: AppClock { AppClock { [unowned self] in self.now } }
}

@MainActor
final class AppStoreTests: XCTestCase {
    private var store: AppStore!
    private var time: TestTime!
    private let cal = Calendar.current

    override func setUp() async throws {
        // 10:00 on a fixed day, so nothing depends on when the tests run.
        time = TestTime(cal.date(from: DateComponents(year: 2026, month: 3, day: 14, hour: 10))!)
        store = AppStore(inMemory: true, clock: time.clock)
    }

    private func day(_ offset: Int) -> Date { cal.date(byAdding: .day, value: offset, to: store.today)! }

    // MARK: Settings → data

    func testExportHasOneRowPerDayWithTheShownValues() {
        store.addWater(250)
        store.addWater(500)
        store.addRun(km: 5, seconds: 1500, at: day(-1))
        let lines = store.exportCSV().split(separator: "\n").map(String.init)
        XCTAssertEqual(lines.first, "date,water_ml,sleep_min,steps,run_km,run_min,workout_min,routines_done")
        XCTAssertEqual(lines.count, 3)
        XCTAssertEqual(lines[1], "\(Day(day(-1)).key),0,0,0,5.00,25,0,0")
        XCTAssertEqual(lines[2], "\(Day(store.today).key),750,0,0,0.00,0,0,0")
    }

    func testEraseHistoryKeepsSettings() {
        store.settings.goals.waterML = 3000
        store.addWater(250)
        store.eraseHistory()
        XCTAssertEqual(store.waterML(store.today), 0)
        XCTAssertTrue(store.logs.isEmpty)
        XCTAssertEqual(store.settings.goals.waterML, 3000)
    }

    /// Started before the first unlock: the saved file is there but cannot be read yet.
    func testUnlockShowsRecordsBeforeAnyoneCanLogOntoThem() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { XCTAssertNoThrow(try FileManager.default.removeItem(at: folder)) }
        let file = folder.appendingPathComponent("haru-state.json")
        let glass = WaterEntry(ml: 500, date: time.now)
        let saved = PersistedState(settings: AppSettings(), logs: [Day(time.now): DayLog(water: [glass])], health: [:])
        try JSONEncoder().encode(saved).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: file.path)

        let blocked = AppStore(clock: time.clock, folder: folder)
        XCTAssertTrue(blocked.storageBlocked)
        // A tap held for the unlock is logged at the first word that the records are there, as `WatchLink` does.
        var held: [WatchEvent] = [WatchEvent(date: time.now, kind: .water(ml: 250))]
        blocked.onSettingsChange = { [unowned blocked] in
            guard !blocked.storageBlocked, let tap = held.popLast() else { return }
            blocked.take(tap)
            blocked.flush()
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path)
        blocked.reloadIfBlocked()
        XCTAssertFalse(blocked.storageBlocked)
        XCTAssertEqual(blocked.waterML(blocked.today), 750)
        let kept = try JSONDecoder().decode(PersistedState.self, from: Data(contentsOf: file))
        XCTAssertEqual(kept.logs[Day(time.now)]?.water.count, 2)
    }

    // MARK: Water

    func testAddWaterSumsAndUndoRemovesThatEntry() {
        let a = store.addWater(250)
        let b = store.addWater(500)
        XCTAssertEqual(store.waterML(store.today), 750)
        store.removeWater(a)
        XCTAssertEqual(store.waterML(store.today), 500)
        XCTAssertEqual(store.log(store.today).water.map(\.id), [b.id])
    }

    func testRemovingUnknownWaterIsHarmless() {
        store.addWater(250)
        store.removeWater(WaterEntry(ml: 999, date: time.now))
        XCTAssertEqual(store.waterML(store.today), 250)
    }

    // MARK: Runs and workouts

    func testAddAndRemoveRun() {
        let run = store.addRun(km: 5, seconds: 1800, at: time.now)
        XCTAssertEqual(store.runKm(store.today), 5, accuracy: 0.0001)
        XCTAssertEqual(store.runSeconds(store.today), 1800, accuracy: 0.0001)
        store.removeRun(run)
        XCTAssertEqual(store.runKm(store.today), 0, accuracy: 0.0001)
    }

    func testRunLoggedOnEarlierDayIsRemovedFromThatDay() {
        let yesterday = cal.date(byAdding: .hour, value: -20, to: time.now)!
        let run = store.addRun(km: 3, seconds: 900, at: yesterday)
        XCTAssertEqual(store.runKm(yesterday), 3, accuracy: 0.0001)
        store.removeRun(run)
        XCTAssertEqual(store.runKm(yesterday), 0, accuracy: 0.0001)
    }

    func testWorkoutUndoRemovesThatLogOnly() {
        let a = store.addWorkout(minutes: 30)
        let b = store.addWorkout(minutes: 15)
        XCTAssertEqual(store.workoutMinutes(store.today), 45)
        store.removeWorkout(a)
        XCTAssertEqual(store.workoutMinutes(store.today), 15)
        XCTAssertEqual(store.log(store.today).workouts.map(\.id), [b.id])
        store.removeWorkout(a)
        XCTAssertEqual(store.workoutMinutes(store.today), 15, "a second undo of the same log does nothing")
    }

    func testUndoAfterMidnightRemovesFromTheDayItWasLogged() {
        time.now = cal.date(bySettingHour: 23, minute: 59, second: 0, of: time.now)!
        let w = store.addWater(250)
        let k = store.addWorkout(minutes: 30)
        let before = store.today
        time.now = time.now.addingTimeInterval(120)
        store.refreshToday()
        XCTAssertNotEqual(store.today, before, "the day rolled over")
        store.removeWater(w)
        store.removeWorkout(k)
        XCTAssertEqual(store.waterML(before), 0)
        XCTAssertEqual(store.workoutMinutes(before), 0)
    }

    func testLogsLandOnTheClocksDay() {
        let entry = store.addWater(250)
        XCTAssertEqual(entry.date, time.now)
        XCTAssertEqual(Day(store.today), Day(time.now))
    }

    // MARK: Progress and levels

    func testProgressIsCappedAtOne() {
        store.addWater(store.settings.goals.waterML * 2)
        XCTAssertEqual(store.progress(.water, store.today), 1)
    }

    func testLevels() {
        XCTAssertEqual(store.level(.water, store.today), .none)
        store.addWater(100)
        XCTAssertEqual(store.level(.water, store.today), .some)
        store.addWater(store.settings.goals.waterML)
        XCTAssertEqual(store.level(.water, store.today), .met)
        XCTAssertEqual(store.level(.water, day(1)), .future, "future days have no level")
    }

    func testRoutineGoalUsesHabitCount() {
        let habits = store.settings.habits
        XCTAssertEqual(store.goal(.routine), Double(habits.count))
        store.toggleHabit(habits[0], on: store.today)
        XCTAssertEqual(store.habitsDone(store.today), 1)
        store.toggleHabit(habits[0], on: store.today)
        XCTAssertEqual(store.habitsDone(store.today), 0)
    }

    func testRoutineGoalIsNeverZero() {
        store.settings.habits = []
        XCTAssertEqual(store.goal(.routine), 1)
    }

    func testEnabledIDsIsNeverEmpty() {
        for id in RoutineID.allCases { store.settings[id].isOn = false }
        XCTAssertEqual(store.enabledIDs, [.water])
    }

    // MARK: Sleep

    func testManualSleepOverridesHealth() {
        let end = cal.date(bySettingHour: 7, minute: 0, second: 0, of: store.today)!
        let start = cal.date(byAdding: .minute, value: -450, to: end)!
        var h = HealthDay(); h.sleepMinutes = 300
        store.setHealth([Day(store.today): h])
        XCTAssertEqual(store.sleepMinutes(store.today), 300)
        store.setSleep(SleepWindow(start: start, end: end), for: store.today)
        XCTAssertEqual(store.sleepMinutes(store.today), 450, accuracy: 0.001)
        XCTAssertEqual(store.sleep(store.today)?.start, start)
    }

    func testHealthSleepIgnoredWhenHealthOff() {
        var h = HealthDay(); h.sleepMinutes = 300
        store.setHealth([Day(store.today): h])
        store.settings[.sleep].useHealth = false
        XCTAssertEqual(store.sleepMinutes(store.today), 0)
    }

    func testSleepWindowMinutesNeverNegative() {
        let now = Date()
        XCTAssertEqual(SleepWindow(start: now, end: now.addingTimeInterval(-60)).minutes, 0)
    }

    // MARK: Night bounds

    func testNightBoundsRunFrom6PMTo6PM() {
        let morning = cal.date(from: DateComponents(year: 2026, month: 3, day: 7, hour: 7))!
        let lateNight = cal.date(from: DateComponents(year: 2026, month: 3, day: 6, hour: 23))!
        let expectStart = cal.date(from: DateComponents(year: 2026, month: 3, day: 6, hour: 18))!
        let expectEnd = cal.date(from: DateComponents(year: 2026, month: 3, day: 7, hour: 18))!
        for d in [morning, lateNight] {
            let b = HealthService.nightBounds(endingAround: d)
            XCTAssertEqual(b.start, expectStart)
            XCTAssertEqual(b.end, expectEnd)
        }
    }

    func testRemovedHabitNoLongerCountsAsDone() {
        let h = store.settings.habits[0]
        store.toggleHabit(h, on: store.today)
        XCTAssertEqual(store.habitsDone(store.today), 1)
        store.settings.habits.removeAll { $0.id == h.id }
        XCTAssertEqual(store.habitsDone(store.today), 0)
    }

    func testNoHabitsMeansNoProgressNotDivideByZero() {
        store.settings.habits = []
        XCTAssertEqual(store.progress(.routine, store.today), 0)
        XCTAssertEqual(store.level(.routine, store.today), .none)
    }
}
