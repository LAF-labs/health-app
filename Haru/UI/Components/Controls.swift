import SwiftUI

// MARK: Buttons

/// Light pill ("Add water"). 56pt tall.
struct PrimaryButton<Label: View>: View {
    var action: () -> Void
    @ViewBuilder var label: () -> Label

    var body: some View {
        Button(action: { Haptics.tap(); action() }) {
            HStack(spacing: 10) { label() }
                .font(Fonts.body(16, .medium)).tracking(-0.35)
                .foregroundStyle(Theme.inkOnLight)
                .frame(maxWidth: .infinity).frame(height: 56)
                .background(Capsule().fill(Theme.primary))
                .overlay(Capsule().strokeBorder(Color.white, lineWidth: 1).mask(LinearGradient(colors: [.white, .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.08))))
                .shadow(color: Color(hex: 0x8BADFF).opacity(0.10), radius: 3.5, y: 2)
                .shadow(color: Color(hex: 0xA4BFFF).opacity(0.22), radius: 7, y: 10)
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
            shape.strokeBorder(Color(hex: 0xC5D4FF, alpha: 0x12), lineWidth: 1)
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
            // Water.html: button:active scale(.97), the light pill brightens (1.09); nothing dims.
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .brightness(configuration.isPressed ? 0.04 : 0)
            .animation(.easeOut(duration: 0.2), value: configuration.isPressed)
    }
}

// MARK: Switch

struct GlassSwitch: View {
    @Binding var isOn: Bool
    var label: String

    var body: some View {
        Button {
            let was = isOn
            withAnimation(.timingCurve(0.3, 1.35, 0.4, 1, duration: 0.35)) { isOn.toggle() }
            // A refused change (the last routine left on) stays silent.
            if isOn != was { Haptics.tap() } else { Haptics.soft(0.4) }
        } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule().fill(isOn ? Theme.switchOn : Color(hex: 0xA4B6DA, alpha: 0x25))
                    .overlay(Capsule().strokeBorder(Color(hex: 0xDCE7FF, alpha: 0x22), lineWidth: 1))
                Circle().fill(LinearGradient(colors: [.white, Color(hex: 0xD8E3FF)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .shadow(color: .black.opacity(0.27), radius: 2, y: 1)
                    .frame(width: 25, height: 25)
                    .padding(3)
            }
            .frame(width: 51, height: 31)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits(.isToggle)
    }
}

// MARK: Floating sheet

/// Bottom panel floating 10pt from the screen edges, 48pt corners, near-black,
/// 7% white ring with a top highlight (the gestalt-style sheet).
struct FloatingSheet<Content: View>: View {
    @Binding var isPresented: Bool
    var onCancel: (() -> Void)? = nil
    @ViewBuilder var content: () -> Content
    @GestureState private var drag: CGFloat = 0

    var body: some View {
        ZStack(alignment: .bottom) {
            if isPresented {
                Color(hex: 0x020409, alpha: 0xA6)
                    .background(.ultraThinMaterial.opacity(0.35))
                    .ignoresSafeArea()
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
                            .fill(RadialGradient(colors: [Color(hex: 0x182133, alpha: 0x80), .clear], center: .top, startRadius: 0, endRadius: 260))
                    }
                )
                .overlay(
                    ZStack {
                        RoundedRectangle(cornerRadius: 48, style: .continuous).strokeBorder(Color.white.opacity(0.07), lineWidth: 1)
                        TopHighlight(shape: RoundedRectangle(cornerRadius: 48, style: .continuous), opacity: 0.10)
                    }
                )
                .clipShape(RoundedRectangle(cornerRadius: 48, style: .continuous))
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
                .offset(y: max(0, drag))
                .gesture(DragGesture()
                    .updating($drag) { v, s, _ in s = v.translation.height }
                    .onEnded { v in if v.translation.height > 90 || v.predictedEndTranslation.height > 240 { dismiss() } })
                .transition(.move(edge: .bottom))
                .accessibilityElement(children: .contain)
                .accessibilityAddTraits(.isModal)
                .accessibilityAction(.escape) { dismiss() }
            }
        }
        .ignoresSafeArea(.container, edges: .bottom)
        .animation(.timingCurve(0.22, 0.9, 0.25, 1, duration: 0.42), value: isPresented)
        .preference(key: SheetOpenKey.self, value: isPresented)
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
            RoundButton(icon: Glyph.close, solid: true, label: "Close", haptic: false) { Haptics.soft(0.5); close() }
        }
    }
}

// MARK: Toast

struct Toast: View {
    var text: String
    var undo: (() -> Void)? = nil
    var body: some View {
        // Water.html: left/right 48, radius 22, #1c2c46ee + blur, padding 14/18, centred, icon 20, gap 9.
        // Undo sits inline in the same pill; its touch area grows invisibly so the pill keeps its 52pt.
        HStack(spacing: 9) {
            Icon(d: Glyph.check, size: 20, color: Theme.text)
            Text(text).bodyStyle().lineLimit(1).minimumScaleFactor(0.8)
            if let undo {
                Button { Haptics.tap(); undo() } label: {
                    Text("Undo").font(Fonts.body(16, .medium)).tracking(-0.3).foregroundStyle(Color(hex: 0xA9C4FF))
                        .padding(.leading, 6).padding(.trailing, 18).padding(.vertical, 14)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.trailing, -18).padding(.vertical, -14)
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous).fill(.ultraThinMaterial)
                RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color(hex: 0x1C2C46, alpha: 0xEE))
            }
        )
        .overlay(TopHighlight(shape: RoundedRectangle(cornerRadius: 22, style: .continuous), opacity: 0.15))
        .shadow(color: .black.opacity(0.27), radius: 15, y: 4)
        .padding(.horizontal, 48)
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
    @State private var hideTask: Task<Void, Never>?

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let item {
                    Toast(text: item.text, undo: item.undo.map { undo -> () -> Void in { undo(); self.item = nil } })
                        .padding(.bottom, 188)
                        .transition(.opacity.combined(with: .offset(y: 10)))
                        .allowsHitTesting(item.undo != nil)
                }
            }
            .animation(.easeOut(duration: 0.25), value: item)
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

extension View {
    func toast(_ item: Binding<ToastItem?>) -> some View { modifier(ToastHost(item: item)) }
}
