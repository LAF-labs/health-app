import Foundation

/// How sleep samples become one night per day.
public enum SleepMath {
    /// A night belongs to the day it ends on, counted from 6 PM the evening before to 6 PM.
    public static func nightDay(endingAt end: Date, calendar cal: Calendar) -> Day {
        Day(cal.startOfDay(for: end.addingTimeInterval(6 * 3600)), in: cal.timeZone)
    }

    /// The 6 PM to 6 PM window a night ending around `date` is counted in.
    public static func nightBounds(endingAround date: Date, calendar cal: Calendar) -> (start: Date, end: Date) {
        let day = cal.startOfDay(for: date.addingTimeInterval(6 * 3600))
        return (day.addingTimeInterval(-6 * 3600), day.addingTimeInterval(18 * 3600))
    }

    /// Union of intervals, sorted, so phone and watch samples of the same sleep never double count.
    /// Intervals that end before they start are ignored.
    public static func union(_ intervals: [(start: Date, end: Date)]) -> [(start: Date, end: Date)] {
        let sorted = intervals.filter { $0.end >= $0.start }.sorted { $0.start < $1.start }
        var merged: [(start: Date, end: Date)] = []
        for iv in sorted {
            if let last = merged.last, iv.start <= last.end {
                merged[merged.count - 1].end = max(last.end, iv.end)
            } else {
                merged.append(iv)
            }
        }
        return merged
    }

    /// Wakes shorter than this stay inside one sleep; a longer gap starts a separate one (a nap).
    public static let sessionGap: TimeInterval = 90 * 60

    /// One night from its samples: the main sleep's window from first sleep to last wake, and its
    /// minutes asleep. Sleep separated from it by more than `sessionGap` (an afternoon nap, a doze
    /// on the evening sofa) is a different sleep and does not stretch the night or add to it.
    public static func night(_ intervals: [(start: Date, end: Date)]) -> (window: SleepWindow, minutes: Double)? {
        let merged = union(intervals)
        guard !merged.isEmpty else { return nil }
        var sessions: [[(start: Date, end: Date)]] = []
        for iv in merged {
            if let last = sessions.last?.last, iv.start.timeIntervalSince(last.end) <= sessionGap {
                sessions[sessions.count - 1].append(iv)
            } else {
                sessions.append([iv])
            }
        }
        func asleep(_ s: [(start: Date, end: Date)]) -> Double { s.reduce(0.0) { $0 + $1.end.timeIntervalSince($1.start) / 60 } }
        guard let main = sessions.max(by: { asleep($0) < asleep($1) }), let first = main.first, let last = main.last else { return nil }
        return (SleepWindow(start: first.start, end: last.end), asleep(main))
    }

    /// Asleep intervals grouped into nights. A night with no asleep samples at all falls back to its
    /// in-bed samples: an iPhone without a watch often records only "in bed" from the sleep schedule.
    public static func nights(asleep: [(start: Date, end: Date)], inBed: [(start: Date, end: Date)],
                              calendar cal: Calendar) -> [Day: (window: SleepWindow, minutes: Double)] {
        var buckets: [Day: [(start: Date, end: Date)]] = [:]
        var bedBuckets: [Day: [(start: Date, end: Date)]] = [:]
        for s in asleep { buckets[nightDay(endingAt: s.end, calendar: cal), default: []].append(s) }
        for s in inBed { bedBuckets[nightDay(endingAt: s.end, calendar: cal), default: []].append(s) }
        for (day, list) in bedBuckets where buckets[day] == nil { buckets[day] = list }
        var out: [Day: (window: SleepWindow, minutes: Double)] = [:]
        for (day, list) in buckets { out[day] = night(list) }
        return out
    }
}
