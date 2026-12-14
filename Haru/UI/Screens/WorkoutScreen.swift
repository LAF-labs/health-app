import SwiftUI
import HaruCore

struct WorkoutScreen: View {
    @Environment(AppStore.self) private var store
    @State private var pulse = 0
    @State private var toast: ToastItem? = nil
    @State private var list = false

    var body: some View {
        let mins = store.workoutMinutes(store.today), goal = Double(store.settings.goals.workoutMinutes)
        let amt = store.settings.workoutAmount
        let entries = store.log(store.today).workouts
        let byHand = entries.reduce(0) { $0 + $1.minutes }
        ZStack {
        PageLayout(
            bloom: RoutineID.workout.bloom,
            statLeft: mins >= goal ? L("Goal reached") : L("\(Int(goal - mins)) min to go"),
            // Minutes logged by hand get a tappable line so a wrong log can be cleared later.
            statRight: byHand > 0
                ? StatTrailing(icon: Glyph.clock, text: L("\(byHand) min logged"), action: { list = true })
                : store.healthSilent(.workout) ? StatTrailing.healthLink
                : store.settings.healthOn(.workout) ? StatTrailing.health(L("Logged automatically")) : nil,
            hero: { HeartView(fill: mins / max(1, goal), pulse: pulse) },
            number: { HeroNumber(parts: [("\(Int(mins.rounded()))", false), (L("min"), true)]) },
            sub: { subLine(L("of "), L("\(Int(goal)) min"), L(" goal")) },
            action: {
                HStack(spacing: 10) {
                    RoundButton(icon: Glyph.minus, size: 56, iconSize: 21, color: Theme.text, label: L("15 minutes less"), haptic: false) {
                        Haptics.tick()
                        store.settings.workoutAmount = max(15, amt - 15)
                    }
                    .buttonRepeatBehavior(.enabled)
                    PrimaryButton(haptic: false, action: log) { Text("Log \(amt) min").monospacedDigit() }
                    RoundButton(icon: Glyph.plus, size: 56, iconSize: 21, color: Theme.text, label: L("15 minutes more"), haptic: false) {
                        Haptics.tick()
                        store.settings.workoutAmount = min(120, amt + 15)
                    }
                    .buttonRepeatBehavior(.enabled)
                }
            })

            FloatingSheet(isPresented: $list) {
                VStack(alignment: .leading, spacing: 0) {
                    SheetTitle(title: L("Today")) { list = false }
                    EntryList(rows: entries.reversed().map { .init(id: $0.id, title: L("\($0.minutes) min"), date: $0.date) }) { id in
                        if let e = entries.first(where: { $0.id == id }) { store.removeWorkout(e) }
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
        let amt = store.settings.workoutAmount
        let entry = store.addWorkout(minutes: amt)
        pulse += 1
        let reached = before < goal && before + Double(amt) >= goal
        toast = ToastItem(text: reached ? L("Daily goal reached") : L("\(amt) min logged")) { [store] in store.removeWorkout(entry) }
        // The heart's own lub-dub (from `pulse`) is the tap's feedback; the goal adds its chime after it.
        if reached { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { Haptics.goal() } }
    }
}
