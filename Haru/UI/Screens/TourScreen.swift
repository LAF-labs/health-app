import SwiftUI
import HaruCore

/// First launch: the whole app in one sweep. The real screens run on a sample day that fills in as each
/// one arrives (the droplet pours, the moon waxes, the footprints light), so there is nothing to imagine
/// and nothing to do. It glides on by itself until a finger takes over: swipe, the wheel or Next.
/// It ends on the routines to keep and Apple Health. Settings → Look around plays it again.
struct TourScreen: View {
    @Environment(AppStore.self) private var store
    @Environment(\.columnBleed) private var bleed
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var health: HealthService?
    /// Played again from Settings: ends on the month, with nothing to choose.
    var replay = false
    var finish: () -> Void

    enum Stage { case hello, pages, insights, month, choose }
    @State private var stage: Stage = .hello
    @State private var active: RoutineID = .water
    /// The sample day behind the tour; the person's own records are never touched.
    @State private var sample = SampleDay()
    /// Gliding on by itself. Any touch ends that for good.
    @State private var gliding = false
    @State private var insightsSeen = false
    /// A soft ring shows where the next tap would go, just before the tour makes it.
    @State private var hintWheel = false
    @State private var hintToday = false
    @State private var ringsShown = false
    /// The title reads the month. It keeps its words while it fades out on the way to the last step.
    @State private var titledMonth = false
    @State private var born = false
    @State private var connecting = false
    @GestureState(resetTransaction: Transaction(animation: Theme.ease)) private var dragX: CGFloat = 0

    private let ids = RoutineID.allCases
    private var idx: Int { ids.firstIndex(of: active) ?? 0 }
    private var onPages: Bool { stage == .hello || stage == .pages }

    var body: some View {
        GeometryReader { geo in
            let W = geo.size.width
            ZStack(alignment: .top) {
                // Explicit layers: a view on its way out would otherwise drop behind the backdrop and vanish at once.
                Theme.bg.ignoresSafeArea().bleedSideways().zIndex(-2)
                backdrop.zIndex(-1)

                Group {
                    pages(W: W)
                        .scaleEffect(stage == .insights ? 0.94 : 1)
                        // Gone before the sheet or the month settles in, and back once they have left, so numbers
                        // never show through numbers.
                        .animation(onPages ? .easeOut(duration: 0.3).delay(0.22) : .easeOut(duration: 0.18)) { $0.opacity(onPages ? 1 : 0) }

                    if stage == .insights {
                        insights(height: geo.size.height)
                            .transition(.offset(y: 120).combined(with: .opacity))
                            .zIndex(1)
                    }
                    if stage == .month {
                        month.transition(.opacity.combined(with: .scale(scale: 1.04))).zIndex(1)
                    }
                }
                .environment(sample.store)
                .accessibilityHidden(true)

                // Neither is for touching here; a sideways swipe still turns the tour. The wheel, above
                // this, keeps its own drags.
                Color.clear
                    .contentShape(Rectangle())
                    .simultaneousGesture(swipe(W: W))
                    .allowsHitTesting(stage == .insights || stage == .month)
                    .accessibilityHidden(true)
                    .zIndex(2)

                if stage == .choose {
                    choose
                        .contentShape(Rectangle())
                        .simultaneousGesture(swipe(W: W))
                        .transition(.lift)
                        .zIndex(3)
                }

                header.zIndex(4)
                footer.zIndex(4)
            }
        }
        .animation(Theme.ease, value: active)
        .animation(.timingCurve(0.22, 0.9, 0.25, 1, duration: 0.6), value: stage)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .onAppear { born = true; jumpForScreenshots() }
        .task(id: Pour(stage: stage, id: active)) { await arrive() }
        .task(id: Glide(on: gliding && scenePhase == .active, stage: stage, id: active)) { await glide() }
        .onChange(of: line) { _, v in UIAccessibility.post(notification: .announcement, argument: v) }
    }

    private struct Pour: Equatable { var stage: Stage; var id: RoutineID }
    private struct Glide: Equatable { var on: Bool; var stage: Stage; var id: RoutineID }

    // MARK: The real screens

