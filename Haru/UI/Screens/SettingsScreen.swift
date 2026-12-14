import SwiftUI
import HaruCore
import UserNotifications

/// Full-screen settings: list of routines with on/off → per-routine detail.
struct SettingsScreen: View {
    @Environment(AppStore.self) private var store
    var close: () -> Void
    @State private var selected: RoutineID? = nil

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            RadialGradient(colors: [Theme.settingsBloom, .clear], center: UnitPoint(x: 0.5, y: 0.3), startRadius: 0, endRadius: 320)
                .scaleEffect(x: 1.6, y: 1).ignoresSafeArea().allowsHitTesting(false)

            list
                .offset(x: selected == nil ? 0 : -120)
                .opacity(selected == nil ? 1 : 0)
                .allowsHitTesting(selected == nil)

            if let id = selected {
                RoutineDetail(id: id, back: { withAnimation(Theme.ease) { selected = nil } })
                    .transition(.move(edge: .trailing))
            }
        }
        .animation(Theme.ease, value: selected)
        .gesture(DragGesture(minimumDistance: 20).onEnded { v in
            // Edge swipe back
            if v.startLocation.x < 40 && v.translation.width > 80 {
                Haptics.soft(0.5)
                if selected != nil { selected = nil } else { close() }
            }
        })
    }

    private var list: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    RoundButton(icon: Glyph.back, color: Theme.soft, label: L("Back"), action: close).padding(.leading, -4)
                    Text("Settings").titleStyle().accessibilityAddTraits(.isHeader)
                }
                .frame(height: 44)
                .padding(.top, 15)

                VStack(spacing: 0) {
                    ForEach(RoutineID.allCases) { id in
                        let on = store.settings.isOn(id)
                        HStack(spacing: 14) {
                            Button {
                                Haptics.tap()
                                selected = id
                            } label: {
                                HStack(spacing: 14) {
                                    Icon(d: id.icon, size: 24, color: on ? id.hue : Theme.muted, width: 1.7)
                                    Text(id.name).bodyStyle(on ? Theme.text : Theme.muted).frame(maxWidth: .infinity, alignment: .leading)
                                    Text(summary(id)).bodyStyle(Theme.muted).monospacedDigit().lineLimit(1).minimumScaleFactor(0.75)
                                }
                                .frame(minHeight: 64)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(L("\(id.name) settings"))
                            .accessibilityValue(summary(id))
                            GlassSwitch(isOn: Binding(
                                get: { on },
                                set: { v in
                                    var next = store.settings
                                    next[id].isOn = v
                                    if !next.enabledIDs.isEmpty { store.settings = next }
                                    else { UIAccessibility.post(notification: .announcement, argument: L("At least one routine stays on")) }
                                }), label: id.name)
                                // The last routine left on cannot be switched off.
                                .opacity(on && store.enabledIDs.count == 1 ? 0.35 : 1)
                                .allowsHitTesting(!(on && store.enabledIDs.count == 1))
                        }
                    }
                }
                .padding(.top, 22)
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 60)
        }
    }

    private func summary(_ id: RoutineID) -> String {
        let g = store.settings.goals
        switch id {
        case .water: return String(format: g.waterML % 500 == 0 ? "%.1f L" : "%.2f L", locale: Format.locale, Double(g.waterML) / 1000)
        case .sleep: return Format.hm(Double(g.sleepMinutes))
        case .walk: return Format.int(Double(g.steps))
        case .run: return "\(g.runKm.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(g.runKm)) : String(g.runKm)) km"
        case .workout: return L("\(g.workoutMinutes) min")
        case .routine: return "\(store.settings.habits.count)"
        }
    }
}

// MARK: Detail

private struct RoutineDetail: View {
    @Environment(AppStore.self) private var store
    let id: RoutineID
    var back: () -> Void

