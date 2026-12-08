import SwiftUI

struct WorkoutScreen: View {
    @Environment(AppStore.self) private var store
    @State private var pulse = 0
    @State private var toast: ToastItem? = nil
    @State private var list = false

    var body: some View {
        let mins = store.workoutMinutes(store.today), goal = Double(store.settings.goals.workoutMinutes)
        let amt = store.settings.workoutAmount
        let byHand = Int(store.log(store.today).workoutMinutes.rounded())
        ZStack {
        PageLayout(
            bloom: RoutineID.workout.bloom,
            statLeft: mins >= goal ? "Goal reached" : "\(Int(goal - mins)) min to go",
            // Minutes logged by hand get a tappable line so a wrong log can be cleared later.
            statRight: byHand > 0
                ? StatTrailing(icon: Glyph.clock, text: "\(byHand) min logged", action: { list = true })
                : store.settings.healthOn(.workout) ? .health("Logged automatically") : nil,
            hero: { HeartView(fill: mins / max(1, goal), pulse: pulse) },
            number: { HeroNumber(parts: [("\(Int(mins.rounded()))", false), ("min", true)]) },
            sub: { subLine("of ", "\(Int(goal)) min", " goal") },
            action: {
                HStack(spacing: 10) {
                    RoundButton(icon: Glyph.minus, size: 56, iconSize: 21, color: Theme.text, label: "15 minutes less", haptic: false) {
                        Haptics.tick()
                        store.settings.workoutAmount = max(15, amt - 15)
                    }
                    .buttonRepeatBehavior(.enabled)
                    PrimaryButton(action: log) { Text("Log \(amt) min").monospacedDigit() }
                    RoundButton(icon: Glyph.plus, size: 56, iconSize: 21, color: Theme.text, label: "15 minutes more", haptic: false) {
                        Haptics.tick()
                        store.settings.workoutAmount = min(120, amt + 15)
                    }
                    .buttonRepeatBehavior(.enabled)
                }
            })

            FloatingSheet(isPresented: $list) {
                VStack(alignment: .leading, spacing: 0) {
                    SheetTitle(title: "Today") { list = false }
                    EntryList(rows: [.init(id: 0, title: "\(byHand) min", date: nil)]) { _ in
                        store.addWorkout(minutes: -Double(byHand))
                    }
                    .padding(.top, 24)
                }
            }
        }
        .toast($toast)
        .onChange(of: byHand) { _, n in if n == 0 { list = false } }
    }

    private func log() {
        let before = store.workoutMinutes(store.today), goal = Double(store.settings.goals.workoutMinutes)
        let amt = Double(store.settings.workoutAmount)
        store.addWorkout(minutes: amt)
        pulse += 1
        let reached = before < goal && before + amt >= goal
        toast = ToastItem(text: reached ? "Daily goal reached" : "\(Int(amt)) min logged") { [store] in store.addWorkout(minutes: -amt) }
        if reached {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { Haptics.goal() }
        } else {
            Haptics.success()
        }
    }
}
