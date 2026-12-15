import SwiftUI

// MARK: Buttons

/// Light pill ("Add water"). 56pt tall.
struct PrimaryButton<Label: View>: View {
    /// Off where the action plays its own haptic (a log's success beat), so a tap never buzzes twice.
    var haptic = true
    var action: () -> Void
    @ViewBuilder var label: () -> Label

    var body: some View {
        Button(action: { if haptic { Haptics.tap() }; action() }) {
            HStack(spacing: 10) { label() }
                .font(Fonts.body(16, .medium)).tracking(-0.35)
                .foregroundStyle(Theme.inkOnLight)
                .frame(maxWidth: .infinity).frame(height: 56)
                .background(Capsule().fill(Theme.primary))
                .overlay(Capsule().strokeBorder(Color.white, lineWidth: 1).mask(LinearGradient(colors: [.white, .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.08))))
                .shadow(color: Theme.primaryGlowNear.opacity(0.10), radius: 3.5, y: 2)
                .shadow(color: Theme.primaryGlowFar.opacity(0.22), radius: 7, y: 10)
        }
        .buttonStyle(PressStyle())
    }
}

/// Faint glass pill ("Adjust times", "Add run").
struct GlassButton<Label: View>: View {
    var action: () -> Void
    @ViewBuilder var label: () -> Label

    var body: some View {
        Button(action: { Haptics.tap(); action() }) {
            HStack(spacing: 10) { label() }
                .font(Fonts.body(16, .medium)).tracking(-0.35)
                .foregroundStyle(Theme.text)
                .frame(maxWidth: .infinity).frame(height: 56)
                .background(Capsule().fill(Theme.glass))
                .overlay(GlassRim(shape: Capsule()))
        }
        .buttonStyle(PressStyle())
    }
}

/// Round glass icon button.
struct RoundButton: View {
    var icon: String
    var size: CGFloat = 36
    var iconSize: CGFloat = 19
    var color: Color = Theme.muted
    var solid = false
    var label: String
    /// Off where the action plays its own haptic, so a tap never buzzes twice.
    var haptic = true
    /// How far the touch area reaches past the drawn circle.
    var reach: CGFloat = 6
    var action: () -> Void

    var body: some View {
        Button(action: { if haptic { Haptics.tap() }; action() }) {
            Icon(d: icon, size: iconSize, color: color, width: 1.7)
                .frame(width: size, height: size)
                .background(Circle().fill(solid ? AnyShapeStyle(Theme.control) : AnyShapeStyle(Theme.glass)))
                .overlay(solid ? AnyView(TopHighlight(shape: Circle(), opacity: 0.05)) : AnyView(GlassRim(shape: Circle())))
                .contentShape(Circle().inset(by: -reach))
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
    }
}

/// Subtle inner ring + top highlight used on glass controls.
struct GlassRim<S: InsettableShape>: View {
    var shape: S
    var body: some View {
        ZStack {
            shape.strokeBorder(Theme.glassRim, lineWidth: 1)
            TopHighlight(shape: shape, opacity: 0.08)
        }
        .allowsHitTesting(false)
    }
}

struct TopHighlight<S: InsettableShape>: View {
    var shape: S
    var opacity: Double
    var body: some View {
        shape.strokeBorder(Color.white.opacity(opacity), lineWidth: 1)
            .mask(LinearGradient(colors: [.white, .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.12)))
            .allowsHitTesting(false)
    }
}

struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

// MARK: Switch

struct GlassSwitch: View {
    @Binding var isOn: Bool
    var label: String
    @State private var refused = 0

    var body: some View {
        Button {
            let was = isOn
            withAnimation(.timingCurve(0.3, 1.35, 0.4, 1, duration: 0.35)) { isOn.toggle() }
            // A refused change (the last routine left on) answers with a small shake instead.
            if isOn != was { Haptics.tap() } else {
                Haptics.soft(0.4)
                withAnimation(.linear(duration: 0.36)) { refused += 1 }
            }
        } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule().fill(isOn ? Theme.switchOn : Theme.switchOff)
                    .overlay(Capsule().strokeBorder(Theme.switchRim, lineWidth: 1))
                Circle().fill(LinearGradient(colors: [.white, Theme.switchKnobShade], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .shadow(color: .black.opacity(0.27), radius: 2, y: 1)
                    .frame(width: 25, height: 25)
                    .padding(3)
            }
            .frame(width: 51, height: 31)
            .modifier(Shake(phase: CGFloat(refused)))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(isOn ? L("On") : L("Off"))
        .accessibilityAddTraits(.isToggle)
    }
}

/// A short sideways shake, for a change that cannot be made.
struct Shake: GeometryEffect {
    var phase: CGFloat
    nonisolated var animatableData: CGFloat {
        get { phase }
        set { phase = newValue }
    }
    nonisolated func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 5 * sin(phase * .pi * 4), y: 0))
    }
}

