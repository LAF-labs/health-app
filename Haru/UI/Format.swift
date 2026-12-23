import Foundation

/// Localized text for String-typed UI. `Text("literal")` localizes itself; strings built in code go through here.
/// Looks up the app's chosen language (Settings → Language), not only the iPhone's.
func L(_ key: String.LocalizationValue) -> String { String(localized: key, table: Lang.table, bundle: Lang.bundle, locale: Lang.locale) }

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