    /// One glow behind every page, turning from one routine's color to the next (the pages leave out
    /// their own, which would meet in a line at the edge between two of them).
    private var backdrop: some View {
        GeometryReader { geo in
            RadialGradient(colors: [active.bloom, .clear], center: UnitPoint(x: 0.5, y: 0.36), startRadius: 0, endRadius: geo.size.width * 0.75)
                .frame(width: geo.size.width * 3)
                .frame(width: geo.size.width)
                .scaleEffect(x: 1.8, y: 1, anchor: UnitPoint(x: 0.5, y: 0.36))
        }
        .ignoresSafeArea()
        .opacity(onPages || stage == .insights ? 1 : 0)
        .allowsHitTesting(false)
    }

    private func pages(W: CGFloat) -> some View {
        // The neighbour waits past the screen's edge, as on the app's own pager.
        let gap = bleed * 2
        return HStack(spacing: gap) {
            ForEach(Array(ids.enumerated()), id: \.element) { i, id in
                Group {
                    if abs(i - idx) <= 1 {
                        RoutinePage(id: id)
                            .environment(\.pageActive, id == active && onPages && scenePhase == .active)
                    } else {
                        Color.clear
                    }
                }
                .frame(width: W)
                .mask { Rectangle().padding(.vertical, -2000).padding(.horizontal, -bleed) }
                .contentShape(Rectangle())
                .simultaneousGesture(swipe(W: W))
            }
        }
        .frame(width: W, alignment: .leading)
        .environment(\.touring, stage == .hello ? .hello : .page)
        .offset(x: -CGFloat(idx) * (W + gap) + dragX)
        .opacity(born ? 1 : 0)
        .animation(.easeOut(duration: 1.2), value: born)
        .allowsHitTesting(onPages)
    }

    /// The insights sheet, stopped short of its foot so the wheel it came from stays in view below.
    private func insights(height: CGFloat) -> some View {
        let room = height - Self.insightsTop - Self.captionBottom - Self.captionHeight - 14
        let k = min(1, room / Self.insightsHeight)
        return GeometryReader { geo in
            InsightPage(id: active, brief: true)
                .frame(width: geo.size.width / k, height: Self.insightsHeight, alignment: .top)
                .scaleEffect(k, anchor: .topLeading)
                .frame(width: geo.size.width, height: room, alignment: .topLeading)
                .background(SheetBackground())
                .clipShape(RoundedRectangle(cornerRadius: 48, style: .continuous))
        }
        .frame(height: room)
        .padding(.horizontal, Theme.sheetInset)
        .padding(.top, Self.insightsTop)
        .allowsHitTesting(false)
    }

    /// The month's rings alone, whole above the words.
    private var month: some View {
        CalendarScreen(monthOffset: .constant(monthOffset))
            .environment(\.ringsShown, ringsShown)
            .allowsHitTesting(false)
    }

    /// Early in a month there is little to see yet: show the one before.
    private var monthOffset: Int { Calendar.current.component(.day, from: sample.store.today) < 12 ? -1 : 0 }

    // MARK: Routines to keep

    private var autos: [RoutineID] { store.enabledIDs.filter { [.sleep, .walk, .run].contains($0) } }
    private var needsHealth: Bool { !autos.isEmpty && (health == nil || HealthService.isAvailable) }

