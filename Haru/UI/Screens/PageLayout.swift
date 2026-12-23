import SwiftUI

/// The shared layout of every routine screen, matching the canvas:
/// hero visual → big number → "of goal" line → stat row → one action, above the wheel.
struct PageLayout<Hero: View, Number: View, Sub: View, Action: View>: View {
    var bloom: Color
    var statLeft: String
    var statRight: StatTrailing?
    @ViewBuilder var hero: () -> Hero
    @ViewBuilder var number: () -> Number
    @ViewBuilder var sub: () -> Sub
    @ViewBuilder var action: () -> Action

    private var statRow: some View {
        HStack {
            Text(statLeft).bodyStyle(Theme.muted).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.75)
            Spacer(minLength: 12)
            if let statRight {
                let label = HStack(spacing: 8) {
                    if let icon = statRight.icon { Icon(d: icon, size: 18, color: Theme.muted, width: 1.6) }
                    Text(statRight.text).bodyStyle(Theme.muted)
                        .lineLimit(1).minimumScaleFactor(0.75)
                }
                if let action = statRight.action {
                    Button { Haptics.tap(); action() } label: {
                        label.frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle())
                    .padding(.vertical, -10)
                } else {
                    label
                }
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: 59)
            hero()
                .frame(maxWidth: .infinity, minHeight: 180, maxHeight: 340)
                .padding(.horizontal, Theme.margin)
                .layoutPriority(1)
            number()
                .frame(height: 88)
                .padding(.top, 4)
            sub()
                .bodyStyle(Theme.muted)
                .lineLimit(1).minimumScaleFactor(0.75)
                .frame(minHeight: 24)
                .padding(.top, 4)
            // At large text sizes the row falls back to the default size rather than truncating.
            ViewThatFits(in: .horizontal) {
                statRow
                statRow.dynamicTypeSize(...DynamicTypeSize.large)
            }
            .frame(minHeight: 24)
            .padding(.horizontal, Theme.statMargin)
            .padding(.top, 20)
            Spacer(minLength: 20)
            action()
                .frame(height: 56)
                .padding(.horizontal, Theme.margin)
            Color.clear.frame(height: Wheel.height + 18)
        }
        .background(alignment: .top) {
            GeometryReader { geo in
                RadialGradient(colors: [bloom, .clear], center: UnitPoint(x: 0.5, y: 0.36), startRadius: 0, endRadius: geo.size.width * 0.75)
                    // Drawn wider than the page so the glow fades out on its own beside a centred column
                    // (iPhone Duo opened) instead of ending at the column's edge.
                    .frame(width: geo.size.width * 3)
                    .frame(width: geo.size.width)
                    .scaleEffect(x: 1.8, y: 1, anchor: UnitPoint(x: 0.5, y: 0.36))
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
        }
    }
}

struct StatTrailing {
    var icon: String?
    var text: String
    /// Makes the trailing stat tappable, for example to open today's list.
    var action: (@MainActor () -> Void)? = nil
    static func health(_ text: String = L("Apple Health")) -> StatTrailing { StatTrailing(icon: Glyph.sync, text: text) }
    /// Apple Health has never sent this routine anything (access is probably off): the same quiet label,
    /// but a tap opens the Health app, where access is changed.
    static var healthLink: StatTrailing {
        StatTrailing(icon: Glyph.sync, text: L("Apple Health")) {
            if let url = Links.health { UIApplication.shared.open(url) }
        }
    }
}

/// "80 / 32" number with a small muted unit, like "6h 48m" or "5.2 km".
struct HeroNumber: View {
    var parts: [(String, Bool)]   // (text, isUnit)
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            ForEach(Array(parts.enumerated()), id: \.offset) { i, p in
                if p.1 {
                    Text(p.0).font(Fonts.display(32)).tracking(-1).foregroundStyle(Theme.muted)
                        .padding(.leading, 6).padding(.trailing, i < parts.count - 1 ? 14 : 0)
                } else {
                    Text(p.0).heroStyle().contentTransition(.numericText())
                }
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Format.spoken(parts.map(\.0).joined(separator: " ")))
    }
}

/// Muted line with one bright span: "1,450 of 2,000 ml".
func subLine(_ pre: String, _ bright: String, _ post: String) -> Text {
    Text(pre).foregroundColor(Theme.muted) + Text(bright).foregroundColor(Theme.text) + Text(post).foregroundColor(Theme.muted)
}

/// Today's hand-logged entries, newest first, each removable: the fix for a wrong entry noticed
/// after the Undo toast has gone. Shared by water and running.
struct EntryList<ID: Hashable>: View {
    struct Row: Identifiable { var id: ID; var title: String; var date: Date? }
    var rows: [Row]
    var remove: (ID) -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                ForEach(rows) { r in
                    HStack(spacing: 12) {
                        Text(r.title).bodyStyle().monospacedDigit()
                        Spacer(minLength: 8)
                        if let d = r.date { Text(Format.clock(d)).bodyStyle(Theme.muted).monospacedDigit() }
                        // A bare muted ×, like the quiet row icons in Water.html; the touch area is 44pt but invisible.
                        Button {
                            Haptics.tap()
                            withAnimation(.easeOut(duration: 0.2)) { remove(r.id) }
                        } label: {
                            Icon(d: Glyph.close, size: 18, color: Theme.muted, width: 1.6)
                                .frame(width: 44, height: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(PressStyle())
                        .padding(.trailing, -13)
                        .accessibilityLabel(L("Remove \(r.title)"))
                    }
                    .frame(minHeight: 56)
                    .transition(.opacity)
                }
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxHeight: min(344, CGFloat(rows.count) * 64 - 8))
    }
}
