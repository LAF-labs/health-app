import SwiftUI
import HaruCore
import UserNotifications
import UniformTypeIdentifiers

/// Where a row in Settings leads.
private enum SettingsPage: Hashable {
    case routine(RoutineID), language, health
}

/// Full-screen settings, everything on the background itself, groups parted by space alone:
/// routines (on/off → detail), then language, Apple Health and haptics, then the person's data,
/// then rating, contact and privacy, with the version at the foot.
struct SettingsScreen: View {
    @Environment(AppStore.self) private var store
    /// Read so the list redraws in a newly picked language.
    @Environment(\.locale) private var locale
    /// The tour plays over Settings: the list stays out of VoiceOver.
    var covered = false
    /// Plays the first-launch tour again.
    var tour: () -> Void
    var close: () -> Void
    @State private var page: SettingsPage? = nil
    @State private var confirmErase = false
    @State private var healthAsked = false
    @State private var toast: ToastItem? = nil

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea().bleedSideways()
            RadialGradient(colors: [Theme.settingsBloom, .clear], center: UnitPoint(x: 0.5, y: 0.3), startRadius: 0, endRadius: 320)
                .scaleEffect(x: 1.6, y: 1).ignoresSafeArea().bleedSideways().allowsHitTesting(false)

            list
                .offset(x: page == nil ? 0 : -120)
                .opacity(page == nil ? 1 : 0)
                .allowsHitTesting(page == nil)
                .accessibilityHidden(page != nil || confirmErase || covered)

            if let page {
                Group {
                    switch page {
                    case .routine(let id): RoutineDetail(id: id, back: back)
                    case .language: LanguageDetail(back: back)
                    case .health: HealthDetail(back: back, asked: $healthAsked)
                    }
                }
                .transition(.move(edge: .trailing))
            }

