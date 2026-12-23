import AppIntents
import SwiftUI
import WidgetKit
import HaruCore

// MARK: - Configuration

enum RoutineChoice: String, AppEnum {
    case water, sleep, walk, run, workout, routine

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Routine"
    static let caseDisplayRepresentations: [RoutineChoice: DisplayRepresentation] = [
        .water: "Water", .sleep: "Sleep", .walk: "Walking", .run: "Running", .workout: "Workout", .routine: "Routine",
    ]

    var id: RoutineID { RoutineID(rawValue: rawValue) ?? .water }
}

struct RoutineWidgetIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Routine"
    static let description = IntentDescription("One routine, with its progress.")

    @Parameter(title: "Routine", default: .water)
    var routine: RoutineChoice
}

#if os(iOS)
/// One glass from the home screen, without opening the app. The app takes it in (and passes it to
/// Apple Health) the next time it comes to the front; the widget counts it right away.
struct AddWaterIntent: AppIntent {
    static let title: LocalizedStringResource = "Add water"
    static let isDiscoverable = false

    @Parameter(title: "Amount", default: 250)
    var ml: Int

    init() {}
    init(ml: Int) { self.ml = ml }

    func perform() async throws -> some IntentResult {
        if let shared = UserDefaults(suiteName: WidgetShare.appGroup) {
            try WidgetShare.addPending(PendingWater(ml: ml, date: .now), to: shared)
        }
        return .result()
    }
}
#endif

// MARK: - Timeline

struct RoutineEntry: TimelineEntry {
    var date: Date
    var display: RoutineDisplay
    var waterStep: Int
}

struct RoutineProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> RoutineEntry {
        RoutineEntry(date: .now, display: WidgetData.sample(.water), waterStep: 250)
    }

    func snapshot(for configuration: RoutineWidgetIntent, in context: Context) async -> RoutineEntry {
        let id = configuration.routine.id, snap = WidgetData.snapshot
        guard snap != nil || !context.isPreview else { return RoutineEntry(date: .now, display: WidgetData.sample(id), waterStep: 250) }
        return entry(id, at: .now, snap)
    }

    func timeline(for configuration: RoutineWidgetIntent, in context: Context) async -> Timeline<RoutineEntry> {
        let now = Date.now, midnight = WidgetData.nextMidnight(after: now), snap = WidgetData.snapshot
        let id = configuration.routine.id
        return Timeline(entries: [entry(id, at: now, snap), entry(id, at: midnight, snap)], policy: .after(midnight))
    }

    #if os(watchOS)
    /// The watch face offers each routine ready made, since there is nowhere to configure one there.
    func recommendations() -> [AppIntentRecommendation<RoutineWidgetIntent>] {
        RoutineChoice.allCases.map { choice in
            let intent = RoutineWidgetIntent()
            intent.routine = choice
            return AppIntentRecommendation(intent: intent, description: WidgetData.label(choice.id))
        }
    }
    #endif

    private func entry(_ id: RoutineID, at date: Date, _ snap: WidgetSnapshot?) -> RoutineEntry {
        RoutineEntry(date: date, display: WidgetData.display(id, at: date, in: snap), waterStep: snap?.waterStepML ?? 250)
    }
}

// MARK: - Widget

struct RoutineWidget: Widget {
    #if os(watchOS)
    private static let families: [WidgetFamily] = [.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline]
    #else
    private static let families: [WidgetFamily] = [.systemSmall, .accessoryCircular, .accessoryRectangular, .accessoryInline]
    #endif

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "routine", intent: RoutineWidgetIntent.self, provider: RoutineProvider()) { entry in
            RoutineWidgetView(entry: entry)
        }
        .configurationDisplayName("Routine")
        .description("One routine, with its progress.")
        .supportedFamilies(Self.families)
    }
}

