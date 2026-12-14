import SwiftUI
import WidgetKit
import HaruCore

struct TodayEntry: TimelineEntry {
    var date: Date
    var items: [RoutineDisplay]
    var locale: Locale
}

struct TodayProvider: TimelineProvider {
    func placeholder(in context: Context) -> TodayEntry {
        TodayEntry(date: .now, items: RoutineID.allCases.map(WidgetData.sample), locale: .current)
    }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (TodayEntry) -> Void) {
        completion(entry(at: .now, WidgetData.snapshot))
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<TodayEntry>) -> Void) {
        let now = Date.now, midnight = WidgetData.nextMidnight(after: now), snap = WidgetData.snapshot
        completion(Timeline(entries: [entry(at: now, snap), entry(at: midnight, snap)], policy: .after(midnight)))
    }

    private func entry(at date: Date, _ snap: WidgetSnapshot?) -> TodayEntry {
        let ids = snap.map { s in RoutineID.allCases.filter { s.item($0)?.on ?? false } } ?? RoutineID.allCases
        return TodayEntry(date: date,
                          items: (ids.isEmpty ? [.water] : ids).map { WidgetData.display($0, at: date, in: snap) },
                          locale: snap.map { Locale(identifier: $0.localeID) } ?? .current)
    }
}

/// Every routine that is on, each a ring with its number: the whole day at a glance.
struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "today", provider: TodayProvider()) { entry in
            TodayWidgetView(entry: entry)
        }
        .configurationDisplayName("Today")
        .description("Your day at a glance.")
        .supportedFamilies([.systemMedium])
    }
}

struct TodayWidgetView: View {
    var entry: TodayEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(entry.date, format: .dateTime.weekday(.wide).month(.wide).day().locale(entry.locale))
                .font(Fonts.body(13, .medium))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
            Spacer(minLength: 0)
            HStack(alignment: .top, spacing: 0) {
                ForEach(entry.items, id: \.id) { item in
                    Link(destination: URL(string: "haru://\(item.id.rawValue)") ?? URL(fileURLWithPath: "/")) {
                        VStack(spacing: 8) {
                            RoutineRing(id: item.id, progress: item.progress, size: entry.items.count > 4 ? 38 : 44)
                            WidgetNumber(parts: item.parts, size: 17)
                                .frame(maxWidth: .infinity)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .accessibilityLabel(Text(item.spoken))
                }
            }
            Spacer(minLength: 0)
        }
        .haruBackground(RoutineID.water.bloom)
        .environment(\.locale, entry.locale)
    }
}