    private var choose: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: 59)
            Text(L("What will you keep up with?")).titleStyle()
                .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
                .padding(.horizontal, Theme.margin)
                .padding(.top, 8)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 12)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 3), spacing: 20) {
                ForEach(Array(ids.enumerated()), id: \.element) { i, id in
                    orb(id).rise(true, delay: 0.12 + Double(i) * 0.06)
                }
            }
            .padding(.horizontal, Theme.margin)
            Spacer(minLength: 12)
            Color.clear.frame(height: Self.captionBottom + Self.captionHeight)
        }
        .background {
            RadialGradient(colors: [Theme.settingsBloom, .clear], center: UnitPoint(x: 0.5, y: 0.42), startRadius: 0, endRadius: 340)
                .scaleEffect(x: 1.6, y: 1).ignoresSafeArea().bleedSideways().allowsHitTesting(false)
        }
    }

    /// A routine as its own small light: lit while it is kept, a faint outline when not.
    private func orb(_ id: RoutineID) -> some View {
        let on = store.settings.isOn(id)
        return Button {
            // One routine always stays on: the app has nothing to show without one.
            guard !on || store.enabledIDs.count > 1 else { Haptics.soft(0.4); return }
            withAnimation(.timingCurve(0.3, 1.6, 0.4, 1, duration: 0.45)) { store.settings[id].isOn.toggle() }
            Haptics.tap()
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(RadialGradient(colors: [id.hue.opacity(0.34), id.hue.opacity(0.10), .clear], center: .center, startRadius: 0, endRadius: 56))
                        .frame(width: 112, height: 112)
                        .scaleEffect(on ? 1 : 0.4)
                        .opacity(on ? 1 : 0)
                    Icon(d: id.icon, size: 44, color: on ? id.hue : Theme.muted.opacity(0.6), width: 1.4)
                        .shadow(color: on ? id.hue.opacity(0.6) : .clear, radius: 9)
                        .scaleEffect(on ? 1 : 0.86)
                }
                .frame(height: 100)
                Text(id.name).bodyStyle(on ? Theme.text : Theme.muted).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(id.name)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    // MARK: Around them

    private static let captionHeight: CGFloat = 60
    /// From the screen's foot to the words: wheel, button, a breath.
    private static let captionBottom: CGFloat = Wheel.height + 18 + 56 + 20
    private static let insightsTop: CGFloat = 66
    /// Title, number, chart, weekdays and the three figures.
    private static let insightsHeight: CGFloat = 566

    private var line: String {
        switch stage {
        case .hello: return ""
        case .insights: return L("Tap again for your last seven days")
        case .month: return L("Tap “Today” to see the month")
        case .choose: return needsHealth ? autos.map(\.name).joined(separator: " · ") + "\n" + L("Recorded on its own") : ""
        case .pages:
            switch active {
            case .water: return L("One tap for every glass")
            case .sleep: return L("Your night, noted while you sleep")
            case .walk: return L("Every step lights the way")
            case .run: return L("Your runs draw themselves")
            case .workout: return L("Move, and your heart fills up")
            case .routine: return L("Small habits, one tap each")
            }
        }
    }

    private var header: some View {
        HStack {
            Button { touched(); Haptics.soft(0.6); if stage == .month { go(.pages) } else { go(.month) } } label: {
                HStack(spacing: 8) {
                    Text(titledMonth ? monthName : L("Today")).titleStyle().contentTransition(.opacity)
                    Icon(d: Glyph.chevronDown, size: 18, color: Theme.muted, width: 2)
                        .rotationEffect(.degrees(titledMonth ? 180 : 0))
                        .padding(.top, 4)
                }
                .frame(height: 44)
                .contentShape(Rectangle())
                .overlay { if hintToday { TapRing() } }
            }
            .buttonStyle(.plain)
            .opacity(stage == .hello || stage == .choose ? 0 : stage == .insights ? 0.25 : 1)
            .allowsHitTesting(stage == .pages || stage == .month)
            .accessibilityHidden(stage != .pages && stage != .month)
            .accessibilityLabel(stage == .month ? L("Back to today") : L("Show month calendar"))
            Spacer()
            if stage != .choose || (needsHealth && !connecting) {
                Button { touched(); Haptics.tap(); skip() } label: {
                    Text(stage == .choose ? L("Later") : replay ? L("Close") : L("Skip")).bodyStyle(Theme.muted)
                        .contentTransition(.opacity)
                        .frame(minWidth: 44, minHeight: 44, alignment: .trailing).contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .transition(.opacity)
            }
        }
        .padding(.horizontal, Theme.margin)
        .padding(.top, 15)
    }

    private var monthName: String {
        let d = Calendar.current.monthStart(monthOffset, from: sample.store.today)
        let m = d.formatted(.dateTime.month(.wide).locale(Format.locale))
        return m.prefix(1).uppercased(with: Format.locale) + m.dropFirst()
    }

    private var footer: some View {
        VStack(spacing: 0) {
            Spacer()
            ZStack {
                Text(line)
                    .font(Fonts.display(22, .medium)).tracking(-0.6).foregroundStyle(Theme.text)
                    .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
                    .id(line)
                    .transition(.lift)
            }
            .frame(maxWidth: .infinity).frame(height: Self.captionHeight)
            .padding(.horizontal, Theme.margin)
            .allowsHitTesting(false)

            PrimaryButton(action: { touched(); next() }) {
                Text(actionLabel).contentTransition(.opacity)
            }
            .allowsHitTesting(!connecting)
            .padding(.horizontal, Theme.margin)
            .padding(.top, 20)
            .rise(born, delay: 1.1)

            Wheel(ids: stage == .choose ? store.enabledIDs : ids, active: wheelActive,
                  onInsights: { id in touched(); insightsSeen = true; go(.insights, id) },
                  holdOpen: hintWheel || stage == .insights, hint: hintWheel, touched: touched)
                .padding(.horizontal, Theme.margin)
                .padding(.top, 18)
                .allowsHitTesting(stage == .pages || stage == .insights)
                .accessibilityHidden(stage != .pages && stage != .insights)
                .offset(y: stage == .hello || stage == .month ? 150 : 0)
                .opacity(stage == .hello || stage == .month ? 0 : 1)
                .animation(.timingCurve(0.3, 1.35, 0.4, 1, duration: 0.7), value: stage)
                // While the wheel is still rising, a finger in its place must not turn the page behind it.
                .background { Color.clear.contentShape(Rectangle()).gesture(DragGesture(minimumDistance: 0)) }
        }
    }

    private var actionLabel: String {
        switch stage {
        case .hello: L("Look around")
        case .month where replay: L("Done")
        case .choose: connecting ? L("Connecting") : needsHealth ? L("Connect Apple Health") : L("Start your day")
        default: L("Next")
        }
    }

    /// Sliding along the wheel turns the tour's pages, as it does the app's.
    private var wheelActive: Binding<RoutineID> {
        Binding(get: { stage == .choose ? (store.enabledIDs.first ?? .water) : active },
                set: { id in touched(); go(.pages, id) })
    }

    // MARK: Moving through it

    private func touched() { gliding = false }

    private func go(_ s: Stage, _ id: RoutineID? = nil) {
        hintWheel = false
        hintToday = false
        ringsShown = false
        if let id { active = id }
        if s != .choose { titledMonth = s == .month }
        stage = s
    }

    private func next() {
        switch stage {
        case .hello:
            // VoiceOver and Reduce Motion set their own pace.
            gliding = !reduceMotion && !UIAccessibility.isVoiceOverRunning && !UIAccessibility.isSwitchControlRunning
            go(.pages, .water)
        case .pages:
            if active == .walk, !insightsSeen {
                insightsSeen = true
                Haptics.soft(0.9)
                go(.insights)
            } else { afterPage() }
        case .insights: afterPage()
        case .month: if replay { finish() } else { go(.choose) }
        case .choose: if needsHealth { connect() } else { Haptics.success(); finish() }
        }
    }

    private func afterPage() {
        if idx + 1 < ids.count { go(.pages, ids[idx + 1]) } else { go(.month) }
    }

    private func previous() {
        switch stage {
        case .hello: break
        case .pages: if idx > 0 { go(.pages, ids[idx - 1]) } else { go(.hello) }
        // `active` is still the page it came from, by Next or by the title.
        case .insights, .month: go(.pages)
        case .choose: go(.month)
        }
    }

    private func skip() {
        if replay || stage == .choose { finish() } else { go(.choose) }
    }

    private func connect() {
        connecting = true
        Task {
            if let health { await health.start() } else { try? await Task.sleep(for: .milliseconds(800)) }
            Haptics.success()
            finish()
        }
    }

    /// The page that just arrived lives through its sample day.
    private func arrive() async {
        switch stage {
        case .hello: sample.firstGlass()
        case .pages: await sample.pour(active, at: reduceMotion ? nil : 0.45)
        case .insights: sample.finish(active)
        case .month:
            for id in ids { sample.finish(id) }
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 250))
            guard !Task.isCancelled else { return }
            ringsShown = true
        case .choose: break
        }
    }

    /// Moves on after a page has filled and its line has been read. The month waits for a tap.
    private func glide() async {
        guard gliding, scenePhase == .active, stage == .pages || stage == .insights else { return }
        guard await pause(stage == .insights ? 3.8 : 3.0) else { return }
        if stage == .pages, active == .walk, !insightsSeen { hintWheel = true } else if stage == .pages, idx == ids.count - 1 { hintToday = true }
        if hintWheel || hintToday {
            Haptics.soft(0.5)
            guard await pause(0.95) else { hintWheel = false; hintToday = false; return }
        }
        Haptics.tick()
        next()
    }

    private func pause(_ seconds: Double) async -> Bool {
        do { try await Task.sleep(for: .seconds(seconds)) } catch { return false }
        return !Task.isCancelled && gliding
    }

    private func swipe(W: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .global)
            .updating($dragX) { v, s, _ in
                guard stage == .pages, abs(v.translation.width) > abs(v.translation.height) else { return }
                let forward = v.translation.width < 0
                // Where the next stop is not a page, the page only leans.
                let leans = forward ? (idx == ids.count - 1 || active == .walk && !insightsSeen) : idx == 0
                s = v.translation.width * (leans ? 0.3 : 1)
            }
            .onChanged { _ in if gliding { touched() } }
            .onEnded { v in
                let w = v.translation.width, p = v.predictedEndTranslation.width
                guard !connecting, abs(w) > abs(v.translation.height) else { return }
                if w < -60 || p < -W / 2 {
                    // Choosing ends with its button, never with a stray swipe.
                    guard stage != .choose, !(replay && stage == .month) else { return }
                    Haptics.tick(); next()
                    if stage == .pages, active == .water { touched() }
                } else if w > 60 || p > W / 2, stage != .hello {
                    Haptics.tick(); previous()
                }
            }
    }

    /// `-tourStop walk` (or insights, month, choose; DEBUG) opens the tour there, holding still.
    private func jumpForScreenshots() {
        #if DEBUG
        guard let stop = UserDefaults.standard.string(forKey: "tourStop") else { return }
        switch stop {
        case "insights": insightsSeen = true; go(.insights, .walk)
        case "month": go(.month, .routine)
        case "choose": go(.choose)
        default: if let id = RoutineID(rawValue: stop) { go(.pages, id) }
        }
        #endif
    }
}

