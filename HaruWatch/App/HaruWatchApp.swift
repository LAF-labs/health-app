import SwiftUI
import HaruCore
import WatchConnectivity
import WatchKit

@main
struct HaruWatchApp: App {
    @WKApplicationDelegateAdaptor(WatchDelegate.self) private var delegate
    @Environment(\.scenePhase) private var scenePhase

    init() { Fonts.register() }

    var body: some Scene {
        WindowGroup {
            WatchRoot()
                .environment(Watch.store)
                .task(id: scenePhase) {
                    guard scenePhase == .active else { return }
                    // While the wrist is up: hand over taps, hear today's numbers, and count steps along.
                    if !Watch.demo { Watch.link.wristRaised() }
                    while !Task.isCancelled {
                        await Watch.store.refresh()
                        try? await Task.sleep(for: .seconds(20))
                    }
                }
        }
    }
}

/// The app's two long-lived parts, there for a background launch as well as for the screens.
@MainActor
enum Watch {
    /// `-demoData`: a sample day, no iPhone and no Apple Health.
    static let demo = ProcessInfo.processInfo.arguments.contains("-demoData")
    static let store = WatchStore(demo: demo)
    static let link = PhoneLink(store: store)
}

final class WatchDelegate: NSObject, WKApplicationDelegate {
    private var waiting: [WKWatchConnectivityRefreshBackgroundTask] = []

    func applicationDidFinishLaunching() {
        guard !Watch.demo else { return }
        Watch.store.onTap = { Watch.link.send() }
        Watch.link.onIdle = { [weak self] in self?.finish() }
        Watch.link.start()
    }

    /// The iPhone sent something while the app was not on screen. The task stays open until it is in.
    func handle(_ backgroundTasks: Set<WKRefreshBackgroundTask>) {
        for task in backgroundTasks {
            if let task = task as? WKWatchConnectivityRefreshBackgroundTask { waiting.append(task) } else {
                task.setTaskCompletedWithSnapshot(false)
            }
        }
        Watch.link.checkIdle()
    }

    private func finish() {
        for task in waiting { task.setTaskCompletedWithSnapshot(false) }
        waiting = []
    }
}
