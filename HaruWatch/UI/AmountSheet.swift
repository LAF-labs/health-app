import SwiftUI
import HaruCore

/// How much to drink, turned with the Digital Crown. It comes up when the + of the water page is held.
struct AmountSheet: View {
    var add: (Int) -> Void
    @State private var turned = Double(WatchStore.glass)
    /// A second tap while the sheet glides away must not log again.
    @State private var added = false
    @FocusState private var crown: Bool
    @Environment(\.dismiss) private var dismiss

    private static let step = 50, range = 50...1000

    private var ml: Int { Int((turned / Double(Self.step)).rounded()) * Self.step }

    var body: some View {
        VStack(spacing: 0) {
            WatchNumber(name: L("Water"), parts: [.init(Format.int(Double(ml))), .init("ml", small: true)], size: 54)
                .contentTransition(.numericText(value: Double(ml)))
                .animation(.snappy(duration: 0.2), value: ml)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .focusable()
                .focusEffectDisabled()
                .focused($crown)
                .digitalCrownRotation($turned, from: Double(Self.range.lowerBound), through: Double(Self.range.upperBound), by: Double(Self.step),
                                      sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
                .digitalCrownAccessory(.hidden)
            HStack(spacing: 0) {
                nudge(Glyph.minus, L("Less \(L("Water"))"), -Self.step)
                Spacer(minLength: 0)
                LightButton(icon: Glyph.checkBold, label: L("Add water")) {
                    guard !added else { return }
                    added = true
                    add(ml)
                    dismiss()
                }
                Spacer(minLength: 0)
                nudge(Glyph.plusSmall, L("More \(L("Water"))"), Self.step)
            }
        }
        .padding(.horizontal, Theme.watchMargin)
        .padding(.bottom, Theme.watchMargin)
        .ignoresSafeArea(edges: .bottom)
        .background { PageBackground(id: .water).ignoresSafeArea() }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .onAppear { crown = true }
    }

    private func nudge(_ icon: String, _ label: String, _ by: Int) -> some View {
        Button {
            let next = min(Self.range.upperBound, max(Self.range.lowerBound, ml + by))
            guard next != ml else { return }
            turned = Double(next)
            Haptics.tap()
        } label: {
            Icon(d: icon, size: 24, color: Theme.soft, width: 2)
                .frame(width: 40, height: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(WatchPress())
        .accessibilityLabel(label)
    }
}
