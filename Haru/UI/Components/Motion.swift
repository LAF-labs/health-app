import CoreMotion
import SwiftUI

/// Shared device tilt, used by the water glass and the moon parallax.
final class Motion {
    static let shared = Motion()
    private let manager = CMMotionManager()
    private var users = 0
    private var origin: Double?

    /// x: left/right tilt (radians), y: forward/back relative to how the phone was first held.
    private(set) var tilt: (x: Double, y: Double)? = nil

    func start() {
        users += 1
        guard users == 1, manager.isDeviceMotionAvailable else { return }
        manager.deviceMotionUpdateInterval = 1 / 60
        manager.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
            guard let self, let m else { return }
            let roll = m.attitude.roll, pitch = m.attitude.pitch
            if self.origin == nil { self.origin = pitch }
            self.tilt = (roll, pitch - (self.origin ?? 0))
        }
    }

    func stop() {
        users = max(0, users - 1)
        guard users == 0 else { return }
        manager.stopDeviceMotionUpdates()
        tilt = nil
        origin = nil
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
