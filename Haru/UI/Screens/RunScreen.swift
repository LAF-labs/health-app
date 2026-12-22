import SwiftUI
import HaruCore

struct RunScreen: View {
    @Environment(AppStore.self) private var store
    @State private var sheet = false
    @State private var addKm = 5.0
    @State private var addMin = 30
    /// How long ago the run ended, in minutes: 0 is now; back as far as two days, in 15-minute steps.
    @State private var endedAgo = 0
    @State private var toast: ToastItem? = nil
    @State private var list = false

    var body: some View {
        let day = store.today
        let km = store.runKm(day), secs = store.runSeconds(day), goal = store.settings.goals.runKm
        let runs = store.log(day).runs
        ZStack {
            PageLayout(
                bloom: RoutineID.run.bloom,
                statLeft: km > 0 ? "\(Format.duration(secs)) · \(Format.pace(secs, km)) /km" : L("No run yet"),
                // Runs logged by hand get a tappable count, so they can be removed later;
                // otherwise the source line says the distance comes from Apple Health.
                statRight: !runs.isEmpty
                    ? StatTrailing(icon: Glyph.clock, text: runs.count == 1 ? L("1 run") : L("\(runs.count) runs"), action: { list = true })
                    : store.healthSilent(.run) ? StatTrailing.healthLink
                    : store.settings.healthOn(.run) ? StatTrailing.health() : nil,
                hero: { RouteView(progress: km / max(0.1, goal)) },
                number: { HeroNumber(parts: [(Format.km(km), false), ("km", true)]) },
                sub: { subLine(L("of "), "\(Format.decimal(goal)) km", L(" goal")) },
                action: {
                    GlassButton(action: { sheet = true }) {
                        Icon(d: Glyph.plus, size: 21, color: Theme.text)
                        Text("Add run")
                    }
                })

            FloatingSheet(isPresented: $sheet) {
                VStack(alignment: .leading, spacing: 0) {
                    SheetTitle(title: L("Add run")) { sheet = false }
                        .onAppear { endedAgo = 0 }
                    // 0.1 km and 1 minute, so the run on the watch can be copied exactly; hold to run faster.
                    stepper(String(format: "%.1f km", locale: Format.locale, addKm), less: { addKm = max(0.1, ((addKm - 0.1) * 10).rounded() / 10) }, more: { addKm = min(60, ((addKm + 0.1) * 10).rounded() / 10) }, what: L("distance"))
                        .padding(.top, 10)
                    stepper(L("\(addMin) min"), less: { addMin = max(1, addMin - 1) }, more: { addMin = min(600, addMin + 1) }, what: L("time"))
                    stepper(endedText, size: 22, less: { endedAgo = min(2880, endedAgo + 15) }, more: { endedAgo = max(0, endedAgo - 15) }, what: L("Ended"))
                    Text("\(Format.pace(Double(addMin * 60), addKm)) /km")
                        .bodyStyle(Theme.muted).monospacedDigit()
                        .frame(maxWidth: .infinity)
                        .padding(.top, 14)
                    PrimaryButton(haptic: false, action: save) { Text("Add run") }
                        .padding(.top, 18)
                }
            }

            FloatingSheet(isPresented: $list) {
                VStack(alignment: .leading, spacing: 0) {
                    SheetTitle(title: L("Today")) { list = false }
                    EntryList(rows: runs.reversed().map { .init(id: $0.id, title: "\(Format.km($0.km)) km · \(Format.duration($0.seconds))", date: $0.date) }) { id in
                        if let r = runs.first(where: { $0.id == id }) { store.removeRun(r) }
                    }
                    .padding(.top, 24)
                }
            }
        }
        .toast($toast)
        .onChange(of: runs.count) { _, n in if n == 0 { list = false } }
    }

    /// When the run ended: "Today 7:30 AM", "Yesterday 11:45 PM".
    private var endedText: String {
        let end = store.clock.now.addingTimeInterval(-Double(endedAgo) * 60)
        let cal = store.calendar
        let h = cal.component(.hour, from: end), m = cal.component(.minute, from: end)
        let day = cal.isDate(end, inSameDayAs: store.clock.now) ? L("Today")
            : cal.isDate(end, inSameDayAs: cal.adding(.day, -1, to: store.clock.now)) ? L("Yesterday")
            : end.formatted(.dateTime.weekday(.abbreviated).locale(Format.locale))
        return "\(day) \(Format.ampm(h, m))"
    }

    private func stepper(_ value: String, size: CGFloat = 36, less: @escaping () -> Void, more: @escaping () -> Void, what: String) -> some View {
        HStack {
            RoundButton(icon: Glyph.minus, size: 44, iconSize: 20, color: Theme.text, solid: true, label: L("Less \(what)"), haptic: false) { Haptics.tick(); less() }
                .buttonRepeatBehavior(.enabled)
            Spacer()
            Text(value).font(Fonts.display(size)).tracking(size > 30 ? -1.2 : -0.5).monospacedDigit().foregroundStyle(Theme.text)
                .lineLimit(1).minimumScaleFactor(0.7)
                .contentTransition(.numericText())
                .animation(.snappy, value: value)
                .accessibilityLabel(what.prefix(1).uppercased() + what.dropFirst())
                .accessibilityValue(Format.spoken(value))
                .accessibilityAdjustableAction { d in Haptics.tick(); if d == .increment { more() } else { less() } }
            Spacer()
            RoundButton(icon: Glyph.plusSmall, size: 44, iconSize: 20, color: Theme.text, solid: true, label: L("More \(what)"), haptic: false) { Haptics.tick(); more() }
                .buttonRepeatBehavior(.enabled)
        }
        .frame(height: 76)
    }

    private func save() {
        let before = store.runKm(store.today), goal = store.settings.goals.runKm
        let run = store.addRun(km: addKm, seconds: Double(addMin * 60), at: store.clock.now.addingTimeInterval(-Double(endedAgo) * 60))
        sheet = false
        // Only a run that ended today can reach today's goal.
        let today = store.calendar.isDate(run.date, inSameDayAs: store.today)
        let reached = today && before < goal && before + addKm >= goal
        toast = ToastItem(text: reached ? L("Daily goal reached") : L("\(Format.km(addKm)) km added")) { [store] in store.removeRun(run) }
        if reached { Haptics.goal() } else { Haptics.success() }
    }
}
