import Foundation

/// Small numbers shown in insights and the calendar.
public enum Stats {
    public static func mean(_ values: [Double]) -> Double {
        values.isEmpty ? 0 : values.reduce(0, +) / Double(values.count)
    }

    /// Days in a row the goal was met, counting back from `today` (or from yesterday while today is
    /// still open). Stops after ten years.
    public static func streak(today: Date, calendar cal: Calendar, isMet: (Date) -> Bool) -> Int {
        var d = today
        if !isMet(d) { d = cal.adding(.day, -1, to: d) }
        var n = 0
        while isMet(d) && n < 3650 { n += 1; d = cal.adding(.day, -1, to: d) }
        return n
    }

    /// Share of days met, from `first` to `last` day of month (inclusive); 0 for an empty range.
    public static func fraction(met: Int, of days: Int) -> Double {
        days > 0 ? min(1, Double(met) / Double(days)) : 0
    }

    /// "h:mm AM" for hours after midnight; negative hours are the evening before.
    public static func clockLabel(hoursFromMidnight: Double) -> String {
        let t = Int(((hoursFromMidnight + 24).truncatingRemainder(dividingBy: 24) * 60).rounded()) % 1440
        let h = t / 60 % 12 == 0 ? 12 : t / 60 % 12
        return "\(h):\(String(format: "%02d", t % 60)) \(t / 60 < 12 ? "AM" : "PM")"
    }
}