    @State private var picking: Int? = nil       // index into times
    @State private var original: Int? = nil      // nil = newly added
    @State private var pickValue = 540
    @State private var sheet = false
    @State private var newHabit = ""
    @FocusState private var habitFocus: Bool
    @State private var notificationsOff = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 12) {
                        RoundButton(icon: Glyph.back, color: Theme.soft, label: L("Back"), action: back).padding(.leading, -4)
                        Text(id.name).titleStyle().accessibilityAddTraits(.isHeader)
                    }
                    .frame(height: 44)
                    .padding(.top, 15)

                    if id != .routine { goal.padding(.top, 32).padding(.bottom, 26) } else { Color.clear.frame(height: 22) }

                    if id == .routine { habits }

                    if id.usesHealth && HealthService.isAvailable {
                        row(icon: Glyph.sync, iconColor: Theme.muted, label: L("Apple Health")) {
                            GlassSwitch(isOn: Binding(get: { store.settings.healthOn(id) }, set: { store.settings[id].useHealth = $0 }), label: L("Apple Health"))
                        }
                    }

                    row(icon: Glyph.bell, iconColor: Theme.muted, label: L("Reminders")) {
                        GlassSwitch(isOn: Binding(get: { store.settings[id].remind }, set: { on in
                            if on && store.settings[id].times.isEmpty { store.settings[id].times = [540] }
                            store.settings[id].remind = on
                            if on { Reminders.mayAsk = true }
                        }), label: L("Reminders"))
                    }
                    if store.settings[id].remind {
                        timeChips.padding(.top, 4)
                        if notificationsOff {
                            Button {
                                Haptics.tap()
                                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) }
                            } label: {
                                Text("Notifications are off. Turn them on in Settings.")
                                    .bodyStyle(Theme.muted).multilineTextAlignment(.leading)
                                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .padding(.top, 6)
                        }
                    }
                }
                .padding(.horizontal, Theme.margin)
                .padding(.bottom, 60)
            }

            FloatingSheet(isPresented: $sheet, onCancel: cancelPick) {
                VStack(spacing: 0) {
                    TimeWheel(minutes: $pickValue)
                    HStack(spacing: 12) {
                        if original != nil {
                            RoundButton(icon: Glyph.trash, size: 56, iconSize: 21, color: Theme.soft, solid: true, label: L("Delete this time")) { removePick() }
                        }
                        Button { Haptics.soft(0.5); cancelPick(); sheet = false } label: {
                            Text("Cancel").font(Fonts.body(16, .medium)).tracking(-0.35).foregroundStyle(Theme.text)
                                .frame(maxWidth: .infinity).frame(height: 56)
                                .background(Capsule().fill(Theme.control))
                                .overlay(TopHighlight(shape: Capsule(), opacity: 0.05))
                        }
                        .buttonStyle(PressStyle())
                        PrimaryButton(action: donePick) { Text("Done") }
                    }
                    .padding(.top, 28)
                }
            }
        }
        .task(id: scenePhase) { await checkNotifications() }
    }

    private func checkNotifications() async {
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        notificationsOff = status == .denied
    }

    // MARK: Goal

    private struct Spec { var step: Double; var min: Double; var max: Double; var caption: String }
    private var spec: Spec {
        switch id {
        case .water: Spec(step: 250, min: 500, max: 5000, caption: L("a day"))
        case .sleep: Spec(step: 15, min: 240, max: 720, caption: L("a night"))
        case .walk: Spec(step: 500, min: 2000, max: 30000, caption: L("steps a day"))
        case .run: Spec(step: 0.5, min: 1, max: 42, caption: L("a day"))
        case .workout, .routine: Spec(step: 5, min: 10, max: 240, caption: L("a day"))
        }
    }

    private var goalValue: Double {
        get { store.goal(id) }
    }

    private func setGoal(_ v: Double) {
        let s = spec, c = max(s.min, min(s.max, v))
        guard c != goalValue else { return }
        switch id {
        case .water: store.settings.goals.waterML = Int(c)
        case .sleep: store.settings.goals.sleepMinutes = Int(c)
        case .walk: store.settings.goals.steps = Int(c)
        case .run: store.settings.goals.runKm = c
        case .workout: store.settings.goals.workoutMinutes = Int(c)
        case .routine: break
        }
        Haptics.tick()
    }

    private var goalText: (String, String) {
        let v = goalValue
        switch id {
        case .water: return (String(format: Int(v) % 500 == 0 ? "%.1f" : "%.2f", locale: Format.locale, v / 1000), "L")
        case .sleep: return ("\(Int(v) / 60):\(String(format: "%02d", Int(v) % 60))", L("h"))
        case .walk: return (Format.int(v), "")
        case .run: return (v.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(v)) : String(format: "%.1f", locale: Format.locale, v), "km")
        default: return ("\(Int(v))", L("min"))
        }
    }

    private var spokenGoal: String {
        let v = goalValue
        switch id {
        case .sleep: return L("\(Int(v) / 60) hours \(Int(v) % 60) minutes \(spec.caption)")
        case .water: return L("\(goalText.0) liters \(spec.caption)")
        case .run: return L("\(goalText.0) kilometers \(spec.caption)")
        case .walk: return "\(goalText.0) \(spec.caption)"
        default: return L("\(goalText.0) minutes \(spec.caption)")
        }
    }

    private var goal: some View {
        HStack {
            RoundButton(icon: Glyph.minus, size: 44, iconSize: 20, color: Theme.text, label: L("Lower goal"), haptic: false) { setGoal(goalValue - spec.step) }
                .buttonRepeatBehavior(.enabled)
                .disabled(goalValue <= spec.min).opacity(goalValue <= spec.min ? 0.35 : 1)
            Spacer()
            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(goalText.0).font(Fonts.display(64)).tracking(-3).monospacedDigit().foregroundStyle(Theme.text)
                        .contentTransition(.numericText()).animation(.snappy, value: goalText.0)
                    if !goalText.1.isEmpty { Text(goalText.1).font(Fonts.display(26)).tracking(-0.8).foregroundStyle(Theme.muted) }
                }
                Text(spec.caption).bodyStyle(Theme.muted)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Goal")
            .accessibilityValue(spokenGoal)
            .accessibilityAdjustableAction { d in setGoal(goalValue + (d == .increment ? spec.step : -spec.step)) }
            Spacer()
            RoundButton(icon: Glyph.plusSmall, size: 44, iconSize: 20, color: Theme.text, label: L("Raise goal"), haptic: false) { setGoal(goalValue + spec.step) }
                .buttonRepeatBehavior(.enabled)
                .disabled(goalValue >= spec.max).opacity(goalValue >= spec.max ? 0.35 : 1)
        }
    }

    // MARK: Habits

    private var habits: some View {
        VStack(spacing: 0) {
            ForEach(store.settings.habits) { h in
                HStack(spacing: 14) {
                    Circle().strokeBorder(Theme.checkRing, lineWidth: 1.5).frame(width: 18, height: 18).frame(width: 24)
                    Text(h.displayName).bodyStyle().lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                    RoundButton(icon: Glyph.minus, color: Theme.soft, label: L("Remove \(h.displayName)")) {
                        withAnimation(Theme.ease) { store.settings.habits.removeAll { $0.id == h.id } }
                    }
                }
                .frame(minHeight: 64)
            }
            if store.settings.habits.count < AppSettings.maxHabits {
                HStack(spacing: 14) {
                    // A bare plus in the same 24pt column as the routine circles above, so
                    // "New routine" lines up with the names; the hit area stays 44pt.
                    Button {
                        Haptics.tap()
                        if newHabit.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { habitFocus = true } else { addHabit() }
                    } label: {
                        Icon(d: Glyph.plus, size: 20, color: Theme.soft, width: 1.7)
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle())
                    .padding(.horizontal, -10)
                    .accessibilityLabel("Add routine")
                    TextField("New routine", text: $newHabit, prompt: Text("New routine").foregroundColor(Theme.muted))
                        .font(Fonts.body(16)).foregroundStyle(Theme.text).tint(RoutineID.water.hue)
                        .focused($habitFocus)
                        .submitLabel(.done)
                        .onSubmit(addHabit)
                }
                .frame(minHeight: 64)
            }
        }
    }

    private func addHabit() {
        let n = newHabit.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty, store.settings.habits.count < AppSettings.maxHabits else { return }
        withAnimation(Theme.ease) { store.settings.habits.append(Habit(name: String(n.prefix(40)))) }
        newHabit = ""
        Haptics.success()
    }

    // MARK: Reminders

    private var timeChips: some View {
        let times = store.settings[id].times
        return FlowLayout(spacing: 8) {
            ForEach(times.indices, id: \.self) { i in
                let t = times[i], on = picking == i
                Button {
                    Haptics.tap()
                    picking = i; original = t; pickValue = t; sheet = true
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text("\(t / 60 % 12 == 0 ? 12 : t / 60 % 12):\(String(format: "%02d", t % 60))").font(Fonts.body(16))
                        Text(t < 720 ? L("AM") : L("PM")).font(Fonts.body(12)).opacity(0.65)
                    }
                    .monospacedDigit()
                    .foregroundStyle(on ? Theme.inkOnLight : Theme.text)
                    .padding(.horizontal, 16).frame(height: 44)
                    .background(Capsule().fill(on ? AnyShapeStyle(Theme.primary) : AnyShapeStyle(Theme.glass)))
                    .overlay(on ? nil : GlassRim(shape: Capsule()))
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel(L("Reminder at \(Format.ampm(t / 60, t % 60))"))
            }
            if times.count < 6 {
                RoundButton(icon: Glyph.plus, size: 44, iconSize: 20, color: Theme.soft, label: L("Add reminder time")) {
                    // Nothing is saved (or scheduled) until Done.
                    let t = times.last.map { min(1439, $0 + 120) } ?? 540
                    picking = times.count; original = nil; pickValue = t; sheet = true
                }
            }
        }
    }

    private func donePick() {
        guard let i = picking else { sheet = false; return }
        var times = store.settings[id].times
        if i < times.count { times[i] = pickValue } else { times.append(pickValue) }
        store.settings[id].times = Array(Set(times)).sorted()
        Haptics.success()
        picking = nil; sheet = false
    }

    private func cancelPick() {
        picking = nil
    }

    private func removePick() {
        guard let i = picking else { return }
        var times = store.settings[id].times
        if i < times.count { times.remove(at: i) }
        store.settings[id].times = times
        if times.isEmpty { store.settings[id].remind = false }
        picking = nil; sheet = false
    }

    private func row<Trailing: View>(icon: String, iconColor: Color, label: String, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: 14) {
            Icon(d: icon, size: 24, color: iconColor, width: 1.7)
            Text(label).bodyStyle().frame(maxWidth: .infinity, alignment: .leading)
            trailing()
        }
        .frame(minHeight: 64)
    }
}

/// Wraps chips onto new lines.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, widest: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x > 0 && x + sz.width > maxW { y += rowH + spacing; x = 0; rowH = 0 }
            x += sz.width + spacing; rowH = max(rowH, sz.height); widest = max(widest, x - spacing)
        }
        return CGSize(width: proposal.width ?? widest, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x > bounds.minX && x + sz.width > bounds.maxX { y += rowH + spacing; x = bounds.minX; rowH = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            x += sz.width + spacing; rowH = max(rowH, sz.height)
        }
    }
}
