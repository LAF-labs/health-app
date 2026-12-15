import SwiftUI
import HaruCore

/// First launch, as on the canvas (온보딩): a hello over the glass, the routines to keep,
/// then Apple Health for the ones that record themselves. The app itself takes over after
/// that, with a few whispered hints (see `Coach`).
struct OnboardingScreen: View {
    @Environment(AppStore.self) private var store
    var health: HealthService?
    var finish: () -> Void

    enum Step { case hello, pick, health }
    @State private var step: Step = .hello
    @State private var born = false
    @State private var connecting = false
    @State private var bloom = false

    /// Sleep, walking and running fill in from Apple Health with nothing to tap.
    static func isAuto(_ id: RoutineID) -> Bool { [.sleep, .walk, .run].contains(id) }
    private var autos: [RoutineID] { store.enabledIDs.filter(Self.isAuto) }
    private var needsHealth: Bool { !autos.isEmpty && (health == nil || HealthService.isAvailable) }

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea().bleedSideways()
            backdrop

            switch step {
            case .hello: hello.transition(.lift)
            case .pick: pick.transition(.lift)
            case .health: healthStep.transition(.lift)
            }

            VStack(spacing: 0) {
                Spacer()
                // The wheel arrives with the list and fills in as routines are picked.
                Wheel(ids: store.enabledIDs, active: .constant(store.enabledIDs.first ?? .water), onInsights: { _ in })
                    .padding(.horizontal, Theme.margin)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .opacity(step == .pick ? 1 : 0)
                    .offset(y: step == .pick ? 0 : 120)
                    .animation(.timingCurve(0.3, 1.35, 0.4, 1, duration: 0.8).delay(step == .pick ? 0.5 : 0), value: step)
            }
        }
        .animation(.timingCurve(0.22, 0.9, 0.25, 1, duration: 0.7), value: step)
        .onAppear { withAnimation(.easeOut(duration: 1.2)) { born = true } }
    }

    // MARK: Steps

    private var hello: some View {
        stage(hero: {
            ZStack {
                Ellipse().fill(Theme.waterBloom).frame(width: 200, height: 170).blur(radius: 55).opacity(0.18).offset(y: 82)
                WaterGlass(fill: 0.3)
                    .aspectRatio(1, contentMode: .fit)
                    .environment(\.pageActive, true)
            }
            .opacity(born ? 1 : 0)
            .offset(y: born ? 0 : 24)
            .animation(.timingCurve(0.22, 0.9, 0.25, 1, duration: 1.4).delay(0.1), value: born)
        }, number: {
            Text(verbatim: "Haru").font(Fonts.display(80)).tracking(-4).foregroundStyle(Theme.text)
                .rise(born, delay: 0.55)
        }, sub: {
            Text(L("Just today, lightly.")).bodyStyle(Theme.muted).rise(born, delay: 0.95)
        }, action: {
            PrimaryButton(action: next) { Text(L("Get started")) }.rise(born, delay: 1.2)
        })
    }

    private var pick: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L("What will you keep up with?")).titleStyle()
                .lineLimit(1).minimumScaleFactor(0.6)
                .frame(height: 44)
                .padding(.top, 12)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(Array(RoutineID.allCases.enumerated()), id: \.element) { i, id in
                    pickRow(id).rise(true, delay: 0.18 + Double(i) * 0.05)
                }
            }
            .padding(.top, 28)
            Spacer(minLength: 20)
            PrimaryButton(action: next) { Text(L("Next")) }
            Color.clear.frame(height: Wheel.height + 18)
        }
        .padding(.horizontal, Theme.margin)
    }

    private func pickRow(_ id: RoutineID) -> some View {
        let on = store.settings.isOn(id)
        return Button {
            // One routine always stays on: the app has nothing to show without one.
            guard !on || store.enabledIDs.count > 1 else { Haptics.soft(0.4); return }
            withAnimation(.timingCurve(0.3, 1.6, 0.4, 1, duration: 0.4)) { store.settings[id].isOn.toggle() }
            Haptics.tap()
        } label: {
            HStack(spacing: 16) {
                Icon(d: id.icon, size: 28, color: on ? id.hue : Theme.muted, width: 1.6)
                    .shadow(color: on ? id.hue.opacity(0.55) : .clear, radius: 6)
                    .scaleEffect(on ? 1 : 0.92)
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(id.name).font(Fonts.body(18)).tracking(-0.4).foregroundStyle(on ? Theme.text : Theme.muted)
                    if Self.isAuto(id) {
                        Text(L("Automatic")).font(Fonts.body(14)).tracking(-0.3).foregroundStyle(Theme.muted)
                            .opacity(on ? 1 : 0.5)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                ZStack {
                    Circle().fill(on ? Theme.checkFill : .clear)
                        .shadow(color: on ? Theme.checkGlow : .clear, radius: 4)
                    if !on { Circle().strokeBorder(Theme.checkRing, lineWidth: 1.5) }
                    Icon(d: Glyph.checkBold, size: 17, color: Theme.inkOnLight, width: 2.2).opacity(on ? 1 : 0)
                }
                .frame(width: 28, height: 28)
                .scaleEffect(on ? 1 : 0.86)
            }
            .frame(height: 66)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.isAuto(id) ? "\(id.name), \(L("Automatic"))" : id.name)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    private var healthStep: some View {
        let first = autos.first ?? .sleep
        return stage(hero: {
            ZStack {
                Circle().fill(RadialGradient(colors: [first.hue.opacity(0.5), .clear], center: .center, startRadius: 0, endRadius: 150))
                    .frame(width: 300, height: 300)
                    .scaleEffect(bloom ? 1.15 : 0.6)
                    .opacity(bloom ? 0 : (connecting ? 0.6 : 0))
                if first == .sleep {
                    MoonView(phase: 0.06).environment(\.pageActive, true)
                        .frame(width: 300, height: 300)
                } else {
                    Ellipse().fill(first.hue).frame(width: 200, height: 200).blur(radius: 70).opacity(0.14)
                    Icon(d: first.icon, size: 150, color: first.hue.opacity(0.45), width: 0.9)
                }
            }
        }, number: {
            Text(L("Recorded on its own")).titleStyle().multilineTextAlignment(.center)
                .lineLimit(2).minimumScaleFactor(0.7)
                .padding(.horizontal, Theme.margin)
        }, sub: {
            Text(autos.map(\.name).joined(separator: " · ")).bodyStyle(Theme.muted)
        }, action: {
            PrimaryButton(action: connect) { Text(connecting ? L("Connecting") : L("Connect Apple Health")).contentTransition(.opacity) }
                .allowsHitTesting(!connecting)
        }, below: {
            Button { Haptics.tap(); finish() } label: {
                Text(L("Later")).bodyStyle(Theme.muted).frame(maxWidth: .infinity).frame(height: 44).contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .padding(.top, 8)
            .opacity(connecting ? 0 : 1)
        })
    }

    // MARK: Layout and flow

    /// The routine screens' own layout (hero, number, line, action), so the app takes over without a jump.
    private func stage<H: View, N: View, S: View, A: View, B: View>(
        @ViewBuilder hero: () -> H, @ViewBuilder number: () -> N, @ViewBuilder sub: () -> S,
        @ViewBuilder action: () -> A, @ViewBuilder below: () -> B = { EmptyView() }) -> some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: 59)
            hero().frame(maxWidth: .infinity, minHeight: 180, maxHeight: 340).padding(.horizontal, Theme.margin).layoutPriority(1)
            number().frame(height: 88).padding(.top, 4)
            sub().lineLimit(1).minimumScaleFactor(0.75).frame(minHeight: 24).padding(.top, 4)
            Spacer(minLength: 20)
            action().frame(height: 56).padding(.horizontal, Theme.margin)
            below().padding(.horizontal, Theme.margin)
            Spacer().frame(maxHeight: Wheel.height + 18 - 52)
        }
    }

    private var backdrop: some View {
        let hue: Color = switch step {
        case .hello: RoutineID.water.bloom
        case .pick: Theme.settingsBloom
        case .health: (autos.first ?? .sleep).bloom
        }
        return GeometryReader { geo in
            RadialGradient(colors: [hue, .clear], center: UnitPoint(x: 0.5, y: 0.36), startRadius: 0, endRadius: geo.size.width * 0.75)
                .frame(width: geo.size.width * 3)
                .frame(width: geo.size.width)
                .scaleEffect(x: 1.8, y: 1, anchor: UnitPoint(x: 0.5, y: 0.36))
                .animation(.easeInOut(duration: 0.7), value: step)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    private func next() {
        switch step {
        case .hello: step = .pick
        case .pick: if needsHealth { step = .health } else { finish() }
        case .health: finish()
        }
    }

    private func connect() {
        connecting = true
        Task {
            if let health { await health.start() } else { try? await Task.sleep(for: .milliseconds(800)) }
            withAnimation(.easeOut(duration: 1.6)) { bloom = true }
            Haptics.success()
            try? await Task.sleep(for: .milliseconds(700))
            finish()
        }
    }
}

/// Whether to show the first-launch flow: once, on a real launch, or with `-onboarding YES`.
enum Onboarding {
    static let key = "onboarded"
    static var needed: Bool {
        if UserDefaults.standard.bool(forKey: "onboarding") { return true }
        return !Launch.isolated && !UserDefaults.standard.bool(forKey: key)
    }
    static func markDone() { UserDefaults.standard.set(true, forKey: key) }
}

/// The hints the app whispers right after onboarding, one at a time, each gone once it is done.
enum Coach: Equatable {
    case water, wheel, insights, calendar, calendarOpen

    var text: String {
        switch self {
        case .water: L("Pour your first glass")
        case .wheel: L("Swipe the line below, or the screen, sideways")
        case .insights: L("Tap the same one once more")
        case .calendar: L("Tap “Today” to see the month")
        case .calendarOpen: L("Every day adds up here")
        }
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