/// Two months of sample history in memory, with a today that fills in one routine at a time.
@MainActor
final class SampleDay {
    /// Built on first use: SwiftUI makes and drops spare copies of this object while the tour is up.
    private(set) lazy var store: AppStore = {
        let store = AppStore(inMemory: true, clock: Launch.clock)
        DemoData.fill(store, includingToday: false)
        return store
    }()
    private var day = HealthDay()
    private var done: Set<RoutineID> = []

    /// The hello's droplet already holds a little water.
    func firstGlass() {
        if store.waterML(store.today) == 0 { store.addWater(500) }
    }

    /// Plays the routine's day once, after `delay`; nil shows the result at once. Swiped away half way,
    /// it runs to its end without the haptics.
    func pour(_ id: RoutineID, at delay: Double?) async {
        guard let delay else { finish(id); return }
        guard !done.contains(id) else { return }
        try? await Task.sleep(for: .seconds(delay))
        // Only passed by: it plays when someone stops here.
        guard !Task.isCancelled, done.insert(id).inserted else { return }
        firstGlass()
        switch id {
        case .water:
            for ml in Self.glasses {
                withAnimation(.snappy) { _ = store.addWater(ml) }
                await beat(0.42) { Haptics.soft(0.6) }
            }
        case .routine:
            for h in store.settings.habits.prefix(2) {
                withAnimation(.timingCurve(0.3, 1.6, 0.4, 1, duration: 0.35)) { store.toggleHabit(h, on: store.today) }
                await beat(0.45) { Haptics.success() }
            }
        case .sleep, .walk, .run, .workout:
            let steps = 42
            for i in 1...steps {
                let x = Double(i) / Double(steps)
                set(id, 1 - pow(1 - x, 3))
                await beat(1.0 / 30) { if i % 7 == 0 { Haptics.soft(0.35) } }
            }
        }
    }