/// Fades a scrolling list out at its top edge instead of letting rows run under the status bar.
struct TopFade: ViewModifier {
    func body(content: Content) -> some View {
        content.mask {
            VStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 14)
                Color.black
            }
            .ignoresSafeArea(edges: .bottom)
        }
    }
}

// MARK: Floating sheet

/// Bottom panel floating 10pt from the screen edges, 48pt corners, near-black,
/// 7% white ring with a top highlight (the gestalt-style sheet).
struct FloatingSheet<Content: View>: View {
    @Binding var isPresented: Bool
    var onCancel: (() -> Void)? = nil
    /// The content has a drag of its own (the day sheet's sideways swipe), which would otherwise win
    /// over the sheet's: a downward drag anywhere on it still pulls the sheet down.
    var dragFromContent = false
    @ViewBuilder var content: () -> Content
    @GestureState(resetTransaction: Transaction(animation: Theme.ease)) private var drag: CGFloat = 0
    /// How far the keyboard reaches up from the bottom of the screen, so the sheet rides above it
    /// with its button in view.
    @State private var keyboard: CGFloat = 0

    var body: some View {
        ZStack(alignment: .bottom) {
            if isPresented {
                Theme.scrim
                    .background(.ultraThinMaterial.opacity(0.35))
                    .ignoresSafeArea()
                    .bleedSideways()
                    .transition(.opacity)
                    .onTapGesture { dismiss() }
                    .accessibilityHidden(true)

                VStack(spacing: 0) {
                    Capsule().fill(Color.white.opacity(0.15)).frame(width: 36, height: 5).padding(.top, 13)
                    content()
                        .padding(.horizontal, Theme.margin - 10)
                        .padding(.top, 22)
                        .padding(.bottom, 28)
                }
                .frame(maxWidth: .infinity)
                .background(
                    ZStack {
                        RoundedRectangle(cornerRadius: 48, style: .continuous).fill(.ultraThinMaterial)
                        RoundedRectangle(cornerRadius: 48, style: .continuous).fill(Theme.sheet)
                        RoundedRectangle(cornerRadius: 48, style: .continuous)
                            .fill(RadialGradient(colors: [Theme.sheetGlow, .clear], center: .top, startRadius: 0, endRadius: 260))
                    }
                )
                .overlay(
                    ZStack {
                        RoundedRectangle(cornerRadius: 48, style: .continuous).strokeBorder(Color.white.opacity(0.07), lineWidth: 1)
                        TopHighlight(shape: RoundedRectangle(cornerRadius: 48, style: .continuous), opacity: 0.10)
                    }
                )
                .clipShape(RoundedRectangle(cornerRadius: 48, style: .continuous))
                .padding(.horizontal, Theme.sheetInset)
                .padding(.bottom, Theme.sheetInset + keyboard)
                .offset(y: max(0, drag))
                // Global space: the sheet moves under the finger, so local translations would shake.
                .gesture(pull, including: dragFromContent ? .none : .all)
                .simultaneousGesture(pull, including: dragFromContent ? .all : .none)
                .transition(.move(edge: .bottom))
                .accessibilityElement(children: .contain)
                .accessibilityAddTraits(.isModal)
                .accessibilityAction(.escape) { dismiss() }
            }
        }
        .ignoresSafeArea(.container, edges: .bottom)
        // The sheet lifts itself (below), so the system's own keyboard avoidance stays out of it.
        .ignoresSafeArea(.keyboard)
        .animation(.timingCurve(0.22, 0.9, 0.25, 1, duration: 0.42), value: isPresented)
        .preference(key: SheetOpenKey.self, value: isPresented)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { n in
            guard let end = (n.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue else { return }
            let screen = UIScreen.main.bounds.height
            let duration = (n.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double) ?? 0.25
            withAnimation(.easeOut(duration: duration)) { keyboard = max(0, screen - end.minY) }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { n in
            let duration = (n.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double) ?? 0.25
            withAnimation(.easeOut(duration: duration)) { keyboard = 0 }
        }
    }

    private var pull: some Gesture {
        DragGesture(coordinateSpace: .global)
            // Alongside the content's own drag only a mostly-downward drag moves the sheet.
            .updating($drag) { v, s, _ in
                s = !dragFromContent || abs(v.translation.height) > abs(v.translation.width) ? v.translation.height : 0
            }
            .onEnded { v in
                guard !dragFromContent || abs(v.translation.height) > abs(v.translation.width) else { return }
                if v.translation.height > 90 || v.predictedEndTranslation.height > 240 { dismiss() }
            }
    }

    private func dismiss() {
        Haptics.soft(0.5)
        onCancel?()
        isPresented = false
    }
}

/// Lets the root hide the wheel and dim the header while any sheet is up.
struct SheetOpenKey: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

// MARK: Sheet title row

struct SheetTitle: View {
    var title: String
    var close: () -> Void
    var body: some View {
        HStack {
            Text(title).titleStyle().accessibilityAddTraits(.isHeader)
            Spacer()
            RoundButton(icon: Glyph.close, solid: true, label: L("Close"), haptic: false) { Haptics.soft(0.5); close() }
        }
    }
}

// MARK: Toast

struct Toast: View {
    var text: String
    var undo: (() -> Void)? = nil
    var body: some View {
        HStack(spacing: 9) {
            Icon(d: Glyph.check, size: 20, color: Theme.text)
            Text(text).bodyStyle()
            if let undo {
                Spacer(minLength: 8)
                Button { Haptics.tap(); undo() } label: {
                    Text("Undo").font(Fonts.body(16, .medium)).foregroundStyle(Theme.undo)
                        .padding(.horizontal, 12).frame(minHeight: 48).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.leading, 18).padding(.trailing, undo == nil ? 18 : 6).padding(.vertical, undo == nil ? 14 : 4)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.toast))
        .overlay(TopHighlight(shape: RoundedRectangle(cornerRadius: 22, style: .continuous), opacity: 0.15))
        .shadow(color: .black.opacity(0.27), radius: 15, y: 4)
        .padding(.horizontal, Theme.margin)
        .accessibilityElement(children: .combine)
        .accessibilityActions { if let undo { Button("Undo", action: undo) } }
    }
}

/// A short confirmation above the action button, with an optional Undo.
struct ToastItem: Equatable {
    let id = UUID()
    var text: String
    var undo: (() -> Void)? = nil
    static func == (a: ToastItem, b: ToastItem) -> Bool { a.id == b.id }
}

private struct ToastHost: ViewModifier {
    @Binding var item: ToastItem?
    var bottom: CGFloat
    @State private var hideTask: Task<Void, Never>?
    /// A sheet is open over this screen: the toast never floats over it (a tap meant for the sheet
    /// could land on Undo).
    @State private var sheetUp = false

    func body(content: Content) -> some View {
        content
            .onPreferenceChange(SheetOpenKey.self) { sheetUp = $0 }
            .overlay(alignment: .bottom) {
                if let item, !sheetUp {
                    Toast(text: item.text, undo: item.undo.map { undo -> () -> Void in { undo(); self.item = nil } })
                        .padding(.bottom, bottom)
                        .transition(.opacity.combined(with: .offset(y: 10)))
                        .allowsHitTesting(item.undo != nil)
                }
            }
            .animation(.easeOut(duration: 0.25), value: item)
            .preference(key: ToastShowingKey.self, value: item != nil)
            .animation(.easeOut(duration: 0.2), value: sheetUp)
            .onChange(of: item) { _, new in
                hideTask?.cancel()
                guard let new else { return }
                UIAccessibility.post(notification: .announcement, argument: new.text)
                hideTask = Task { @MainActor in
                    // VoiceOver needs longer to reach Undo.
                    let undoTime: UInt64 = UIAccessibility.isVoiceOverRunning ? 12_000_000_000 : 5_000_000_000
                    try? await Task.sleep(nanoseconds: new.undo == nil ? 2_200_000_000 : undoTime)
                    if !Task.isCancelled, self.item == new { self.item = nil }
                }
            }
    }
}

/// A toast is up; the onboarding hints wait for it, since they share its place.
struct ToastShowingKey: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

extension View {
    /// A full-screen layer reaches past the app's centred column to the screen's sides (iPhone Duo opened).
    func bleedSideways() -> some View { modifier(BleedSideways()) }

    /// `bottom`: above the action button and the wheel on routine pages; lower where neither is.
    func toast(_ item: Binding<ToastItem?>, bottom: CGFloat = 188) -> some View { modifier(ToastHost(item: item, bottom: bottom)) }
    func topFade() -> some View { modifier(TopFade()) }
}

/// How far beyond the app's column the screen reaches on each side; 0 on a phone.
extension EnvironmentValues {
    @Entry var columnBleed: CGFloat = 0
}

private struct BleedSideways: ViewModifier {
    @Environment(\.columnBleed) private var bleed
    func body(content: Content) -> some View { content.padding(.horizontal, -bleed) }
}