            FloatingSheet(isPresented: $confirmErase) { eraseSheet }
        }
        .toast($toast, bottom: 40)
        .animation(Theme.ease, value: page)
        // Edge swipe back. An invisible strip along the left edge owns the drag, so a swipe that
        // starts over a row never lifts as a tap on that row. The strip ends before the row icons.
        .overlay(alignment: .leading) {
            if !confirmErase {
                Color.clear
                    .frame(width: 16)
                    .contentShape(Rectangle())
                    .ignoresSafeArea()
                    .gesture(DragGesture(minimumDistance: 10, coordinateSpace: .global).onEnded { v in
                        guard v.translation.width > 60 || v.predictedEndTranslation.width > 160 else { return }
                        Haptics.soft(0.5)
                        if page != nil { back() } else { close() }
                    })
                    .accessibilityHidden(true)
            }
        }
        .task { healthAsked = await store.healthService?.hasAsked() ?? false }
    }

    private func back() { withAnimation(Theme.ease) { page = nil } }

    private func open(_ p: SettingsPage) {
        Haptics.tap()
        page = p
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

                routines.padding(.top, 22)

                VStack(spacing: 0) {
                    SettingsRow(icon: Glyph.globe, label: L("Language"), value: store.language.displayName) { open(.language) }
                    if HealthService.isAvailable {
                        SettingsRow(icon: Glyph.heart, label: L("Apple Health"), value: healthSummary) { open(.health) }
                    }
                    SettingsSwitchRow(icon: Glyph.haptics, label: L("Haptics"),
                                      isOn: Binding(get: { store.haptics }, set: { store.haptics = $0 }))
                }
                .padding(.top, Self.groupGap)

                VStack(spacing: 0) {
                    ShareLink(item: CSVExport(store: store),
                              preview: SharePreview(CSVExport.fileName)) {
                        SettingsRowLabel(icon: Glyph.export, label: L("Export data"))
                    }
                    .buttonStyle(.plain)
                    .simultaneousGesture(TapGesture().onEnded { Haptics.tap() })
                    SettingsRow(icon: Glyph.trash, label: L("Erase all records")) { Haptics.soft(0.6); confirmErase = true }
                }
                .padding(.top, Self.groupGap)

                VStack(spacing: 0) {
                    SettingsRow(icon: Glyph.compass, label: L("Look around")) { Haptics.tap(); tour() }
                    SettingsRow(icon: Glyph.star, label: L("Rate Haru")) { openURL(Links.review) }
                    SettingsRow(icon: Glyph.mail, label: L("Contact")) { openURL(Links.support) }
                    SettingsRow(icon: Glyph.lock, label: L("Privacy policy")) { openURL(Links.privacy) }
                }
                .padding(.top, Self.groupGap)

                Text(Links.version)
                    .font(Fonts.body(13)).tracking(-0.1).foregroundStyle(Theme.muted.opacity(0.7))
                    .monospacedDigit()
                    .frame(maxWidth: .infinity)
                    .padding(.top, 40)
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 60)
        }
        .topFade()
    }

    /// Space between groups: the only thing that parts them (no dividers, no headings).
    private static let groupGap: CGFloat = 30

    private var routines: some View {
        VStack(spacing: 0) {
            ForEach(RoutineID.allCases) { id in
                let on = store.settings.isOn(id)
                HStack(spacing: 14) {
                    Button {
                        open(.routine(id))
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
                        // The last routine left on cannot be switched off: it stays dim, and a tap shakes it.
                        .opacity(on && store.enabledIDs.count == 1 ? 0.35 : 1)
                }
            }
        }
    }

    private var healthSummary: String {
        let any = RoutineID.allCases.contains { store.settings.healthOn($0) }
        if !any { return L("Off") }
        if store.healthService == nil { return L("On") }
        // Asked, but nothing has ever arrived for steps (an iPhone always counts them): access is off.
        if !healthAsked || store.healthSilent(.walk) { return L("Not connected") }
        return L("On")
    }

    private func openURL(_ url: URL?) {
        Haptics.tap()
        if let url { UIApplication.shared.open(url) }
    }

    private var eraseSheet: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Erase all records?").titleStyle().accessibilityAddTraits(.isHeader)
            Text("Apple Health keeps its own data.")
                .bodyStyle(Theme.muted)
                .padding(.top, 10)
            HStack(spacing: 12) {
                Button { Haptics.soft(0.5); confirmErase = false } label: {
                    Text("Cancel").font(Fonts.body(16, .medium)).tracking(-0.35).foregroundStyle(Theme.text)
                        .frame(maxWidth: .infinity).frame(height: 56)
                        .background(Capsule().fill(Theme.control))
                        .overlay(TopHighlight(shape: Capsule(), opacity: 0.05))
                }
                .buttonStyle(PressStyle())
                Button {
                    Haptics.goal()
                    store.eraseHistory()
                    confirmErase = false
                    toast = ToastItem(text: L("Records erased"))
                } label: {
                    Text("Erase").font(Fonts.body(16, .medium)).tracking(-0.35).foregroundStyle(Theme.destructive)
                        .frame(maxWidth: .infinity).frame(height: 56)
                        .background(Capsule().fill(Theme.control))
                        .overlay(TopHighlight(shape: Capsule(), opacity: 0.05))
                }
                .buttonStyle(PressStyle())
            }
            .padding(.top, 28)
        }
    }

    private func summary(_ id: RoutineID) -> String {
        let g = store.settings.goals
        switch id {
        case .water: return Format.liters(g.waterML)
        case .sleep: return Format.hm(Double(g.sleepMinutes))
        case .walk: return Format.int(Double(g.steps))
        case .run: return "\(Format.decimal(g.runKm)) km"
        case .workout: return L("\(g.workoutMinutes) min")
        case .routine: return "\(store.settings.habits.count)"
        }
    }
}

// MARK: Rows

/// Icon, label and an optional muted value: the same 64pt line as the routine rows, nothing around it.
private struct SettingsRowLabel: View {
    var icon: String
    var label: String
    var value: String? = nil

    var body: some View {
        HStack(spacing: 14) {
            Icon(d: icon, size: 24, color: Theme.muted, width: 1.7)
            Text(label).bodyStyle().frame(maxWidth: .infinity, alignment: .leading)
            if let value { Text(value).bodyStyle(Theme.muted).lineLimit(1) }
        }
        .frame(minHeight: 64)
        .contentShape(Rectangle())
    }
}

private struct SettingsRow: View {
    var icon: String
    var label: String
    var value: String? = nil
    var action: () -> Void

    var body: some View {
        Button(action: action) { SettingsRowLabel(icon: icon, label: label, value: value) }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
            .accessibilityValue(value ?? "")
    }
}

private struct SettingsSwitchRow: View {
    var icon: String
    var label: String
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 14) {
            Icon(d: icon, size: 24, color: Theme.muted, width: 1.7)
            Text(label).bodyStyle().frame(maxWidth: .infinity, alignment: .leading)
            GlassSwitch(isOn: $isOn, label: label)
        }
        .frame(minHeight: 64)
    }
}

