import SwiftUI

struct WorkoutScreen: View {
    @Environment(AppStore.self) private var store
    @State private var pulse = 0
    @State private var toast: ToastItem? = nil

    var body: some View {
        let mins = store.workoutMinutes(store.today), goal = Double(store.settings.goals.workoutMinutes)
        let amt = store.settings.workoutAmount
        PageLayout(
            bloom: RoutineID.workout.bloom,
            statLeft: mins >= goal ? "Goal reached" : "\(Int(goal - mins)) min to go",
            statRight: store.settings.healthOn(.workout) ? .health("Logged automatically") : nil,
            hero: { HeartView(fill: mins / max(1, goal), pulse: pulse) },
            number: { HeroNumber(parts: [("\(Int(mins.rounded()))", false), ("min", true)]) },
            sub: { subLine("of ", "\(Int(goal)) min", " goal") },
            action: {
                HStack(spacing: 10) {
                    RoundButton(icon: Glyph.minus, size: 56, iconSize: 21, color: Theme.text, label: "15 minutes less") {
                        store.settings.workoutAmount = max(15, amt - 15)
                    }
                    PrimaryButton(action: log) { Text("Log \(amt) min").monospacedDigit() }
                    RoundButton(icon: Glyph.plus, size: 56, iconSize: 21, color: Theme.text, label: "15 minutes more") {
                        store.settings.workoutAmount = min(120, amt + 15)
                    }
                }
            })
            .toast($toast)
    }

    private func log() {
        let before = store.workoutMinutes(store.today), goal = Double(store.settings.goals.workoutMinutes)
        let amt = Double(store.settings.workoutAmount)
        store.addWorkout(minutes: amt)
        pulse += 1
        toast = ToastItem(text: "\(Int(amt)) min logged") { [store] in store.addWorkout(minutes: -amt) }
        if before < goal && before + amt >= goal {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { Haptics.goal() }
        }
    }
}
