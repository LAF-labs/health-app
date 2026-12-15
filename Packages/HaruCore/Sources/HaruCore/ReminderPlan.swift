import Foundation

/// Which notifications to schedule. Pure, so it is tested without the notification center.
public enum ReminderPlan {
    /// iOS keeps at most 64 pending requests per app; a few are left spare.
    public static let limit = 60

    /// One pending notification: a repeating time of day or weekday, or a single date.
    public struct Spec: Equatable, Sendable {
        public var identifier: String
        public var routine: RoutineID
        public var components: DateComponents
        public var repeats: Bool
    }

    /// Times repeat, so reminders keep coming however long the app stays closed.
    /// A routine not yet met today repeats daily: one request per time. A routine met today repeats
    /// on the other six weekdays, and today's weekday comes back as a single date one week out;
    /// the next sync (any app open or Apple Health delivery) puts the daily repeat back.
    /// If that is more than `limit` requests, a met routine gets single dates for as many coming
    /// days as fit instead. Unmet routines' daily reminders always come first.
    public static func plan(_ settings: AppSettings, met: Set<RoutineID>, now: Date, calendar cal: Calendar,
                            limit: Int = limit) -> [Spec] {
        // Sleep counts last night toward today, so "met today" says nothing about tonight: the evening
        // wind-down reminder always comes, however well the person slept last night.
        let met = met.subtracting([.sleep])
        let wanted = RoutineID.allCases.compactMap { id -> (RoutineID, [Int])? in
            let s = settings[id]
            guard s.isOn, s.remind else { return nil }
            let times = Array(Set(s.times)).sorted()
            return times.isEmpty ? nil : (id, times)
        }
        let todayWeekday = cal.component(.weekday, from: now)
        let today = cal.startOfDay(for: now)
        let unmetCount = wanted.filter { !met.contains($0.0) }.reduce(0) { $0 + $1.1.count }
        let metCount = wanted.filter { met.contains($0.0) }.reduce(0) { $0 + $1.1.count }
        let weekly = unmetCount + metCount * 7 <= limit
        // Fallback: single dates for the next `days` days, starting tomorrow.
        let days = metCount == 0 ? 0 : max(1, min(7, (limit - unmetCount) / metCount))

        // Unmet routines first: when not everything fits, a met routine's later dates are what is cut,
        // never an unmet routine's daily reminder.
        var unmet: [Spec] = []
        var out: [Spec] = []
        for (id, times) in wanted {
            for minutes in times {
                let hm = DateComponents(hour: minutes / 60, minute: minutes % 60)
                let base = "\(id.rawValue)-\(minutes)"
                if !met.contains(id) {
                    unmet.append(Spec(identifier: "\(base)-daily", routine: id, components: hm, repeats: true))
                } else if weekly {
                    for wd in 1...7 where wd != todayWeekday {
                        var c = hm; c.weekday = wd
                        out.append(Spec(identifier: "\(base)-w\(wd)", routine: id, components: c, repeats: true))
                    }
                    let next = cal.at(minutes: minutes, on: cal.adding(.day, 7, to: today))
                    out.append(Spec(identifier: "\(base)-once", routine: id,
                                    components: cal.dateComponents([.year, .month, .day, .hour, .minute], from: next), repeats: false))
                } else {
                    for offset in 1...days {
                        let fire = cal.at(minutes: minutes, on: cal.adding(.day, offset, to: today))
                        out.append(Spec(identifier: "\(base)-d\(offset)", routine: id,
                                        components: cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire), repeats: false))
                    }
                }
            }
        }
        return Array((unmet + out).prefix(limit))
    }
}
