import SwiftUI
import WidgetKit
import HaruCore

@main
struct HaruWidgets: WidgetBundle {
    init() { Fonts.register() }

    var body: some Widget {
        RoutineWidget()
        TodayWidget()
    }
}

// MARK: - What a widget shows at one moment

/// One routine as a widget draws it: the app's own words, or an empty day after midnight.
struct RoutineDisplay {
    var id: RoutineID
    var on: Bool
    var label: String
    var parts: [WidgetSnapshot.Part]
    var detail: String
    var progress: Double

    var spoken: String { "\(label), \(parts.map(\.text).joined(separator: " ")), \(detail)" }
}

/// Reads what the app last wrote, plus water tapped in on a widget since.
enum WidgetData {
    private static var shared: UserDefaults? { UserDefaults(suiteName: WidgetShare.appGroup) }

    static var snapshot: WidgetSnapshot? { shared.flatMap(WidgetShare.snapshot(in:)) }

    static func display(_ id: RoutineID, at date: Date, in snapshot: WidgetSnapshot?) -> RoutineDisplay {
        guard let snapshot, let item = snapshot.item(id) else { return empty(id) }
        let calendar = Calendar.current
        let sameDay = calendar.isDate(snapshot.dayStart, inSameDayAs: date)
        var d = RoutineDisplay(id: id, on: item.on, label: item.label,
                               parts: sameDay ? item.parts : item.emptyParts,
                               detail: item.detail, progress: sameDay ? item.progress : 0)
        if id == .water {
            let pending = shared.map(WidgetShare.pending(in:)) ?? []
            let ml = WidgetShare.waterML(snapshot, pending: pending, on: date, calendar: calendar)
            let goal = max(1, snapshot.waterGoalML)
            let number = NumberFormatter()
            number.numberStyle = .decimal
            number.locale = Locale(identifier: snapshot.localeID)
            d.parts = [.init("\(Int((Double(ml) / Double(goal) * 100).rounded()))"), .init("%", small: true)]
            d.progress = min(1, Double(ml) / Double(goal))
            d.detail = (number.string(from: NSNumber(value: ml)) ?? "\(ml)") + snapshot.waterOfGoal
        }
        return d
    }

    static func label(_ id: RoutineID) -> String { snapshot?.item(id)?.label ?? String(localized: String.LocalizationValue(id.label)) }

    /// Placed before the app has run: nothing logged yet, never the sample's numbers as if they were real.
    static func empty(_ id: RoutineID) -> RoutineDisplay {
        var d = sample(id)
        d.parts = switch id {
        case .water: [.init("0"), .init("%", small: true)]
        case .sleep: [.init("0"), .init("h", small: true), .init("00"), .init("m", small: true)]
        case .walk: [.init("0")]
        case .run: [.init("0.0"), .init("km", small: true)]
        case .workout: [.init("0"), .init("min", small: true)]
        case .routine: [.init("0")]
        }
        d.detail = ""
        d.progress = 0
        return d
    }

    /// Gallery previews before the app has run: a believable morning.
    static func sample(_ id: RoutineID) -> RoutineDisplay {
        let label = String(localized: String.LocalizationValue(id.label))
        switch id {
        case .water: return .init(id: id, on: true, label: label, parts: [.init("73"), .init("%", small: true)], detail: "1,450 / 2,000 ml", progress: 0.73)
        case .sleep: return .init(id: id, on: true, label: label, parts: [.init("7"), .init("h", small: true), .init("05"), .init("m", small: true)], detail: "7h 30m", progress: 0.94)
        case .walk: return .init(id: id, on: true, label: label, parts: [.init("5,240")], detail: "8,000", progress: 0.65)
        case .run: return .init(id: id, on: true, label: label, parts: [.init("3.2"), .init("km", small: true)], detail: "6 km", progress: 0.53)
        case .workout: return .init(id: id, on: true, label: label, parts: [.init("30"), .init("min", small: true)], detail: "45 min", progress: 0.67)
        case .routine: return .init(id: id, on: true, label: label, parts: [.init("2"), .init("/ 3", small: true)], detail: "", progress: 0.67)
        }
    }

    /// The next midnight, when every widget turns to an empty day.
    static func nextMidnight(after date: Date) -> Date {
        let cal = Calendar.current
        return cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: date)) ?? date.addingTimeInterval(86_400)
    }
}

// MARK: - Shared pieces

/// The hero number, large digits with small units, as on the routine screens.
struct WidgetNumber: View {
    var parts: [WidgetSnapshot.Part]
    var size: CGFloat

    var body: some View {
        parts.enumerated().reduce(Text("")) { text, p in
            text + Text(Self.spaced(p.element, last: p.offset == parts.count - 1))
                .font(p.element.small ? Fonts.body(max(11, size * 0.36), .medium) : Fonts.display(size, .light))
                .foregroundColor(p.element.small ? Theme.muted : Theme.text)
        }
        .tracking(-size * 0.03)
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }

    /// "73 %" and "5.2 km", but "7時間 05分": Latin units sit a space after the number, CJK units touch it.
    static func spaced(_ p: WidgetSnapshot.Part, last: Bool) -> String {
        guard p.small else { return p.text }
        let cjk = p.text.unicodeScalars.first.map { $0.value > 0x2E80 } ?? false
        return cjk ? p.text + (last ? "" : " ") : " " + p.text
    }
}

/// A routine's icon inside its progress ring.
struct RoutineRing: View {
    var id: RoutineID
    var progress: Double
    var size: CGFloat

    var body: some View {
        ZStack {
            Circle().stroke(Theme.ringTrack, lineWidth: size * 0.075)
            Circle().trim(from: 0, to: max(0.001, min(1, progress)))
                .stroke(id.hue, style: StrokeStyle(lineWidth: size * 0.075, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Icon(d: id.icon, size: size * 0.46, color: id.hue, width: 1.8)
        }
        .frame(width: size, height: size)
    }
}

extension View {
    /// The app's dark night background with the routine's soft bloom in one corner.
    func haruBackground(_ bloom: Color) -> some View {
        containerBackground(for: .widget) {
            ZStack {
                Theme.bg
                RadialGradient(colors: [bloom, .clear], center: .topLeading, startRadius: 0, endRadius: 220)
            }
        }
    }
}