/// Back button and title, as on every settings page.
private struct DetailHeader: View {
    var title: String
    var back: () -> Void
    var body: some View {
        HStack(spacing: 12) {
            RoundButton(icon: Glyph.back, color: Theme.soft, label: L("Back"), action: back).padding(.leading, -4)
            Text(title).titleStyle().accessibilityAddTraits(.isHeader)
        }
        .frame(height: 44)
        .padding(.top, 15)
    }
}

// MARK: Language

extension AppLanguage {
    /// Every language is named in itself, so each reader finds theirs.
    var displayName: String {
        switch self {
        case .system: L("System")
        case .english: "English"
        case .korean: "한국어"
        case .japanese: "日本語"
        case .chineseTraditional: "繁體中文"
        case .german: "Deutsch"
        case .french: "Français"
        case .spanish: "Español"
        case .italian: "Italiano"
        case .portuguese: "Português"
        }
    }
}

private struct LanguageDetail: View {
    @Environment(AppStore.self) private var store
    var back: () -> Void

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                DetailHeader(title: L("Language"), back: back)
                VStack(spacing: 0) {
                    ForEach(AppLanguage.allCases) { lang in
                        let on = store.language == lang
                        Button {
                            Haptics.tap()
                            store.language = lang
                        } label: {
                            HStack(spacing: 14) {
                                Text(lang.displayName).bodyStyle(on ? Theme.text : Theme.soft)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Icon(d: Glyph.check, size: 22, color: Theme.text, width: 1.8)
                                    .opacity(on ? 1 : 0)
                            }
                            .frame(minHeight: 64)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(lang.displayName)
                        .accessibilityAddTraits(on ? [.isSelected] : [])
                    }
                }
                .padding(.top, 22)
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 60)
        }
        .topFade()
        .animation(.easeOut(duration: 0.2), value: store.language)
    }
}

// MARK: Apple Health

private struct HealthDetail: View {
    @Environment(AppStore.self) private var store
    var back: () -> Void
    @Binding var asked: Bool

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                DetailHeader(title: L("Apple Health"), back: back)
                VStack(spacing: 0) {
                    ForEach(RoutineID.allCases.filter(\.usesHealth)) { id in
                        HStack(spacing: 14) {
                            Icon(d: id.icon, size: 24, color: store.settings.healthOn(id) ? id.hue : Theme.muted, width: 1.7)
                            Text(id.name).bodyStyle().frame(maxWidth: .infinity, alignment: .leading)
                            GlassSwitch(isOn: Binding(get: { store.settings.healthOn(id) }, set: { store.settings[id].useHealth = $0 }),
                                        label: id.name)
                        }
                        .frame(minHeight: 64)
                    }
                }
                .padding(.top, 22)

                Group {
                    if asked || store.healthService == nil {
                        // Read access lives in the Health app; HealthKit never tells the app what was allowed.
                        SettingsRow(icon: Glyph.heart, label: L("Open Health")) {
                            Haptics.tap()
                            if let url = Links.health { UIApplication.shared.open(url) }
                        }
                    } else {
                        SettingsRow(icon: Glyph.heart, label: L("Connect Apple Health")) {
                            Haptics.tap()
                            Task {
                                await store.healthService?.start()
                                asked = await store.healthService?.hasAsked() ?? false
                            }
                        }
                    }
                }
                .padding(.top, 30)
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 60)
        }
        .topFade()
    }
}

// MARK: Export and links

/// Every day's numbers as a CSV file for the share sheet.
/// Built only when the file is shared, not every time Settings redraws.
struct CSVExport: Transferable {
    let store: AppStore

    static let fileName = "Haru.csv"

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .commaSeparatedText) { export in
            Data(await export.store.exportCSV().utf8)
        }
        .suggestedFileName(fileName)
    }
}

enum Links {
    static let appID = "6844395344"
    static let review = URL(string: "itms-apps://itunes.apple.com/app/id\(appID)?action=write-review")
    /// Answers to common questions and how to reach us, in a page anyone can read without an account.
    static let support = URL(string: "https://laf-labs.github.io/health-app/support/")
    static let privacy = URL(string: "https://laf-labs.github.io/health-app/privacy/")
    static let health = URL(string: "x-apple-health://")

