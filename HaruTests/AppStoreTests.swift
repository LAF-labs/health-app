import XCTest
@testable import Haru

@MainActor
final class AppStoreTests: XCTestCase {
    private var store: AppStore!
    private let cal = Calendar.current

    override func setUp() async throws {
        store = AppStore(inMemory: true)
    }

    private func day(_ offset: Int) -> Date { cal.date(byAdding: .day, value: offset, to: store.today)! }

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
        store.removeWater(WaterEntry(ml: 999, date: .now))
        XCTAssertEqual(store.waterML(store.today), 250)
    }

    // MARK: Runs and workouts

    func testAddAndRemoveRun() {
        let run = store.addRun(km: 5, seconds: 1800, at: .now)
        XCTAssertEqual(store.runKm(store.today), 5, accuracy: 0.0001)
        XCTAssertEqual(store.runSeconds(store.today), 1800, accuracy: 0.0001)
        store.removeRun(run)
        XCTAssertEqual(store.runKm(store.today), 0, accuracy: 0.0001)
    }

    func testRunLoggedOnEarlierDayIsRemovedFromThatDay() {
        let yesterday = cal.date(byAdding: .hour, value: -20, to: .now)!
        let run = store.addRun(km: 3, seconds: 900, at: yesterday)
        XCTAssertEqual(store.runKm(yesterday), 3, accuracy: 0.0001)
        store.removeRun(run)
        XCTAssertEqual(store.runKm(yesterday), 0, accuracy: 0.0001)
    }

    func testWorkoutUndoNeverGoesBelowZero() {
        store.addWorkout(minutes: 30)
        store.addWorkout(minutes: -30)
        XCTAssertEqual(store.workoutMinutes(store.today), 0)
        store.addWorkout(minutes: -45)
        XCTAssertEqual(store.workoutMinutes(store.today), 0)
    }

    // MARK: Progress and levels

    func testProgressIsCappedAtOne() {
        store.addWater(store.settings.goals.waterML * 2)
        XCTAssertEqual(store.progress(.water, store.today), 1)
    }

    func testLevels() {
        XCTAssertEqual(store.level(.water, store.today), 0)
        store.addWater(100)
        XCTAssertEqual(store.level(.water, store.today), 1)
        store.addWater(store.settings.goals.waterML)
        XCTAssertEqual(store.level(.water, store.today), 2)
        XCTAssertEqual(store.level(.water, day(1)), -1, "future days have no level")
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
        for id in RoutineID.allCases { store.settings.enabled[id] = false }
        XCTAssertEqual(store.enabledIDs, [.water])
    }

    // MARK: Sleep

    func testManualSleepOverridesHealth() {
        let end = cal.date(bySettingHour: 7, minute: 0, second: 0, of: store.today)!
        let start = cal.date(byAdding: .minute, value: -450, to: end)!
        var h = HealthDay(); h.sleepMinutes = 300
        store.setHealth([DayKey.of(store.today): h])
        XCTAssertEqual(store.sleepMinutes(store.today), 300)
        store.setSleep(SleepWindow(start: start, end: end), for: store.today)
        XCTAssertEqual(store.sleepMinutes(store.today), 450, accuracy: 0.001)
        XCTAssertEqual(store.sleep(store.today)?.start, start)
    }

    func testHealthSleepIgnoredWhenHealthOff() {
        var h = HealthDay(); h.sleepMinutes = 300
        store.setHealth([DayKey.of(store.today): h])
        store.settings.health[.sleep] = false
        XCTAssertEqual(store.sleepMinutes(store.today), 0)
    }

    func testSleepWindowMinutesNeverNegative() {
        let now = Date()
        XCTAssertEqual(SleepWindow(start: now, end: now.addingTimeInterval(-60)).minutes, 0)
    }

    // MARK: Day keys and night bounds

    func testDayKeyFormat() {
        let d = cal.date(from: DateComponents(year: 2026, month: 3, day: 7, hour: 23, minute: 59))!
        XCTAssertEqual(DayKey.of(d), "2026-03-07")
    }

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

    // MARK: Saved state

    func testStateRoundTrips() throws {
        var state = PersistedState()
        state.settings.goals.waterML = 2500
        state.settings.enabled[.run] = false
        var log = DayLog(); log.water = [WaterEntry(ml: 300, date: Date(timeIntervalSince1970: 1_000_000))]
        state.logs["2026-03-07"] = log
        let back = try JSONDecoder().decode(PersistedState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(back.settings, state.settings)
        XCTAssertEqual(back.logs, state.logs)
    }

    func testOldStateMissingFieldsKeepsDefaults() throws {
        let json = #"{"settings":{"goals":{"waterML":3000}},"logs":{"2026-03-07":{"workoutMinutes":20}}}"#
        let s = try JSONDecoder().decode(PersistedState.self, from: Data(json.utf8))
        XCTAssertEqual(s.settings.goals.waterML, 3000)
        XCTAssertEqual(s.settings.goals.steps, Goals().steps)
        XCTAssertEqual(s.settings.waterAmount, AppSettings().waterAmount)
        XCTAssertEqual(s.settings.habits.count, AppSettings().habits.count)
        XCTAssertEqual(s.logs["2026-03-07"]?.workoutMinutes, 20)
        XCTAssertEqual(s.logs["2026-03-07"]?.water, [])
        XCTAssertEqual(s.health, [:])
    }

    func testBadFieldFallsBackInsteadOfLosingEverything() throws {
        let json = #"{"settings":{"waterAmount":"lots","goals":{"steps":"many","waterML":1800}},"logs":{}}"#
        let s = try JSONDecoder().decode(PersistedState.self, from: Data(json.utf8))
        XCTAssertEqual(s.settings.waterAmount, AppSettings().waterAmount)
        XCTAssertEqual(s.settings.goals.steps, Goals().steps)
        XCTAssertEqual(s.settings.goals.waterML, 1800)
    }

    func testEmptyObjectDecodesToDefaults() throws {
        let s = try JSONDecoder().decode(PersistedState.self, from: Data("{}".utf8))
        XCTAssertEqual(s.settings, AppSettings(habits: s.settings.habits))
        XCTAssertTrue(s.logs.isEmpty)
    }

    func testHabitLimitIsShared() {
        XCTAssertEqual(AppSettings.maxHabits, 8)
    }

    func testRemovedHabitNoLongerCountsAsDone() {
        let store = AppStore(inMemory: true)
        let h = store.settings.habits[0]
        store.toggleHabit(h, on: store.today)
        XCTAssertEqual(store.habitsDone(store.today), 1)
        store.settings.habits.removeAll { $0.id == h.id }
        XCTAssertEqual(store.habitsDone(store.today), 0)
    }

    func testNoHabitsMeansNoProgressNotDivideByZero() {
        let store = AppStore(inMemory: true)
        store.settings.habits = []
        XCTAssertEqual(store.progress(.routine, store.today), 0)
        XCTAssertEqual(store.level(.routine, store.today), 0)
    }
}
