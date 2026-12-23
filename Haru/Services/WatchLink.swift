import Foundation
import HaruCore
import WatchConnectivity

/// The iPhone's end of the line to the watch: sends today whenever it changes, and takes in what was
/// tapped on the watch, also when the watch wakes the app in the background.
@MainActor
final class WatchLink: NSObject {
    private let store: AppStore
    private var inbox: WatchInbox
    private var last: PhoneState?
    /// When the watch face was last given numbers that only Apple Health changed.
    private var lastFaceUpdate = Date.distantPast
    /// Taps that arrived before the first unlock, when the saved records cannot be read or written yet.
    private var held: [WatchEvent] = []

    private var taking = false

    private static let inboxKey = "watchInbox"

    init(store: AppStore) {
        self.store = store
        inbox = Self.savedInbox()
    }

    private static func savedInbox() -> WatchInbox {
        UserDefaults.standard.data(forKey: inboxKey)
            .flatMap { try? JSONDecoder().decode(WatchInbox.self, from: $0) } ?? WatchInbox()
    }

    /// Called at launch, before any view: a tap on the watch starts the app in the background, and
    /// is delivered as soon as the session is active.
    func start() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Today for the watch, if there is a watch and something it shows has changed.
    func publish() {
        guard WCSession.isSupported(), !store.storageBlocked, !taking else { return }
        if !held.isEmpty { return take([]) }
        let session = WCSession.default
        // Failed at launch: try again; it publishes once it is up.
        if session.activationState == .notActivated { return session.activate() }
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else { return }
        let state = makeState()
        if let last, last.sameNews(as: state) { return }
        do {
            let message = ["state": try JSONEncoder().encode(state)]
            try session.updateApplicationContext(message)
            // The watch face has a small daily allowance of prompt updates: always for something logged or
            // set, at most every half hour for steps counting up.
            let logged = last.map { $0.today.log != state.today.log || $0.today.settings != state.today.settings } ?? true
            if session.isComplicationEnabled, session.remainingComplicationUserInfoTransfers > 0,
               logged || state.sentAt.timeIntervalSince(lastFaceUpdate) > 1800 {
                session.transferCurrentComplicationUserInfo(message)
                lastFaceUpdate = state.sentAt
            }
            last = state
        } catch {
            Log.watch.error("today not sent to the watch: \(error)")
        }
    }

    private func makeState() -> PhoneState {
        store.refreshToday()
        return PhoneState(day: Day(store.today), today: store.state(store.today), language: Lang.code,
                          received: inbox.received, sentAt: Date())
    }

    /// Logs new taps, then saves which ones they were. In this order a crash in between can only repeat
    /// a tap, and the records drop a repeat by its id.
    private func take(_ events: [WatchEvent]) {
        guard !store.storageBlocked else { held += events; return }
        // Started before the first unlock, when the note of earlier taps may not have been readable either.
        if !held.isEmpty { inbox = Self.savedInbox() }
        let before = inbox
        let fresh = inbox.accept(held + events)
        held = []
        guard inbox != before else { return publish() }
        // Each change asks for a send; one after the last is enough.
        taking = true
        for event in fresh { store.take(event) }
        taking = false
        // In the background the app may be suspended before the usual delayed save runs.
        store.flush()
        do {
            UserDefaults.standard.set(try JSONEncoder().encode(inbox), forKey: Self.inboxKey)
        } catch {
            Log.watch.error("watch taps taken but not noted: \(error)")
        }
        publish()
    }

    /// The watch asks for today, handing over its taps. Empty when the records cannot be read yet; the
    /// watch then keeps its taps and asks again later.
    private func answer(_ data: Data) -> Data {
        do {
            take(try JSONDecoder().decode([WatchEvent].self, from: data))
            guard !store.storageBlocked else { return Data() }
            // Glasses tapped in on an iPhone widget would otherwise reach the watch only once the app is opened.
            if WidgetBridge.takeWidgetWater(into: store) { store.flush() }
            // Steps may have moved on since Apple Health last woke the app; they follow in a moment.
            store.healthService?.refreshSoon()
            return try JSONEncoder().encode(makeState())
        } catch {
            Log.watch.error("cannot answer the watch: \(error)")
            return Data()
        }
    }
}

// WatchConnectivity calls these on its own queue; only plain data crosses to the main actor.
extension WatchLink: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        if let error { Log.watch.error("activation failed: \(error)") }
        Task { @MainActor in publish() }
    }

    /// Paired, or the watch app was just installed: it knows nothing yet.
    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in last = nil; publish() }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    /// The person switched to another watch.
    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        Task { @MainActor in last = nil; WCSession.default.activate() }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessageData data: Data, replyHandler: @escaping (Data) -> Void) {
        // The reply may be given from any thread; the closure is just not marked Sendable.
        let reply = UncheckedSendable(replyHandler)
        Task { @MainActor in reply.value(answer(data)) }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        guard let data = userInfo["events"] as? Data else { return }
        Task { @MainActor in _ = answer(data) }
    }
}
