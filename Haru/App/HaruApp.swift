import SwiftUI
import HaruCore
import UserNotifications

@main
struct HaruApp: App {
    @MainActor private static var askQueued = false
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var store: AppStore
    @State private var health: HealthService
    @State private var watch: WatchLink
    @Environment(\.scenePhase) private var scenePhase

    init() {
        Fonts.register()
        let store = AppStore(inMemory: Launch.isolated, clock: Launch.clock)
        if Launch.demoData { DemoData.fill(store) }
        _store = State(initialValue: store)
        let health = HealthService(store: store)
        _health = State(initialValue: health)
        let watch = WatchLink(store: store)
        _watch = State(initialValue: watch)
        // Demo data stands in for Apple Health: keep refreshes and write-backs from replacing it.
        if Launch.isolated { store.healthService = nil }
        if !Launch.isolated {
            Diagnostics.shared.start()
            // Before the scene: a background launch by Apple Health must find its observers in place.
            health.resumeObservers()
            watch.start()
            let resync = { [weak store, weak watch] in
                guard let store else { return }
                Reminders.sync(store)
                WidgetBridge.publish(store)
                watch?.publish()
            }
            store.onSettingsChange = resync
            store.onDataChange = resync
            // Not on top of the log itself: the glass fills and the Undo toast plays out first
            // (5 s, or 12 s with VoiceOver), then the notification prompt may come.
            store.onHandLog = {
                // A tap on the watch logs while the iPhone is in a pocket: no time for a question.
                guard UIApplication.shared.applicationState != .background else { return }
                guard !Reminders.mayAsk, !Self.askQueued else { return }
                Self.askQueued = true
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(UIAccessibility.isVoiceOverRunning ? 13 : 6))
                    Reminders.mayAsk = true
                }
            }
            Reminders.sync(store)
        }
    }

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if let art = UserDefaults.standard.string(forKey: "iconArt") {
                IconStage(art: art)
            } else {
                root
            }
            #else
            root
            #endif
        }
    }

    private var root: some View {
            RootView(health: Launch.isolated ? nil : health)
                .environment(store)
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .onChange(of: scenePhase, initial: true) { _, phase in
                    guard Launch.feedsWidgets else { return }
                    // Glasses tapped in on a widget join the day; the widgets get the latest numbers
                    // (the language may have changed too).
                    if phase == .active { WidgetBridge.takeWidgetWater(into: store) }
                    if phase != .inactive { WidgetBridge.publish(store) }
                    if phase != .inactive, !Launch.isolated { watch.publish() }
                }
                .task {
                    Haptics.prepare()
                    if !Launch.isolated {
                        let launchedBefore = UserDefaults.standard.bool(forKey: "launchedBefore")
                        UserDefaults.standard.set(true, forKey: "launchedBefore")
                        // On first launch, onboarding asks for Apple Health when it explains why.
                        if !Onboarding.needed { await health.start() }
                        if launchedBefore { Reminders.mayAsk = true }
                    }
                }
    }
}

/// How this launch was started: normally, hosting unit tests, for UI tests, or with demo data.
enum Launch {
    static let arguments = ProcessInfo.processInfo.arguments
    static let hostingTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    static let uiTesting = arguments.contains("-uiTesting")
    static let demoData = arguments.contains("-demoData")
    /// No saved state, Apple Health, reminders or notification prompt.
    static var isolated: Bool { hostingTests || uiTesting || demoData }
    /// Real launches keep the widgets current. So do demo launches in debug builds, for widget screenshots.
    static var feedsWidgets: Bool {
        #if DEBUG
        !hostingTests && !uiTesting
        #else
        !isolated
        #endif
    }

    /// `-fixedDate 2026-03-14T09:41:00` (local time) pins the app clock for repeatable screens.
    static var clock: AppClock {
        guard let raw = UserDefaults.standard.string(forKey: "fixedDate") else { return .system }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        guard let date = f.date(from: raw) else {
            Log.diagnostics.error("ignoring -fixedDate \(raw): expected yyyy-MM-ddTHH:mm:ss")
            return .system
        }
        return .starting(at: date)
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    // The notification center calls these off the main actor; only a Sendable routine id crosses over.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        if let raw = response.notification.request.content.userInfo["routine"] as? String, let id = RoutineID(rawValue: raw) {
            await MainActor.run { NotificationCenter.default.post(name: .openRoutine, object: id) }
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
