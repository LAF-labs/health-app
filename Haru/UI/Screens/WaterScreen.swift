import SwiftUI

struct WaterScreen: View {
    @Environment(AppStore.self) private var store
    @State private var sheet = false
    @State private var toast: ToastItem? = nil
    @State private var list = false

    private let presets: [(ml: Int, water: String, outline: String, line: String)] = [
        (150, "M14.1 25.7c5.5 2.6 14.6-2.6 19.8 0L32 40H16Z", "m12 10 4 30h16l4-30M12 10c4 2.5 20 2.5 24 0M12 10c4-2.5 20-2.5 24 0", "M14 25.7c5 2.3 14.5-2.3 20 0"),
        (250, "M14.1 21.8c6 2.5 14-2.5 19.8 0L32 41H16Z", "m12 7 4 34h16l4-34M12 7c4 2.5 20 2.5 24 0M12 7c4-2.5 20-2.5 24 0", "M14 21.8c6 2.5 14-2.5 20 0"),
        (350, "M15 26c6 2.5 12-2.5 18 0v13a3 3 0 0 1-3 3H18a3 3 0 0 1-3-3Z", "M20 10V6h8v4m-8 0c0 4-5 5-5 10v19a3 3 0 0 0 3 3h12a3 3 0 0 0 3-3V20c0-5-5-6-5-10ZM20 6h8", "M15 26c6 2.5 12-2.5 18 0"),
        (500, "M13 22.5c6 2.5 16-2.5 22 0V39a3 3 0 0 1-3 3H16a3 3 0 0 1-3-3Z", "M19 10V6h10v4m-10 0c0 5-6 6-6 11v18a3 3 0 0 0 3 3h16a3 3 0 0 0 3-3V21c0-5-6-6-6-11ZM19 6h10", "M13 22.5c6 2.5 16-2.5 22 0"),
        (750, "M12 26c6 2.5 18-2.5 24 0v12a4 4 0 0 1-4 4H16a4 4 0 0 1-4-4Z", "M18 11V6h12v5m-12 0c0 3-6 3-6 9v18a4 4 0 0 0 4 4h16a4 4 0 0 0 4-4V20c0-6-6-6-6-9ZM18 6h12", "M12 26c6 2.5 18-2.5 24 0"),
        (1000, "M12 21c6 2.5 18-2.5 24 0v17a4 4 0 0 1-4 4H16a4 4 0 0 1-4-4Z", "M18 11V6h12v5m-12 0c0 3-6 3-6 9v18a4 4 0 0 0 4 4h16a4 4 0 0 0 4-4V20c0-6-6-6-6-9ZM18 6h12", "M12 21c6 2.5 18-2.5 24 0"),
    ]

