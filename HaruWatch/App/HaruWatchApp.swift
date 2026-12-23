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
                        if !Task.isCancelled, !Watch.demo { Watch.link.retry() }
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
        planRefresh()
    }

    /// The iPhone can only nudge the watch face a limited number of times a day, and not at all for a widget
    /// in the Smart Stack. So the watch also asks by itself, about every half hour (watchOS decides when).
    private func planRefresh() {
        WKApplication.shared().scheduleBackgroundRefresh(withPreferredDate: Date().addingTimeInterval(1800), userInfo: nil) { @Sendable error in
            if let error { Log.watch.error("background refresh not planned: \(error)") }
        }
    }

    private func refresh(_ task: WKApplicationRefreshBackgroundTask) {
        planRefresh()
        Task {
            await Watch.store.refresh()
            Watch.link.send()
            // Long enough for a nearby iPhone to wake up and answer.
            try? await Task.sleep(for: .seconds(5))
            task.setTaskCompletedWithSnapshot(false)
        }
    }

    /// The iPhone sent something while the app was not on screen. The task stays open until it is in.
    func handle(_ backgroundTasks: Set<WKRefreshBackgroundTask>) {
        for task in backgroundTasks {
            switch task {
            case let task as WKWatchConnectivityRefreshBackgroundTask: waiting.append(task)
            case let task as WKApplicationRefreshBackgroundTask: refresh(task)
            default: task.setTaskCompletedWithSnapshot(false)
            }
        }
        Watch.link.checkIdle()
    }

    private func finish() {
        for task in waiting { task.setTaskCompletedWithSnapshot(false) }
        waiting = []
    }
}
