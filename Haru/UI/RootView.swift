import SwiftUI
import HaruCore

struct RootView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    var health: HealthService?

    @State private var active: RoutineID = .water
    /// Follows the finger while a page swipe is under way and springs back by itself if the system
    /// takes the touch away (a notification, Control Center), so a page is never left half off screen.
    @GestureState(resetTransaction: Transaction(animation: Theme.ease)) private var dragX: CGFloat = 0
    @State private var calendar = false
    @State private var monthOffset = 0
    @State private var insights = false
    @State private var settings = false
    @State private var sheetOpen = false
    @State private var onboarding = Onboarding.needed
    /// The tour again, from Settings.
    @State private var replay = false

    var body: some View {
        let ids = store.enabledIDs
        let idx = max(0, ids.firstIndex(of: active) ?? 0)
        // Settings → Language: everything behind Settings is rebuilt in the new language.
        let lang = store.language.code
        // A full screen lies over the pages: they stay out of VoiceOver.
        let covered = settings || onboarding || replay
        GeometryReader { geo in
            // One phone-wide column, centred on wider screens (iPhone Duo opened).
            let W = min(geo.size.width, Theme.maxColumn)
            let side = (geo.size.width - W) / 2
            // The gap keeps a neighbouring page off screen: past the side margins and any side inset
            // (iPhone Duo's closed screen has its camera column on the right).
            let gap = geo.safeAreaInsets.leading + geo.safeAreaInsets.trailing + side * 2
            ZStack(alignment: .top) {
                Theme.bg.ignoresSafeArea()

                // Pages
                HStack(spacing: gap) {
                    ForEach(Array(ids.enumerated()), id: \.element) { i, id in
                        // Only the visible page and its neighbours are built; the live shaders on the
                        // others would otherwise keep rendering off screen.
                        Group {
                            if abs(i - idx) <= 1 {
                                RoutinePage(id: id).environment(\.pageActive, id == active && pagesVisible)
                                    // Off-screen neighbours stay out of VoiceOver.
                                    .accessibilityHidden(id != active)
                            } else {
                                Color.clear
                            }
                        }
                        .frame(width: W)
                            // Clip sideways only: a neighbour's bloom must not bleed in, but sheets and
                            // their scrims still reach under the status bar and home indicator.
                            // Each page's mask reaches its own side of the gap, to the screen's edge when settled.
                            .mask {
                                Rectangle().padding(.vertical, -2000)
                                    .padding(.leading, -(side + geo.safeAreaInsets.leading))
                                    .padding(.trailing, -(side + geo.safeAreaInsets.trailing))
                            }
                            .contentShape(Rectangle())
                            .simultaneousGesture(pageSwipe(W: W, ids: ids, idx: idx))
                    }
                }
                .frame(width: W, alignment: .leading)
                .id(lang)
                .offset(x: -CGFloat(idx) * (W + gap) + dragX)
                .opacity(calendar ? 0 : 1)
                .allowsHitTesting(!calendar)
                .accessibilityHidden(calendar || insights || covered)
                .onPreferenceChange(SheetOpenKey.self) { sheetOpen = $0 }

                // Month calendar
                if calendar {
                    CalendarScreen(monthOffset: $monthOffset)
                        .id(lang)
                        .transition(.opacity.combined(with: .scale(scale: 1.04)))
                        .accessibilityHidden(covered)
                        .onPreferenceChange(SheetOpenKey.self) { sheetOpen = $0 }
                }

                header
                    .id(lang)
                    .opacity(sheetOpen || insights ? 0.25 : 1)
                    .allowsHitTesting(!(sheetOpen || insights))
                    .accessibilityHidden(sheetOpen || insights || covered)

                // Wheel
                VStack {
                    Spacer()
                    Wheel(ids: ids, active: $active, onInsights: { id in active = id; insights = true })
                        .id(lang)
                        .padding(.horizontal, Theme.margin)
                }
                .opacity(sheetOpen || insights || calendar ? 0 : 1)
                .offset(y: calendar ? 150 : 0)
                .allowsHitTesting(!(sheetOpen || insights || calendar))
                .accessibilityHidden(sheetOpen || insights || calendar || covered)
                .animation(.timingCurve(0.3, 1.35, 0.4, 1, duration: 0.5), value: calendar)

                InsightsSheet(isPresented: $insights, active: $active)
                    .id(lang)
                    .accessibilityHidden(!insights || covered)

                if onboarding {
                    TourScreen(health: health, finish: finishOnboarding)
                        .transition(.opacity)
                        .zIndex(20)
                }

                if settings {
                    SettingsScreen(covered: replay, tour: { withAnimation(.easeInOut(duration: 0.5)) { replay = true } }, close: { withAnimation(Theme.ease) { settings = false } })
                        // Slides in from past the screen's edge, its backdrop included.
                        .transition(.offset(x: W + side * 2 + geo.safeAreaInsets.leading + geo.safeAreaInsets.trailing))
                        // No accessibilityHidden here: a false one would bring back the views Settings hides itself.
                        .zIndex(10)
                }

                if replay {
                    TourScreen(health: health, replay: true) {
                        withAnimation(.easeInOut(duration: 0.5)) { replay = false }
                    }
                    .transition(.opacity)
                    .zIndex(20)
                }
            }
            .animation(.timingCurve(0.22, 0.9, 0.25, 1, duration: 0.4), value: calendar)
            .animation(.easeOut(duration: 0.3), value: sheetOpen)
            .animation(Theme.ease, value: idx)
            .frame(width: W)
            .frame(maxWidth: .infinity)
            .environment(\.columnBleed, side + max(geo.safeAreaInsets.leading, geo.safeAreaInsets.trailing))
        }
        .background(Theme.bg.ignoresSafeArea())
        .environment(\.locale, Lang.locale)
        .preferredColorScheme(.dark)
        .statusBarHidden(false)
        .onChange(of: store.settings.enabledIDs, initial: true) { _, _ in
            // Also at launch: with Water turned off, the first page must not stay on Water.
            if !store.enabledIDs.contains(active) { active = store.enabledIDs.first ?? .water }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                store.reloadIfBlocked()
                store.refreshToday()
                health?.refreshSoon()
            } else if phase == .background {
                store.flush()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange).receive(on: RunLoop.main)) { _ in
            // Travel: "today" and every day key follow the new time zone.
            store.refreshToday()
            health?.refreshSoon(days: 7)
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
            // Midnight passed while the app was open.
            store.refreshToday()
            health?.refreshSoon()
        }
        #if DEBUG
        // `-screen sleep`, `-screen sleep-insights`, `-screen calendar` or `-screen settings` opens that view, for store screenshots.
        .task {
            if UserDefaults.standard.bool(forKey: "soak") {
                // `-soak YES`: page through every view (and the calendar and insights) until killed, for memory checks.
                var n = 0
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 700_000_000)
                    n += 1
                    if n % 15 == 0 { calendar.toggle(); continue }
                    if calendar { continue }
                    if n % 11 == 0 { insights.toggle(); continue }
                    if insights { insights = false; continue }
                    let ids = store.enabledIDs
                    active = ids[((ids.firstIndex(of: active) ?? 0) + 1) % ids.count]
                }
            }
            if UserDefaults.standard.bool(forKey: "tour") {
                // `-tour YES`: a glass of water, every view, walking insights, then the month; for the App Store preview video.
                func wait(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1e9)) }
                await wait(4)
                withAnimation(Theme.ease) { _ = store.addWater(store.settings.waterAmount) }
                await wait(3)
                for id in store.enabledIDs.dropFirst() {
                    withAnimation(Theme.ease) { active = id }
                    await wait(2.6)
                    if id == .walk {
                        withAnimation(Theme.ease) { insights = true }
                        await wait(3)
                        withAnimation(Theme.ease) { insights = false }
                        await wait(1)
                    }
                }
                withAnimation(Theme.ease) { calendar = true }
                return
            }
            guard let screen = UserDefaults.standard.string(forKey: "screen") else { return }
            if screen == "calendar" { calendar = true; return }
            if screen == "settings" { settings = true; return }
            let parts = screen.split(separator: "-")
            if let id = RoutineID(rawValue: String(parts.first ?? "")), store.settings.isOn(id) {
                active = id
                if parts.count > 1 { try? await Task.sleep(nanoseconds: 600_000_000); insights = true }
            }
        }
        #endif
        .onOpenURL { url in
            if let id = RoutineID(rawValue: url.host() ?? ""), store.settings.isOn(id) { active = id }
        }
        .onReceive(NotificationCenter.default.publisher(for: .openRoutine)) { n in
            if let id = n.object as? RoutineID, store.settings.isOn(id) { calendar = false; insights = false; active = id }
        }
    }

    private func finishOnboarding() {
        Onboarding.markDone()
        active = store.enabledIDs.first ?? .water
        withAnimation(.easeInOut(duration: 0.6)) { onboarding = false }
    }

    /// Pages are on screen and the app is in front: live visuals may animate.
    private var pagesVisible: Bool { scenePhase == .active && !calendar && !settings && !insights && !onboarding && !replay }

    private var header: some View {
        HStack {
            Button {
                Haptics.soft(0.6)
                if !calendar { monthOffset = 0 }
                calendar.toggle()
            } label: {
                HStack(spacing: 8) {
                    Text(calendar ? monthName : L("Today"))
                        .titleStyle()
                        .contentTransition(.opacity)
                    Icon(d: Glyph.chevronDown, size: 18, color: Theme.muted, width: 2)
                        .rotationEffect(.degrees(calendar ? 180 : 0))
                        .padding(.top, 4)
                }
                .frame(height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(calendar ? L("Back to today") : L("Show month calendar"))

            Spacer()

            RoundButton(icon: Glyph.sliders, label: L("Settings")) {
                withAnimation(Theme.ease) { settings = true }
            }
            .padding(.trailing, -4)
        }
        .padding(.horizontal, Theme.margin)
        .padding(.top, 15)
        .animation(Theme.ease, value: monthOffset)
    }

    private var monthName: String {
        let cal = Calendar.current
        let d = cal.monthStart(monthOffset, from: store.today)
        let m = d.formatted(.dateTime.month(.wide).locale(Format.locale))
        return m.prefix(1).uppercased(with: Format.locale) + m.dropFirst()
    }

    private func pageSwipe(W: CGFloat, ids: [RoutineID], idx: Int) -> some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .global)
            .updating($dragX) { v, state, _ in
                guard !calendar, !sheetOpen, !insights, !settings, abs(v.translation.width) > abs(v.translation.height) else { return }
                let edge = (v.translation.width > 0 && idx == 0) || (v.translation.width < 0 && idx == ids.count - 1)
                state = v.translation.width * (edge ? 0.3 : 1)
            }
            .onEnded { v in
                guard !calendar, !sheetOpen, !insights, !settings, abs(v.translation.width) > abs(v.translation.height) else { return }
                var next = idx
                let w = v.translation.width, p = v.predictedEndTranslation.width
                if w < -60 || p < -W / 2 { next = min(ids.count - 1, idx + 1) }
                else if w > 60 || p > W / 2 { next = max(0, idx - 1) }
                if next != idx { Haptics.tick() }
                withAnimation(Theme.ease) { active = ids[next] }
            }
    }
}

/// One routine's screen.
struct RoutinePage: View {
    let id: RoutineID
    var body: some View {
        switch id {
        case .water: WaterScreen()
        case .sleep: SleepScreen()
        case .walk: WalkScreen()
        case .run: RunScreen()
        case .workout: WorkoutScreen()
        case .routine: RoutineScreen()
        }
    }
}

extension Notification.Name {
    static let openRoutine = Notification.Name("openRoutine")
}

private struct PageActiveKey: EnvironmentKey { static let defaultValue = true }

extension EnvironmentValues {
    /// False while a page is off screen or covered, so its live visual can pause.
    var pageActive: Bool {
        get { self[PageActiveKey.self] }
        set { self[PageActiveKey.self] = newValue }
    }
}