    /// The routine's day as it ends up, with no show.
    func finish(_ id: RoutineID) {
        guard done.insert(id).inserted else { return }
        firstGlass()
        switch id {
        case .water: for ml in Self.glasses { store.addWater(ml) }
        case .routine: for h in store.settings.habits.prefix(2) { store.toggleHabit(h, on: store.today) }
        case .sleep, .walk, .run, .workout: set(id, 1)
        }
    }

    private static let glasses = [250, 250, 450]

    private func beat(_ seconds: Double, _ haptic: () -> Void) async {
        guard !Task.isCancelled else { return }
        haptic()
        try? await Task.sleep(for: .seconds(seconds))
    }

    /// `x` of the way through the sample value (0 to 1).
    private func set(_ id: RoutineID, _ x: Double) {
        let full = DemoData.health(back: 0, today: store.today)
        switch id {
        case .sleep: day.sleep = full.sleep; day.sleepMinutes = full.sleepMinutes * x
        case .walk: day.steps = full.steps * x
        case .run: day.runKm = full.runKm * x; day.runSeconds = full.runSeconds * x
        case .workout: day.workoutMinutes = full.workoutMinutes * x
        case .water, .routine: break
        }
        store.setHealth([Day(store.today): day])
    }
}

/// Whether to show the tour: once, on a real first launch, or with `-onboarding YES`.
enum Onboarding {
    static let key = "onboarded"
    static var needed: Bool {
        if UserDefaults.standard.bool(forKey: "onboarding") { return true }
        return !Launch.isolated && !UserDefaults.standard.bool(forKey: key)
    }
    static func markDone() { UserDefaults.standard.set(true, forKey: key) }
}

