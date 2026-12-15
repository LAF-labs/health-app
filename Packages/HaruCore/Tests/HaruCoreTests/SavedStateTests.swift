import XCTest
@testable import HaruCore

/// Saved state survives app updates: old shapes decode, bad fields fall back, nothing is lost.
final class SavedStateTests: XCTestCase {
    private func decode(_ json: String) throws -> PersistedState {
        try JSONDecoder().decode(PersistedState.self, from: Data(json.utf8))
    }
    private func day(_ key: String) -> Day { Day(key: key)! }

    func testStateRoundTrips() throws {
        var state = PersistedState()
        state.settings.goals.waterML = 2500
        state.settings[.run].isOn = false
        var log = DayLog()
        log.water = [WaterEntry(ml: 300, date: Date(timeIntervalSince1970: 1_000_000))]
        log.workouts = [WorkoutEntry(minutes: 30, date: Date(timeIntervalSince1970: 1_000_100))]
        state.logs[day("2026-03-07")] = log
        let back = try JSONDecoder().decode(PersistedState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(back.settings, state.settings)
        XCTAssertEqual(back.logs, state.logs)
    }

    func testDaysAreSavedAsPlainKeys() throws {
        var state = PersistedState()
        state.logs[day("2026-03-07")] = DayLog()
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(state)) as? [String: Any]
        XCTAssertNotNil((json?["logs"] as? [String: Any])?["2026-03-07"])
    }

    func testOldStateMissingFieldsKeepsDefaults() throws {
        let s = try decode(#"{"settings":{"goals":{"waterML":3000}},"logs":{"2026-03-07":{"workoutMinutes":20}}}"#)
        XCTAssertEqual(s.settings.goals.waterML, 3000)
        XCTAssertEqual(s.settings.goals.steps, Goals().steps)
        XCTAssertEqual(s.settings.waterAmount, AppSettings().waterAmount)
        XCTAssertEqual(s.settings.habits.count, AppSettings().habits.count)
        XCTAssertEqual(s.logs[day("2026-03-07")]?.workoutMinutes, 20)
        XCTAssertEqual(s.logs[day("2026-03-07")]?.water, [])
        XCTAssertEqual(s.health, [:])
    }

    func testOldWorkoutTotalBecomesOneEntryOnItsDay() throws {
        let s = try decode(#"{"logs":{"2026-03-07":{"workoutMinutes":44.6}}}"#)
        let w = try XCTUnwrap(s.logs[day("2026-03-07")]?.workouts.first)
        XCTAssertEqual(w.minutes, 45)
        XCTAssertEqual(Day(w.date), day("2026-03-07"), "an undo of it must find its day")
    }

    func testOldRoutineDictionariesAreMigrated() throws {
        // Before 1.1: four dictionaries keyed by routine, saved as [key, value, key, value] arrays.
        let json = #"""
        {"settings":{"enabled":["run",false,"water",true],"remind":["walk",true],
         "times":["walk",[600,1200]],"health":["sleep",false]}}
        """#
        let s = try decode(json).settings
        XCTAssertFalse(s.isOn(.run))
        XCTAssertTrue(s.isOn(.water))
        XCTAssertTrue(s.isOn(.sleep), "missing keys keep the default")
        XCTAssertTrue(s[.walk].remind)
        XCTAssertEqual(s[.walk].times, [600, 1200])
        XCTAssertEqual(s[.water].times, RoutineSettings.defaults(.water).times)
        XCTAssertFalse(s.healthOn(.sleep))
        XCTAssertTrue(s.healthOn(.walk))
    }

    func testHealthIsNeverOnForRoutinesWithoutIt() {
        let s = AppSettings()
        XCTAssertFalse(s.healthOn(.water))
        XCTAssertFalse(s.healthOn(.routine))
        XCTAssertTrue(s.healthOn(.sleep))
    }

    func testMalformedDayKeyDropsOnlyThatDay() throws {
        let s = try decode(#"{"logs":{"garbage":{},"2026-02-30":{},"2026-03-07":{"habitsDone":[]}}}"#)
        XCTAssertEqual(Array(s.logs.keys), [day("2026-03-07")])
    }

    func testBadFieldFallsBackInsteadOfLosingEverything() throws {
        let s = try decode(#"{"settings":{"waterAmount":"lots","goals":{"steps":"many","waterML":1800}},"logs":{}}"#)
        XCTAssertEqual(s.settings.waterAmount, AppSettings().waterAmount)
        XCTAssertEqual(s.settings.goals.steps, Goals().steps)
        XCTAssertEqual(s.settings.goals.waterML, 1800)
    }

    func testEmptyObjectDecodesToDefaults() throws {
        let s = try decode("{}")
        XCTAssertEqual(s.settings, AppSettings(habits: s.settings.habits))
        XCTAssertTrue(s.logs.isEmpty)
    }

    func testEveryRoutineHasSettings() {
        let s = AppSettings()
        for id in RoutineID.allCases { XCTAssertNotNil(s.routines[id], id.rawValue) }
        XCTAssertEqual(s.enabledIDs, RoutineID.allCases)
    }

    func testHabitLimitIsShared() {
        XCTAssertEqual(AppSettings.maxHabits, 8)
    }

    /// Saved before exercise minutes existed: the field is absent and falls back to zero.
    func testHealthDayWithoutExerciseMinutesDecodes() throws {
        let s = try decode(#"{"health":{"2026-03-07":{"steps":5000,"workoutMinutes":20}}}"#)
        let h = try XCTUnwrap(s.health[day("2026-03-07")])
        XCTAssertEqual(h.exerciseMinutes, 0)
        XCTAssertEqual(h.activeMinutes, 20)
    }
}
