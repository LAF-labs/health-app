import SwiftUI
import HaruCore

struct RoutineScreen: View {
    @Environment(AppStore.self) private var store
    @State private var sheet = false
    @State private var newName = ""
    @FocusState private var focused: Bool
    @State private var toast: ToastItem? = nil

    var body: some View {
        let day = store.today
        let habits = store.settings.habits
        let done = store.habitsDone(day), n = habits.count
        ZStack {
            PageLayout(
                bloom: RoutineID.routine.bloom,
                statLeft: n == 0 ? "" : done == n ? L("All done") : L("\(n - done) to go"),
                statRight: { let b = bestStreak(); return b > 0 ? StatTrailing(icon: nil, text: L("Best streak \(Self.days(b))")) : nil }(),
                hero: { list(day: day) },
                // With no routines yet the page stays bare: only the New routine button speaks.
                number: { HeroNumber(parts: n == 0 ? [] : [("\(done)", false), (L("of \(n)"), true)]) },
                sub: { Text(n == 0 ? "" : "done today") },
                action: {
                    GlassButton(action: { newName = ""; sheet = true }) {
                        Icon(d: Glyph.plus, size: 21, color: Theme.text)
                        Text("New routine")
                    }
                    .disabled(n >= AppSettings.maxHabits)
                    .opacity(n >= AppSettings.maxHabits ? 0.4 : 1)
                })

            FloatingSheet(isPresented: $sheet) {
                VStack(alignment: .leading, spacing: 0) {
                    SheetTitle(title: L("New routine")) { sheet = false }
                    TextField("", text: $newName, prompt: Text("Name").foregroundColor(Theme.muted))
                        .font(Fonts.display(28)).tracking(-0.8)
                        .foregroundStyle(Theme.text)
                        .tint(RoutineID.water.hue)
                        .submitLabel(.done)
                        .focused($focused)
                        .onSubmit(add)
                        // Names stop at 40 characters while typing, not silently on save.
                        .onChange(of: newName) { _, v in if v.count > 40 { newName = String(v.prefix(40)) } }
                        .frame(height: 64)
                        .padding(.top, 20)
                    PrimaryButton(haptic: false, action: add) { Text("Add") }
                        .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                        .opacity(newName.trimmingCharacters(in: .whitespaces).isEmpty ? 0.5 : 1)
                        .padding(.top, 20)
                }
                .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { focused = true } }
            }
        }
        .toast($toast)
    }

    private func list(day: Date) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                ForEach(store.settings.habits) { h in
                    let on = store.log(day).habitsDone.contains(h.id)
                    Button {
                        withAnimation(.timingCurve(0.3, 1.6, 0.4, 1, duration: 0.35)) { store.toggleHabit(h, on: day) }
                        // The last one of the day lands like any other goal.
                        if on { Haptics.tap() } else if store.habitsDone(day) == store.settings.habits.count { Haptics.goal() } else { Haptics.success() }
                    } label: {
                        HStack(spacing: 14) {
                            ZStack {
                                Circle().fill(on ? Theme.checkFill : .clear)
                                    .shadow(color: on ? Theme.checkGlow : .clear, radius: 4)
                                if !on { Circle().strokeBorder(Theme.checkRing, lineWidth: 1.5) }
                                Icon(d: Glyph.checkBold, size: 17, color: Theme.inkOnLight, width: 2.2).opacity(on ? 1 : 0)
                            }
                            .frame(width: 28, height: 28)
                            .scaleEffect(on ? 1 : 0.86)
                            Text(h.displayName).bodyStyle(on ? Theme.text : Theme.soft).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                            let n = streak(h)
                            if n > 0 {
                                Text(Self.days(n)).font(Fonts.body(14)).monospacedDigit().foregroundStyle(Theme.muted)
                            }
                        }
                        .frame(minHeight: 64)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(h.displayName)
                    .accessibilityValue((on ? L("Done") : L("Not done")) + (streak(h) > 0 ? L(", \(streak(h))-day streak") : ""))
                    .accessibilityAddTraits(.isToggle)
                    .accessibilityAction(named: "Delete") { remove(h) }
                    .contextMenu {
                        Button(role: .destructive) { remove(h) } label: { Label("Delete", systemImage: "trash") }
                    }
                }
            }
            .padding(.top, 28)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    /// Deleting is one long-press away, so it can be taken back: the routine returns to its
    /// place with its history, which stays in the day logs under the same id.
    private func remove(_ h: Habit) {
        guard let i = store.settings.habits.firstIndex(where: { $0.id == h.id }) else { return }
        Haptics.tap()
        withAnimation(Theme.ease) { _ = store.settings.habits.remove(at: i) }
        toast = ToastItem(text: L("Routine deleted")) { [store] in
            guard !store.settings.habits.contains(where: { $0.id == h.id }),
                  store.settings.habits.count < AppSettings.maxHabits else { return }
            withAnimation(Theme.ease) { store.settings.habits.insert(h, at: min(i, store.settings.habits.count)) }
        }
    }

    private func add() {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, store.settings.habits.count < AppSettings.maxHabits else { return }
        store.settings.habits.append(Habit(name: String(name.prefix(40))))
        Haptics.success()
        sheet = false
    }

    private static func days(_ n: Int) -> String { n == 1 ? L("1 day") : L("\(n) days") }

    /// Consecutive days up to today (today counts once it is done).
    private func streak(_ h: Habit) -> Int {
        let cal = Calendar.current
        var d = store.today
        if !store.log(d).habitsDone.contains(h.id) { d = cal.adding(.day, -1, to: d) }
        var n = 0
        while store.log(d).habitsDone.contains(h.id) && n < 3650 {
            n += 1; d = cal.adding(.day, -1, to: d)
        }
        return n
    }

    /// The longest run of consecutive days any one routine has been kept.
    private func bestStreak() -> Int {
        let cal = Calendar.current
        var best = 0
        for h in store.settings.habits {
            let days = store.logs.filter { $0.value.habitsDone.contains(h.id) }.keys.map { $0.start() }.sorted()
            var run = 0
            var prev: Date? = nil
            for d in days {
                if let p = prev, cal.dateComponents([.day], from: p, to: d).day == 1 { run += 1 } else { run = 1 }
                best = max(best, run); prev = d
            }
        }
        return best
    }

}