    var body: some View {
        let day = store.today
        let total = store.waterML(day), goal = store.settings.goals.waterML
        let count = store.log(day).water.count
        ZStack {
            PageLayout(
                bloom: RoutineID.water.bloom,
                statLeft: total >= goal ? "Goal reached" : "\(Format.int(Double(goal - total))) ml left",
                statRight: StatTrailing(icon: Glyph.clock, text: "\(count) drink\(count == 1 ? "" : "s")",
                                        action: count > 0 ? { list = true } : nil),
                hero: {
                    ZStack {
                        Ellipse().fill(Color(hex: 0x194CA6)).frame(width: 200, height: 170).blur(radius: 55).opacity(0.18).offset(y: 82)
                        WaterGlass(fill: Double(total) / Double(max(1, goal)))
                            .aspectRatio(1, contentMode: .fit)
                    }
                },
                number: { HeroNumber(parts: [("\(Int((Double(total) / Double(max(1, goal)) * 100).rounded()))", false), ("%", true)]) },
                sub: { subLine("", Format.int(Double(total)), " of \(Format.int(Double(goal))) ml") },
                action: {
                    PrimaryButton(action: { sheet = true }) {
                        Icon(d: Glyph.plus, size: 21, color: Theme.inkOnLight)
                        Text("Add water")
                    }
                })

            FloatingSheet(isPresented: $sheet) {
                VStack(alignment: .leading, spacing: 0) {
                    SheetTitle(title: "Add water") { sheet = false }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                        ForEach(presets, id: \.ml) { p in preset(p) }
                    }
                    .padding(.top, 32)
                    PrimaryButton(action: add) { Text("Add \(Format.liters(store.settings.waterAmount))") }
                        .padding(.top, 32)
                }
            }

            FloatingSheet(isPresented: $list) {
                VStack(alignment: .leading, spacing: 0) {
                    SheetTitle(title: "Today") { list = false }
                    drinks.padding(.top, 24)
                }
            }
        }
        .toast($toast)
        .onChange(of: count) { _, n in if n == 0 { list = false } }
    }

    /// Today's drinks, newest first, each removable: the fix for a wrong amount noticed later.
    private var drinks: some View {
        let entries = store.log(store.today).water.reversed()
        return ScrollView {
            VStack(spacing: 8) {
                ForEach(Array(entries)) { e in
                    HStack(spacing: 12) {
                        Text(Format.liters(e.ml)).bodyStyle().monospacedDigit()
                        Spacer(minLength: 8)
                        Text(Format.clock(e.date)).bodyStyle(Theme.muted).monospacedDigit()
                        RoundButton(icon: Glyph.close, size: 36, iconSize: 16, label: "Remove \(Format.liters(e.ml)) at \(Format.clock(e.date))") {
                            withAnimation(.easeOut(duration: 0.2)) { store.removeWater(e) }
                        }
                    }
                    .padding(.leading, 18).padding(.trailing, 10)
                    .frame(height: 56)
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.glass))
                    .transition(.opacity)
                }
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: min(344, CGFloat(entries.count) * 64 - 8))
    }

    private func preset(_ p: (ml: Int, water: String, outline: String, line: String)) -> some View {
        let sel = p.ml == store.settings.waterAmount
        return Button {
            store.settings.waterAmount = p.ml
            Haptics.tick()
        } label: {
            VStack(spacing: 8) {
                ZStack {
                    SVGPath(data: p.water, viewBox: 48).fill(sel ? Color(hex: 0x95C5FF, alpha: 0x69) : Color(hex: 0x8BB1FF, alpha: 0x33))
                    SVGPath(data: p.outline, viewBox: 48).stroke(Color(hex: 0xDCE8FF), style: StrokeStyle(lineWidth: 1.25 * 42 / 48, lineCap: .round, lineJoin: .round))
                    SVGPath(data: p.line, viewBox: 48).stroke(sel ? Color(hex: 0xE5F3FF) : Color(hex: 0xD6E6FF, alpha: 0x96), style: StrokeStyle(lineWidth: 42 / 48, lineCap: .round))
                }
                .frame(width: 42, height: 42)
                Text(Format.liters(p.ml)).bodyStyle()
            }
            .frame(maxWidth: .infinity).frame(height: 112)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous).fill(sel ? Color(hex: 0x151C2B) : Theme.tile)
                    .overlay(sel ? RadialGradient(colors: [Color(hex: 0x7FA8FF, alpha: 0x30), .clear], center: UnitPoint(x: 0.5, y: 0.38), startRadius: 0, endRadius: 60) : nil)
                    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            )
            .overlay(
                ZStack {
                    if sel { RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Color(hex: 0x7FA8FF, alpha: 0x3D), lineWidth: 1) }
                    TopHighlight(shape: RoundedRectangle(cornerRadius: 28, style: .continuous), opacity: sel ? 0.09 : 0.045)
                }
            )
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(Format.liters(p.ml))
        .accessibilityAddTraits(sel ? .isSelected : [])
    }

    private func add() {
        let amount = store.settings.waterAmount
        let goal = store.settings.goals.waterML
        let before = store.waterML(store.today)
        let entry = store.addWater(amount)
        sheet = false
        let reached = before < goal && before + amount >= goal
        if reached { Haptics.goal() } else { Haptics.success() }
        toast = ToastItem(text: reached ? "Daily goal reached" : "\(Format.liters(amount)) added") { [store] in
            store.removeWater(entry)
        }
    }
}
