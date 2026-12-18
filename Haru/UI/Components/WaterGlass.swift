import SwiftUI

/// Spring physics for the water surface (ported from the canvas `Fluid`).
final class FluidSim {
    var fill: Double
    var targetFill: Double
    private var angle = 0.08, velocity = 0.0, depthAngle = 0.0, depthVelocity = 0.0
    private var pose = (x: 0.0, y: 0.0)
    private var pointer: (x: Double, y: Double)? = nil
    private var pointerDown = false
    private var ripple = (x: 0.0, y: 0.0, at: -1000.0, amp: 0.0)
    private var last: Double = 0
    private let created = Date().timeIntervalSinceReferenceDate
    var reduceMotion = false

    init(fill: Double) { self.fill = fill; targetFill = fill }

    struct Uniforms { var slope: CGPoint; var pose: CGPoint; var ripple: (Double, Double, Double, Double); var phase: Double; var energy: Double; var level: Double }

    func setFill(_ v: Double) {
        guard abs(v - targetFill) > 0.0001 else { return }
        targetFill = v
        velocity += 0.12
        ripple = (0.1, 0, now, 0.5)
    }

    private var now: Double { Date().timeIntervalSinceReferenceDate }

    func touch(x: Double, y: Double, began: Bool) {
        let cx = max(-1, min(1, x)), cy = max(-1, min(1, y))
        if began {
            pointerDown = true
            velocity += cx * 0.26 + 0.08
            ripple = (cx * 0.65, cy * 0.40, now, 1)
        } else if let p = pointer, pointerDown {
            velocity += max(-0.2, min(0.2, (cx - p.x) * 1.5))
            depthVelocity += (cy - p.y) * 0.3
        }
        pointer = (cx, cy)
    }

    func release() { pointerDown = false; pointer = nil }

    func step(at t: Double, tilt: (x: Double, y: Double)?) -> Uniforms {
        let dt = min(0.04, last == 0 ? 0.016 : t - last); last = t
        let phase = reduceMotion ? 0.7 : ((t - created) / 12 * .pi * 2 + 0.7).truncatingRemainder(dividingBy: .pi * 2)
        let idleX = 0.045 + sin(phase) * 0.065, idleZ = cos(phase) * 0.022
        var tx = idleX, tz = idleZ
        if let p = pointer { tx = p.x * (pointerDown ? 0.48 : 0.28); tz = -p.y * 0.09 }
        else if let o = tilt { tx = max(-0.58, min(0.58, o.x)); tz = max(-0.30, min(0.30, o.y * 0.7)) }
        for _ in 0..<2 {
            let d = dt * 0.5
            velocity += (-19 * (angle - tx) - 3.6 * velocity) * d; angle += velocity * d
            depthVelocity += (-22 * (depthAngle - tz) - 4.1 * depthVelocity) * d; depthAngle += depthVelocity * d
        }
        fill += (targetFill - fill) * (1 - exp(-dt * 3.3))
        let px = pointer.map { $0.x * 0.042 } ?? sin(phase) * 0.007
        let py = pointer.map { -$0.y * 0.038 } ?? cos(phase) * 0.012
        pose.x += (px - pose.x) * (1 - exp(-dt * 4.5))
        pose.y += (py - pose.y) * (1 - exp(-dt * 4.5))
        let age = min(20, now - ripple.at)
        return Uniforms(slope: CGPoint(x: angle, y: depthAngle), pose: CGPoint(x: pose.x, y: pose.y),
                        ripple: (ripple.x, ripple.y, age, ripple.amp), phase: phase,
                        energy: min(1, abs(velocity) + abs(depthVelocity)), level: FluidSim.level(fill))
    }

    /// Height of the surface inside the droplet for a fill fraction (volume-correct).
    static func level(_ fill: Double) -> Double {
        let target = max(0.006, min(0.994, fill)) * (Drop.volume.last ?? 1)
        var lo = 0, hi = Drop.volume.count - 1
        while hi - lo > 1 { let m = (lo + hi) / 2; if Drop.volume[m] < target { lo = m } else { hi = m } }
        let span = Drop.volume[hi] - Drop.volume[lo]
        let t = span > 0 ? (target - Drop.volume[lo]) / span : 0
        return Drop.bottom + (Double(lo) + t) * Drop.step
    }
}

/// The inside of the droplet vessel: a round belly that narrows in a straight line to a small rounded
/// tip. The numbers match `DR1`, `DR2`, `DY`, `DH` and `WALL` in `Shaders.metal`.
private enum Drop {
    static let belly = 1.1 - 0.053, tip = 0.09 - 0.053, center = -0.56, rise = 2.09
    static let lean = (belly - tip) / rise
    static let bottom = center - belly, top = center + rise + tip
    static let slices = 512
    static let step = (top - bottom) / Double(slices)

    /// Inner radius at a height.
    static func radius(_ y: Double) -> Double {
        let t = y - center
        if t < belly * lean { return max(0, belly * belly - t * t).squareRoot() }
        if t > rise + tip * lean { return max(0, tip * tip - (t - rise) * (t - rise)).squareRoot() }
        return (belly - lean * t) / (1 - lean * lean).squareRoot()
    }

    /// Volume below each slice boundary, from the bottom up.
    static let volume: [Double] = {
        var sum = 0.0, out = [0.0]
        for i in 0..<slices {
            let r = radius(bottom + (Double(i) + 0.5) * step)
            sum += .pi * r * r * step
            out.append(sum)
        }
        return out
    }()
}

/// The real-time glass vessel. Tap to make a ripple, drag or tilt the phone to slosh.
struct WaterGlass: View {
    var fill: Double
    @State private var sim: FluidSim
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.pageActive) private var active

    init(fill: Double) {
        self.fill = fill
        _sim = State(initialValue: FluidSim(fill: fill))
    }

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(minimumInterval: Frames.interval, paused: !active)) { ctx in
                let u = sim.step(at: ctx.date.timeIntervalSinceReferenceDate, tilt: Motion.shared.tilt)
                Rectangle()
                    .fill(.white)
                    .colorEffect(ShaderLibrary.waterGlass(
                        .float2(geo.size),
                        .float2(u.slope),
                        .float2(u.pose),
                        .float4(u.ripple.0, u.ripple.1, u.ripple.2, u.ripple.3),
                        .float(u.phase), .float(u.energy), .float(u.level)))
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        let began = v.translation == .zero
                        sim.touch(x: v.location.x / geo.size.width * 2 - 1, y: v.location.y / geo.size.height * 2 - 1, began: began)
                        if began { Haptics.soft(0.6) }
                    }
                    .onEnded { _ in sim.release() })
        }
        .onChange(of: fill) { _, v in sim.setFill(v) }
        .onAppear { sim.reduceMotion = reduceMotion }
        .onChange(of: reduceMotion) { _, v in sim.reduceMotion = v }
        .motionWhile(active && !reduceMotion)
        .accessibilityElement()
        .accessibilityHidden(true)
    }
}
