import Foundation
import HaruCore

/// Sample history for the first-launch tour, App Store screenshots and UI tests (`-demoData`).
@MainActor
enum DemoData {
    /// The tour leaves today out and fills it in as it goes.
    static func fill(_ store: AppStore, includingToday: Bool = true) {
        let cal = Calendar.current
        let today = store.today
        let habits = store.settings.habits
        var health: [Day: HealthDay] = [:]
        for back in (includingToday ? 0 : 1)..<60 {
            let day = cal.adding(.day, -back, to: today)
            let seed = Double((back * 37 + 11) % 17) / 16
            // Water
            let glasses = back == 0 ? 5 : 4 + Int(seed * 5)
            for g in 0..<glasses {
                // Today's glasses fall between waking (7:21) and the 9:41 screenshot clock, so none lies ahead.
                let date = cal.adding(.minute, back == 0 ? 7 * 60 + 30 + g * 30 : 8 * 60 + g * 110, to: day)
                if back == 0 && g == glasses - 1 { store.addWater(200) } else { store.injectWater(WaterEntry(ml: g == 0 ? 500 : 250, date: date), on: day) }
            }
            // Routine
            for (k, h) in habits.enumerated() where (back + k) % 4 != 3 || back == 0 && k < 2 {
                if back == 0 && k == 2 { continue }
                store.toggleHabit(h, on: day)
            }
            health[Day(day)] = Self.health(back: back, today: today)
        }
        store.setHealth(health)
    }

    /// Apple Health stand-ins for the day `back` days before `today`.
    static func health(back: Int, today: Date) -> HealthDay {
        let cal = Calendar.current
        let day = cal.adding(.day, -back, to: today)
        let seed = Double((back * 37 + 11) % 17) / 16
        var hd = HealthDay()
        let bed = cal.adding(.minute, -50 + Int(seed * 70), to: day)
        // Today stays at 7h 05m; earlier nights range 6h 40m to 8h 30m so some meet the goal.
        let wake = back == 0
            ? cal.adding(.minute, 6 * 60 + 40 + Int(seed * 60), to: day)
            : bed.addingTimeInterval((418 + seed * 110) * 60)
        hd.sleep = SleepWindow(start: bed, end: wake)
        hd.sleepMinutes = wake.timeIntervalSince(bed) / 60 - 18
        hd.steps = back == 0 ? 6482 : 5200 + seed * 5200
        if back % 2 == 0 { hd.runKm = back == 0 ? 5.2 : 3 + seed * 5; hd.runSeconds = hd.runKm * 342 }
        hd.workoutMinutes = back == 0 ? 30 : (back % 3 == 1 ? 0 : 20 + seed * 40)
        return hd
    }
}