/// How a routine page shows inside the tour: only its visual and number, or the hello over it.
enum Touring { case no, page, hello }

extension EnvironmentValues {
    @Entry var touring: Touring = .no
    /// False holds the month's rings empty; turning true draws them in, day after day.
    @Entry var ringsShown: Bool? = nil
}

/// A ring that opens from a fingertip: "here".
struct TapRing: View {
    @State private var out = false
    var body: some View {
        ZStack {
            Circle().fill(Color.white.opacity(0.16)).frame(width: 44, height: 44)
                .scaleEffect(out ? 0.8 : 1.3).opacity(out ? 1 : 0)
                .animation(.easeOut(duration: 0.3), value: out)
            Circle().stroke(Color.white.opacity(0.5), lineWidth: 1.5).frame(width: 44, height: 44)
                .scaleEffect(out ? 2 : 0.7).opacity(out ? 0 : 1)
                .animation(.easeOut(duration: 0.75).delay(0.15), value: out)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { out = true }
    }
}

private struct Lift: ViewModifier {
    var y: CGFloat
    var blur: CGFloat
    var opacity: Double
    func body(content: Content) -> some View { content.opacity(opacity).offset(y: y).blur(radius: blur) }
}

extension AnyTransition {
    /// Rises in from below, softly out of focus, and leaves upward the same way.
    static var lift: AnyTransition {
        .asymmetric(
            insertion: .modifier(active: Lift(y: 30, blur: 6, opacity: 0), identity: Lift(y: 0, blur: 0, opacity: 1)),
            removal: .modifier(active: Lift(y: -22, blur: 6, opacity: 0), identity: Lift(y: 0, blur: 0, opacity: 1)))
    }
}

private struct Rise: ViewModifier {
    var on: Bool
    var delay: Double
    @State private var shown = false
    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0).offset(y: shown ? 0 : 18).blur(radius: shown ? 0 : 6)
            .onAppear { if on { appear() } }
            .onChange(of: on) { _, v in if v { appear() } }
    }
    private func appear() {
        withAnimation(.timingCurve(0.22, 0.9, 0.25, 1, duration: 0.8).delay(delay)) { shown = true }
    }
}

extension View {
    /// Fades up into place after `delay` once `on` is true.
    func rise(_ on: Bool, delay: Double) -> some View { modifier(Rise(on: on, delay: delay)) }
}
