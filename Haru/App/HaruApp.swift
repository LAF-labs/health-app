import SwiftUI
import UserNotifications

@main
struct HaruApp: App {
    @MainActor private static var askQueued = false
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var store: AppStore
    @State private var health: HealthService

    init() {
        Fonts.register()
        let args = ProcessInfo.processInfo.arguments
        // Hosting unit tests: no saved state, Apple Health or reminders.
        let hostingTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        let store = AppStore(inMemory: hostingTests || args.contains("-uiTesting") || args.contains("-demoData"))
        if ProcessInfo.processInfo.arguments.contains("-demoData") { DemoData.fill(store) }
        _store = State(initialValue: store)
        _health = State(initialValue: HealthService(store: store))
        // Demo data stands in for Apple Health: keep refreshes and write-backs from replacing it.
        if args.contains("-demoData") { store.healthService = nil }
        if !args.contains("-demoData") && !hostingTests {
            let resync = { [weak store] in
                guard let store else { return }
                Reminders.sync(store)
            }
            store.onSettingsChange = resync
            store.onDataChange = resync
            // Not on top of the log itself: the glass fills and the Undo toast plays out first
            // (5 s, or 12 s with VoiceOver), then the notification prompt may come.
            store.onHandLog = {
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
            RootView(health: ProcessInfo.processInfo.arguments.contains("-demoData") ? nil : health)
                .environment(store)
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .task {
                    Haptics.prepare()
                    if !ProcessInfo.processInfo.arguments.contains("-demoData")
                        && ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
                        let launchedBefore = UserDefaults.standard.bool(forKey: "launchedBefore")
                        UserDefaults.standard.set(true, forKey: "launchedBefore")
                        await health.start()
                        if launchedBefore { Reminders.mayAsk = true }
                    }
                }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        if let raw = response.notification.request.content.userInfo["routine"] as? String, let id = RoutineID(rawValue: raw) {
            await MainActor.run { NotificationCenter.default.post(name: .openRoutine, object: id) }
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
