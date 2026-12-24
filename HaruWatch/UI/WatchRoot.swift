import SwiftUI
import HaruCore
import WatchKit

extension Theme {
    /// The watch's one margin, on the sides and below. A tenth of the screen, because the bigger the watch
    /// the rounder its corners: whatever stands in a corner has to clear the curve.
    @MainActor static let watchMargin = (WKInterfaceDevice.current().screenBounds.width * 0.1).rounded()
}

/// The dark ground with the routine's glow.
struct PageBackground: View {
    var id: RoutineID

    var body: some View {
        ZStack {
            Theme.bg
            RadialGradient(colors: [id.bloom, .clear], center: UnitPoint(x: 0.5, y: 0.4), startRadius: 0, endRadius: 170)
        }
    }
}

/// One page per routine, turned with the Digital Crown: the iPhone's wheel, on the wrist.
struct WatchRoot: View {
    @Environment(WatchStore.self) private var store
    @State private var page: RoutineID = .water

    var body: some View {
        let pages = store.pages
        TabView(selection: $page) {
            ForEach(pages) { id in
                RoutinePage(id: id, current: page == id)
                    .containerBackground(for: .tabView) { PageBackground(id: id) }
                    .tag(id)
            }
        }
        .tabViewStyle(.verticalPage)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        // Words are looked up while drawing: a new language draws every page again, on the same page.
        .id(store.memory.phone?.language)
        .onOpenURL { url in
            if let id = url.host().flatMap(RoutineID.init(rawValue:)), pages.contains(id) { page = id }
        }
        .onChange(of: pages) { _, now in if !now.contains(page), let first = now.first { page = first } }
        .onAppear {
            #if DEBUG
            // `-screen walk` opens that page, for screenshots.
            if let raw = UserDefaults.standard.string(forKey: "screen"), let id = RoutineID(rawValue: raw) { page = id }
            #endif
            if !pages.contains(page), let first = pages.first { page = first }
        }
    }
}

/// The routine's visual, and under it the number on the left and the one action on the right.
struct RoutinePage: View {
    var id: RoutineID
    var current: Bool
    @Environment(WatchStore.self) private var store
    @Environment(\.isLuminanceReduced) private var dimmed
    @Environment(\.scenePhase) private var phase
    @State private var pulse = 0
    @State private var choosing = false

    private var visible: Bool { current && !choosing && !dimmed && phase == .active }

    var body: some View {
        let day = store.day
        if id == .routine {
            HabitsPage(day: day)
        } else {
            VStack(spacing: 6) {
                hero(day).frame(maxWidth: .infinity, maxHeight: .infinity)
                HStack(alignment: .bottom, spacing: 6) {
                    PageNumber(id: id, day: day).frame(maxWidth: .infinity, alignment: .leading)
                    action(day)
                }
            }
            .padding(.horizontal, Theme.watchMargin)
            .padding(.bottom, Theme.watchMargin)
            .ignoresSafeArea(edges: .bottom)
        }
    }

    @ViewBuilder
    private func hero(_ day: DayState) -> some View {
        let progress = day.value(id) / max(0.0001, day.settings.goal(id))
        switch id {
        case .water: WatchDroplet(fill: min(1, progress), visible: visible)
        case .sleep: WatchMoon(phase: min(1, progress)).accessibilityHidden(true)
        case .walk: Footprints(lit: progress * 8)
        case .run: RouteView(progress: progress)
        case .workout: WatchHeart(fill: min(1, progress), visible: visible, pulse: pulse)
        case .routine: EmptyView()
        }
    }

    @ViewBuilder
    private func action(_ day: DayState) -> some View {
        switch id {
        case .water:
            LightButton(icon: Glyph.plus, label: L("Add water")) {
                // The finger that held the button to open the sheet lifts only now: that is not a tap.
                if !choosing { addWater(WatchStore.glass) }
            }
            .simultaneousGesture(LongPressGesture(minimumDuration: 0.35).onEnded { _ in choose() })
            .accessibilityAction(named: L("Choose amount")) { choose() }
            .sheet(isPresented: $choosing) { AmountSheet(add: addWater) }
            #if DEBUG
            // `-screen water-amount` opens the sheet, for screenshots.
            .onAppear { if UserDefaults.standard.string(forKey: "screen") == "water-amount" { choosing = true } }
            #endif
        case .workout:
            LightButton(icon: Glyph.plus, label: L("Log \(day.settings.workoutAmount) min")) {
                pulse += 1
                if store.addWorkout() { Haptics.goal() } else { Haptics.success() }
            }
        default: EmptyView()
        }
    }

    private func choose() {
        Haptics.tap()
        choosing = true
    }

    private func addWater(_ ml: Int) {
        if store.addWater(ml) { Haptics.goal() } else { Haptics.success() }
    }
}

/// The hero number with its line; for a few seconds after a log the line is the way back.
private struct PageNumber: View {
    var id: RoutineID
    var day: DayState
    @Environment(WatchStore.self) private var store

    private var undoable: Bool {
        switch (id, store.undoable?.kind) {
        case (.water, .water), (.workout, .workout): true
        default: false
        }
    }

