import Foundation
import HaruCore
import WatchConnectivity

/// The watch's end of the line to the iPhone. Taps go straight over when the iPhone is near, and wait in
/// the system's queue when it is not; either way they stay in `WatchMemory` until the iPhone confirms them.
@MainActor
final class PhoneLink: NSObject {
    private let store: WatchStore
    /// Taps already in the system's queue, so they are not queued again.
    private var queued: Set<UUID> = []
    /// Called when nothing more is on its way in.
    var onIdle: (() -> Void)?

    init(store: WatchStore) { self.store = store }

    func start() {
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func wristRaised() {
        // Whatever left the queue without being confirmed is sent again.
        if WCSession.default.outstandingUserInfoTransfers.isEmpty { queued = [] }
        send()
    }

    /// Every so often while the wrist is up. The line can fail to open, or go quiet, without a word (seen
    /// just after installing): until the iPhone has spoken and confirmed every tap, keep trying.
    func retry() {
        let session = WCSession.default
        if session.activationState != .activated { session.activate() } else if store.memory.phone == nil || !store.memory.pending.isEmpty { send() }
    }

    /// Hands over every unconfirmed tap and asks for today; the iPhone app wakes up to answer.
    func send() {
        let session = WCSession.default
        guard session.delegate != nil, session.activationState == .activated else { return }
        let taps = store.memory.pending
        do {
            let data = try JSONEncoder().encode(taps)
            // Out of reach: into the queue at once. Tried directly all the same, as reachability can be out of
            // date; the iPhone takes each tap once, whichever way it comes.
            if !session.isReachable { queue(taps) }
            // Called on WatchConnectivity's queue: without @Sendable they would count as main-actor code and trap.
            session.sendMessageData(data, replyHandler: { @Sendable [weak self] reply in
                Task { @MainActor in self?.receive(reply) }
            }, errorHandler: { @Sendable [weak self] error in
                Log.watch.notice("iPhone did not answer, queueing: \(error)")
                Task { @MainActor in self?.queue(taps) }
            })
        } catch {
            Log.watch.error("taps not sent: \(error)")
        }
    }

    private func queue(_ taps: [WatchEvent]) {
        let new = taps.filter { !queued.contains($0.id) }
        guard !new.isEmpty else { return }
        do {
            WCSession.default.transferUserInfo(["events": try JSONEncoder().encode(new)])
            queued.formUnion(new.map(\.id))
        } catch {
            Log.watch.error("taps not queued: \(error)")
        }
    }

    /// Empty when the iPhone cannot read its records yet (before the first unlock after a restart).
    private func receive(_ data: Data) {
        defer { checkIdle() }
        guard !data.isEmpty else { return }
        do {
            store.receive(try JSONDecoder().decode(PhoneState.self, from: data))
        } catch {
            Log.watch.error("today from the iPhone does not decode: \(error)")
        }
    }

    func checkIdle() {
        let session = WCSession.default
        if session.activationState == .activated, !session.hasContentPending { onIdle?() }
    }
}

// WatchConnectivity calls these on its own queue; only plain data crosses to the main actor.
extension PhoneLink: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        if let error { Log.watch.error("activation failed: \(error)") }
        let latest = session.receivedApplicationContext["state"] as? Data ?? Data()
        Task { @MainActor in receive(latest); send() }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        guard session.isReachable else { return }
        Task { @MainActor in send() }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        let data = context["state"] as? Data ?? Data()
        Task { @MainActor in receive(data) }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        let data = userInfo["state"] as? Data ?? Data()
        Task { @MainActor in receive(data) }
    }
}