struct RoutineWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    var entry: RoutineEntry
    private var d: RoutineDisplay { entry.display }

    var body: some View {
        content
            .widgetURL(URL(string: "haru://\(d.id.rawValue)"))
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryCircular: circular
        case .accessoryRectangular: rectangular
        case .accessoryInline: inline
        #if os(watchOS)
        default: corner
        #else
        default: small
        #endif
        }
    }

    /// A watch face shows the routine's own color; the lock screen tints everything itself.
    private var accent: Color {
        #if os(watchOS)
        d.id.hue
        #else
        .white
        #endif
    }

    #if os(watchOS)
    /// The corner of a face: the icon, with progress curved along the edge.
    private var corner: some View {
        Icon(d: d.id.icon, size: 26, color: accent, width: 2)
            .widgetAccentable()
            .widgetLabel {
                Gauge(value: max(0, min(1, d.progress))) { EmptyView() }
                    .gaugeStyle(.accessoryLinearCapacity)
                    .tint(accent)
            }
            .containerBackground(for: .widget) { Color.clear }
            .accessibilityLabel(Text(d.spoken))
    }
    #else
    private var small: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                RoutineRing(id: d.id, progress: d.progress, size: 42)
                Spacer(minLength: 0)
                if d.id == .water && d.on {
                    Button(intent: AddWaterIntent(ml: entry.waterStep)) {
                        plusButton.frame(width: 42, height: 42)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Add water"))
                }
            }
            Spacer(minLength: 0)
            WidgetNumber(parts: d.parts, size: 40)
            Text(d.detail)
                .font(Fonts.body(12))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.top, 1)
        }
        .haruBackground(d.id.bloom)
        .accessibilityElement(children: .contain)
    }

    /// The light button of the app; on tinted and clear home screens, an outline the system can tint.
    @ViewBuilder private var plusButton: some View {
        if renderingMode == .fullColor {
            ZStack {
                Circle().fill(Theme.primary)
                Icon(d: Glyph.plus, size: 20, color: Theme.inkOnLight, width: 2.2)
            }
        } else {
            ZStack {
                Circle().stroke(Color.white.opacity(0.45), lineWidth: 1.5)
                Icon(d: Glyph.plus, size: 20, color: .white, width: 2.2)
            }
            .widgetAccentable()
        }
    }
    #endif

    private var circular: some View {
        Gauge(value: max(0, min(1, d.progress))) {
            EmptyView()
        } currentValueLabel: {
            Icon(d: d.id.icon, size: 22, color: accent, width: 2)
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .tint(accent)
        .widgetAccentable()
        .containerBackground(for: .widget) { AccessoryWidgetBackground() }
        .accessibilityLabel(Text(d.spoken))
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 5) {
                Icon(d: d.id.icon, size: 14, color: accent, width: 2).widgetAccentable()
                Text(d.label).font(.system(size: 13, weight: .semibold)).widgetAccentable()
            }
            parts(size: 24)
            Gauge(value: max(0, min(1, d.progress))) { EmptyView() }
                .gaugeStyle(.accessoryLinearCapacity)
                .tint(accent)
                .widgetAccentable()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .containerBackground(for: .widget) { Color.clear }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(d.spoken))
    }

    private var inline: some View {
        // "7h 05m", but "5.2 km".
        let number = d.id == .sleep
            ? d.parts.map { $0.small ? $0.text + " " : $0.text }.joined().trimmingCharacters(in: .whitespaces)
            : d.parts.map(\.text).joined(separator: " ")
        return Text("\(d.label) \(number)")
            .containerBackground(for: .widget) { Color.clear }
    }

    /// Lock screen numbers use the system font: tinted, small and in every script.
    private func parts(size: CGFloat) -> some View {
        d.parts.reduce(Text("")) { text, p in
            text + Text(WidgetNumber.spaced(p, last: p == d.parts.last))
                .font(.system(size: p.small ? size * 0.5 : size, weight: p.small ? .medium : .light, design: .rounded))
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }
}