    var body: some View {
        let words = WidgetWords.words(id, day)
        VStack(alignment: .leading, spacing: 0) {
            WatchNumber(name: L(String.LocalizationValue(id.label)), parts: words.parts)
                .contentTransition(.numericText())
                .animation(.snappy, value: day.value(id))
            ZStack(alignment: .leading) {
                // Holds the line's full height, so the number stays put when a shrunken line gives way to Undo.
                Text(verbatim: " ").accessibilityHidden(true)
                // Beside the + of a small watch there is no room for every language's words.
                ViewThatFits(in: .horizontal) {
                    Text(detail(words.detail))
                    Text(short ?? detail(words.detail)).minimumScaleFactor(0.6)
                }
                .foregroundStyle(Theme.muted).opacity(undoable ? 0 : 1)
                if undoable {
                    Button {
                        Haptics.undo()
                        store.undo()
                    } label: {
                        Text(L("Undo")).foregroundStyle(Theme.undo)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    // A full-size target that takes no extra room.
                    .padding(.vertical, -16)
                }
            }
            .font(Fonts.body(13)).tracking(-0.2).monospacedDigit()
            .lineLimit(1).minimumScaleFactor(0.7)
            .animation(.easeOut(duration: 0.2), value: undoable)
        }
        .accessibilityElement(children: .contain)
    }

    /// The line in numbers alone, for the pages that share it with a button.
    private var short: String? {
        let goal = Format.int(day.settings.goal(id))
        return switch id {
        case .water: "\(Format.int(day.value(id))) / \(goal) ml"
        case .workout: "\(Format.int(day.value(id))) / \(goal) \(L("min"))"
        default: nil
        }
    }

    /// A run is its distance, time and pace; everything else counts toward its goal.
    private func detail(_ ofGoal: String) -> String {
        guard id == .run, day.runKm > 0 else { return ofGoal }
        return "\(Format.duration(day.runSeconds)) · \(Format.pace(day.runSeconds, day.runKm))"
    }
}

/// Large digits with small muted units, as on the iPhone.
struct WatchNumber: View {
    /// Spoken first, since the page shows no name.
    var name: String
    var parts: [WidgetSnapshot.Part]
    var size: CGFloat = 40

    var body: some View {
        // One text, so it shrinks as a whole where it does not fit: in pieces, the digits were cut off.
        parts.enumerated().reduce(Text("")) { line, p in
            let last = p.offset == parts.count - 1
            return line + (p.element.small
                // Thin spaces: the unit sits close to its number.
                ? Text("\u{2009}\(p.element.text)\(last ? "" : "\u{2009}\u{2009}")")
                    .font(Fonts.body(16, .medium)).foregroundColor(Theme.muted)
                : Text(p.element.text).font(Fonts.display(size)).tracking(-size * 0.045).foregroundColor(Theme.text))
        }
        .monospacedDigit()
        .lineLimit(1).minimumScaleFactor(0.5)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(Format.spoken(parts.map(\.text).joined(separator: " ")))")
    }
}

/// The app's one light button.
struct LightButton: View {
    var icon: String
    var label: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().fill(Theme.primary)
                Icon(d: icon, size: 24, color: Theme.inkOnLight, width: 2.2)
            }
            .frame(width: 48, height: 48)
            .contentShape(Circle())
        }
        .buttonStyle(WatchPress())
        .handGestureShortcutIfAvailable()
        .accessibilityLabel(label)
    }
}

struct WatchPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

private extension View {
    /// Double tap (two fingers together) presses the page's one button.
    @ViewBuilder func handGestureShortcutIfAvailable() -> some View {
        if #available(watchOS 11.0, *) { handGestureShortcut(.primaryAction) } else { self }
    }
}

/// The day's habits, each checked off with a tap.
private struct HabitsPage: View {
    var day: DayState
    @Environment(WatchStore.self) private var store

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // First, so the day's count is never cut off by the bottom of a small watch.
                PageNumber(id: .routine, day: day).padding(.bottom, 8)
                ForEach(day.settings.habits) { habit in row(habit) }
            }
            .padding(.horizontal, Theme.watchMargin)
            .padding(.bottom, Theme.watchMargin)
        }
    }

    private func row(_ habit: Habit) -> some View {
        let on = day.log.habitsDone.contains(habit.id)
        return Button {
            let last = withAnimation(.timingCurve(0.3, 1.6, 0.4, 1, duration: 0.35)) { store.toggle(habit) }
            if last { Haptics.goal() } else if on { Haptics.undo() } else { Haptics.success() }
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    Circle().fill(on ? Theme.checkFill : .clear)
                        .shadow(color: on ? Theme.checkGlow : .clear, radius: 4)
                    if !on { Circle().strokeBorder(Theme.checkRing, lineWidth: 1.5) }
                    Icon(d: Glyph.checkBold, size: 16, color: Theme.inkOnLight, width: 2.4).opacity(on ? 1 : 0)
                }
                .frame(width: 26, height: 26)
                .scaleEffect(on ? 1 : 0.86)
                Text(habit.displayName).font(Fonts.body(16)).tracking(-0.3)
                    .foregroundStyle(on ? Theme.text : Theme.soft)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(habit.displayName)
        .accessibilityValue(on ? L("Done") : L("Not done"))
        .accessibilityAddTraits(.isToggle)
    }
}
