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
    @Environment(\.touring) private var touring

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
            ZStack {
                number().opacity(touring == .hello ? 0 : 1)
                if touring == .hello {
                    Text(verbatim: "Haru").font(Fonts.display(80)).tracking(-4).foregroundStyle(Theme.text)
                        .rise(true, delay: 0.5)
                        .transition(.lift)
                }
            }
            .frame(height: 88)
            .padding(.top, 4)
            ZStack {
                sub().opacity(touring == .hello ? 0 : 1)
                if touring == .hello {
                    Text(L("Just today, lightly.")).rise(true, delay: 0.8).transition(.lift)
                }
            }
            .bodyStyle(Theme.muted)
            .lineLimit(1).minimumScaleFactor(0.75)
            .frame(minHeight: 24)
            .padding(.top, 4)
            // At large text sizes the row falls back to the default size rather than truncating.
            // On the tour the page shows only itself: the row and the action leave room for the tour's own.
            ViewThatFits(in: .horizontal) {
                statRow
                statRow.dynamicTypeSize(...DynamicTypeSize.large)
            }
            .opacity(touring == .no ? 1 : 0)
            .allowsHitTesting(touring == .no)
            .frame(minHeight: touring == .no ? 24 : 60)
            .padding(.horizontal, Theme.statMargin)
            .padding(.top, 20)
            Spacer(minLength: 20)
            action()
                .opacity(touring == .no ? 1 : 0)
                .allowsHitTesting(touring == .no)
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
                    .opacity(touring == .no ? 1 : 0)
            }
        }
    }
}

/// Localized text for String-typed UI. `Text("literal")` localizes itself; strings built in code go through here.
/// Looks up the app's chosen language (Settings → Language), not only the iPhone's.
func L(_ key: String.LocalizationValue) -> String { String(localized: key, table: Lang.table, bundle: Lang.bundle, locale: Lang.locale) }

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

enum Format {
    /// The language the app is showing, not the region: dates and numbers match the words.
    /// Follows Settings → Language.
    static var locale: Locale { Lang.locale }
    static var isKorean: Bool { Lang.code == "ko" }
    static var isEnglish: Bool { Lang.code == "en" }
    /// True where clocks read 23:58 rather than 11:58 PM.
    static var uses24Hour: Bool { (DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: locale) ?? "").contains("H") }
    // Rebuilt by `reset()` when the language changes; only touched on the main actor.
    nonisolated(unsafe) private static var intFormatter = makeInt()
    nonisolated(unsafe) private static var clockFormatter = makeClock()
    nonisolated(unsafe) private static var clockShortFormatter = makeClockShort()
    private static func makeInt() -> NumberFormatter {
        let f = NumberFormatter(); f.numberStyle = .decimal; f.maximumFractionDigits = 0
        f.locale = Format.locale; return f
    }
    private static func makeClock() -> DateFormatter {
        let f = DateFormatter(); f.locale = Format.locale; f.setLocalizedDateFormatFromTemplate("jmm"); return f
    }
    private static func makeClockShort() -> DateFormatter {
        let f = DateFormatter(); f.locale = Format.locale
        if uses24Hour { f.setLocalizedDateFormatFromTemplate("Hmm") } else { f.dateFormat = "h:mm" }
        return f
    }
    /// The language changed: numbers and times follow it.
    static func reset() {
        intFormatter = makeInt(); clockFormatter = makeClock(); clockShortFormatter = makeClockShort()
    }
    static func int(_ v: Double) -> String {
        intFormatter.string(from: NSNumber(value: v.rounded())) ?? "\(Int(v))"
    }
    static func hm(_ minutes: Double) -> String {
        let t = Int(minutes.rounded()); return L("\(t / 60)h \(String(format: "%02d", t % 60))m")
    }
    /// "7h 30m", or "7h" / "7 h" / "7시간" for a whole number of hours, with the spacing of the
    /// app's language (the part of "h 00m" before the zeros).
    static func wholeHours(_ minutes: Double) -> String {
        let full = hm(minutes), zeros = L("h 00m")
        guard full.hasSuffix(zeros), let head = zeros.components(separatedBy: "00").first else { return full }
        var unit = head
        while unit.last == " " { unit.removeLast() }
        return String(full.dropLast(zeros.count)) + unit
    }
    static func clock(_ d: Date, ampm: Bool = true) -> String {
        // Formatters follow the current time zone at call time.
        let f = ampm ? clockFormatter : clockShortFormatter
        f.timeZone = .current
        return f.string(from: d)
    }
    static func duration(_ s: Double) -> String {
        let v = Int(s.rounded())
        return v >= 3600 ? String(format: "%d:%02d:%02d", v / 3600, v % 3600 / 60, v % 60) : String(format: "%d:%02d", v / 60, v % 60)
    }
    static func pace(_ seconds: Double, _ km: Double) -> String {
        guard km > 0 else { return "–" }
        let p = Int((seconds / km).rounded())
        return "\(p / 60)’\(String(format: "%02d", p % 60))”"
    }
    /// How VoiceOver should say a display string: "7h 05m" → "7 hours 5 minutes", "6’25”" → "6 minutes 25 seconds",
    /// "73 %" → "73 percent". Plain text passes through.
    static func spoken(_ s: String) -> String {
        if isKorean { return s.replacingOccurrences(of: "–", with: "없음") }
        if !isEnglish { return s }
        var t = s
        let rules: [(String, String)] = [
            (#"(\d+)’(\d+)”"#, "$1 minutes $2 seconds"),
            (#"(\d+)\s*h\s+0?(\d+)\s*m\b"#, "$1 hours $2 minutes"),
            (#"(\d+)\s*h\b"#, "$1 hours"),
            (#"(\d+)\s*min\b"#, "$1 minutes"),
            (#"(\d+)\s*km\b"#, "$1 kilometers"),
            (#"(\d+)\s*ml\b"#, "$1 milliliters"),
            (#"(\d+)\s*L\b"#, "$1 liters"),
            (#"\s*%"#, " percent"),
            (#"–"#, "none"),
        ]
        for (p, w) in rules { t = t.replacingOccurrences(of: p, with: w, options: .regularExpression) }
        return t
    }
    static func km(_ v: Double) -> String { String(format: "%.1f", locale: locale, (v * 10).rounded() / 10) }
    /// "250 ml" below a litre, else "1.25 L" / "2 L" with up to two decimals, in the app's language.
    static func liters(_ ml: Int) -> String {
        ml >= 1000 ? "\(decimal(Double(ml) / 1000, digits: 2)) L" : "\(int(Double(ml))) ml"
    }
    /// A number with up to `digits` decimals and no trailing zeros: "6", "6.5", "6,5" in German.
    static func decimal(_ v: Double, digits: Int = 1) -> String {
        v.formatted(.number.precision(.fractionLength(0...digits)).locale(locale))
    }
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
