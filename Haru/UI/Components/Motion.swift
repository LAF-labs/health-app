import CoreMotion
import SwiftUI
#if os(watchOS)
import WatchKit
#endif

/// Shared device tilt, used by the water glass and the moon parallax.
/// Read from render closures as well as views, so its state sits behind a lock.
final class Motion: @unchecked Sendable {
    static let shared = Motion()
    private let manager = CMMotionManager()
    private let lock = NSLock()
    private var users = 0
    private var origin: Double?
    private var current: (x: Double, y: Double)?
    private var gravity: (x: Double, y: Double)?

    /// x: left/right tilt (radians, positive when the right edge is lower), from gravity so it holds
    /// however upright the phone is (Euler roll flips near vertical); y: forward/back relative to how
    /// the phone was first held.
    var tilt: (x: Double, y: Double)? { lock.withLock { current } }

    /// Where gravity pulls across the screen (x toward the right edge, y toward the top), in g. With
    /// the phone upright it is (0, -1); upside down, (0, 1); lying flat, close to (0, 0).
    var pull: (x: Double, y: Double)? { lock.withLock { gravity } }

    func start() {
        let first = lock.withLock { users += 1; return users == 1 }
        guard first, manager.isDeviceMotionAvailable else { return }
        #if os(watchOS)
        manager.deviceMotionUpdateInterval = 1 / 15   // the water's own swing smooths the steps
        #else
        manager.deviceMotionUpdateInterval = 1 / 60
        #endif
        let side = Self.screenSide
        manager.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
            guard let self, let m else { return }
            let gx = m.gravity.x * side, gy = m.gravity.y * side
            let roll = asin(max(-1, min(1, gx))), pitch = m.attitude.pitch
            self.lock.withLock {
                if self.origin == nil { self.origin = pitch }
                self.current = (roll, pitch - (self.origin ?? 0))
                self.gravity = (gx, gy)
            }
        }
    }

    /// -1 when the screen is turned round against the sensors: a watch worn with its crown on the left.
    private static var screenSide: Double {
        #if os(watchOS)
        WKInterfaceDevice.current().crownOrientation == .left ? -1 : 1
        #else
        1
        #endif
    }

    func stop() {
        let last = lock.withLock { users = max(0, users - 1); return users == 0 }
        guard last else { return }
        manager.stopDeviceMotionUpdates()
        lock.withLock { current = nil; gravity = nil; origin = nil }
    }
}

private struct MotionWhile: ViewModifier {
    var on: Bool
    @State private var running = false
    func body(content: Content) -> some View {
        content
            .onAppear { sync(on) }
            .onDisappear { sync(false) }
            .onChange(of: on) { _, v in sync(v) }
    }
    private func sync(_ v: Bool) {
        guard v != running else { return }
        running = v
        if v { Motion.shared.start() } else { Motion.shared.stop() }
    }
}

extension View {
    /// Listens to device tilt only while `on` (the view is visible and in front).
    func motionWhile(_ on: Bool) -> some View { modifier(MotionWhile(on: on)) }
}