    static var version: String {
        let info = Bundle.main.infoDictionary
        let v = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = info?["CFBundleVersion"] as? String ?? ""
        return b.isEmpty ? "Haru \(v)" : "Haru \(v) (\(b))"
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
    @State private var toast: ToastItem? = nil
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
            .topFade()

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
                        PrimaryButton(haptic: false, action: donePick) { Text("Done") }
                    }
                    .padding(.top, 28)
                }
            }
        }
        .toast($toast, bottom: 40)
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
        case .water: return (Format.decimal(v / 1000, digits: 2), "L")
        case .sleep: return ("\(Int(v) / 60):\(String(format: "%02d", Int(v) % 60))", L("h"))
        case .walk: return (Format.int(v), "")
        case .run: return (Format.decimal(v, digits: 1), "km")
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
            ForEach(Array(store.settings.habits.enumerated()), id: \.element.id) { i, h in
                HStack(spacing: 14) {
                    Circle().strokeBorder(Theme.checkRing, lineWidth: 1.5).frame(width: 18, height: 18).frame(width: 24)
                    // Tap the name to rename it in place.
                    HabitNameField(habit: h) { name in
                        guard let k = store.settings.habits.firstIndex(where: { $0.id == h.id }) else { return }
                        store.settings.habits[k].name = name
                    }
                    RoundButton(icon: Glyph.minus, color: Theme.soft, label: L("Remove \(h.displayName)")) { removeHabit(h) }
                }
                .frame(minHeight: 64)
                .contentShape(Rectangle())
                // Long-press to move a routine; the order here is the order on the Routine page.
                .contextMenu {
                    if i > 0 { Button { moveHabit(i, by: -1) } label: { Label(L("Move up"), systemImage: "arrow.up") } }
                    if i < store.settings.habits.count - 1 { Button { moveHabit(i, by: 1) } label: { Label(L("Move down"), systemImage: "arrow.down") } }
                }
                .accessibilityAction(named: L("Move up")) { moveHabit(i, by: -1) }
                .accessibilityAction(named: L("Move down")) { moveHabit(i, by: 1) }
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

    private func moveHabit(_ i: Int, by step: Int) {
        let j = i + step
        guard store.settings.habits.indices.contains(i), store.settings.habits.indices.contains(j) else { return }
        Haptics.tick()
        withAnimation(Theme.ease) { store.settings.habits.swapAt(i, j) }
    }

    /// Like on the Routine page: gone at once, back with Undo, history kept under the same id.
    private func removeHabit(_ h: Habit) {
        guard let i = store.settings.habits.firstIndex(where: { $0.id == h.id }) else { return }
        withAnimation(Theme.ease) { _ = store.settings.habits.remove(at: i) }
        toast = ToastItem(text: L("Routine deleted")) { [store] in
            guard !store.settings.habits.contains(where: { $0.id == h.id }),
                  store.settings.habits.count < AppSettings.maxHabits else { return }
            withAnimation(Theme.ease) { store.settings.habits.insert(h, at: min(i, store.settings.habits.count)) }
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
                    let parts = Format.clockParts(t / 60, t % 60)
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        if let p = parts.period, parts.periodFirst { Text(p).font(Fonts.body(12)).opacity(0.65) }
                        Text(parts.time).font(Fonts.body(16))
                        if let p = parts.period, !parts.periodFirst { Text(p).font(Fonts.body(12)).opacity(0.65) }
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

/// A routine's name that edits in place: tap, type, return. An emptied name goes back to what it was,
/// and a starter routine left as it is keeps following the app's language.
private struct HabitNameField: View {
    let habit: Habit
    var save: (String) -> Void
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField("", text: $text, axis: .vertical)
            .lineLimit(1...2)
            .font(Fonts.body(16)).tracking(-0.3).foregroundStyle(Theme.text).tint(RoutineID.water.hue)
            .submitLabel(.done)
            .focused($focused)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onAppear { text = habit.displayName }
            .onChange(of: habit.name) { _, _ in if !focused { text = habit.displayName } }
            .onChange(of: text) { _, v in
                // Return ends editing (a vertical field would otherwise take it as a new line).
                if v.contains("\n") { text = v.replacingOccurrences(of: "\n", with: ""); focused = false; return }
                if v.count > 40 { text = String(v.prefix(40)) }
            }
            .onChange(of: focused) { _, on in if !on { commit() } }
            .onSubmit(commit)
            .accessibilityLabel(habit.displayName)
    }

    private func commit() {
        let n = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { text = habit.displayName; return }
        if n != habit.displayName { save(n); Haptics.tap() }
    }
}
