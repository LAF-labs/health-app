import SwiftUI

/// Spring physics for the water surface (ported from the canvas `Fluid`). The surface is a plane that
/// swings to face away from gravity, all the way round, so the water runs into the tip when the phone
/// is turned over.
final class FluidSim {
    var fill: Double
    var targetFill: Double
    /// `angle` is how far the surface has swung round the screen (radians, 0 upright, pi upside down).
    private var angle = 0.08, velocity = 0.0, depthAngle = 0.0, depthVelocity = 0.0
    private var held = 0.0
    private var pose = (x: 0.0, y: 0.0)
    private var pointer: (x: Double, y: Double)? = nil
    private var pointerDown = false
    private var ripple = (x: 0.0, y: 0.0, at: -1000.0, amp: 0.0)
    private var last: Double = 0
    private let created = Date().timeIntervalSinceReferenceDate
    var reduceMotion = false

    init(fill: Double) { self.fill = fill; targetFill = fill }

    struct Uniforms { var up: (Double, Double, Double); var pose: CGPoint; var ripple: (Double, Double, Double, Double); var phase: Double; var energy: Double; var level: Double }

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

    /// `pull` is gravity across the screen and `lean` the forward/back tilt (see `Motion`).
    func step(at t: Double, pull: (x: Double, y: Double)?, lean: Double?) -> Uniforms {
        let dt = min(0.04, last == 0 ? 0.016 : t - last); last = t
        let phase = reduceMotion ? 0.7 : ((t - created) / 12 * .pi * 2 + 0.7).truncatingRemainder(dividingBy: .pi * 2)
        let idleX = 0.045 + sin(phase) * 0.065, idleZ = cos(phase) * 0.022
        var tx = idleX, tz = idleZ
        if let p = pointer {
            // A finger sloshes the water about wherever it rests now.
            tx = held + p.x * (pointerDown ? 0.48 : 0.28); tz = -p.y * 0.09
        } else if let g = pull {
            // Lying flat, gravity has no direction across the screen: the water stays where it was.
            if hypot(g.x, g.y) > 0.2 { held = atan2(g.x, -g.y) }
            tx = held; tz = max(-0.30, min(0.30, (lean ?? 0) * 0.7))
        }
        for _ in 0..<2 {
            let d = dt * 0.5
            // The shorter way round, and a pull that stops growing past a steep tilt, so a full turn
            // pours over instead of snapping.
            var off = (tx - angle).truncatingRemainder(dividingBy: 2 * .pi)
            if off > .pi { off -= 2 * .pi } else if off < -.pi { off += 2 * .pi }
            let spring = 19 * max(-1.1, min(1.1, off))
            velocity += (spring - 3.6 * velocity - 0.9 * velocity * abs(velocity)) * d; angle += velocity * d
            depthVelocity += (-22 * (depthAngle - tz) - 4.1 * depthVelocity) * d; depthAngle += depthVelocity * d
        }
        angle = angle.truncatingRemainder(dividingBy: 2 * .pi)
        fill += (targetFill - fill) * (1 - exp(-dt * 3.3))
        let px = pointer.map { $0.x * 0.042 } ?? sin(phase) * 0.007
        let py = pointer.map { -$0.y * 0.038 } ?? cos(phase) * 0.012
        pose.x += (px - pose.x) * (1 - exp(-dt * 4.5))
        pose.y += (py - pose.y) * (1 - exp(-dt * 4.5))
        let age = min(20, now - ripple.at)
        let lengthOfUp = (1 + depthAngle * depthAngle).squareRoot()
        let up = (-sin(angle) / lengthOfUp, cos(angle) / lengthOfUp, depthAngle / lengthOfUp)
        return Uniforms(up: up, pose: CGPoint(x: pose.x, y: pose.y),
                        ripple: (ripple.x, ripple.y, age, ripple.amp), phase: phase,
                        energy: min(1, abs(velocity) + abs(depthVelocity)), level: FluidSim.level(fill, upY: up.1))
    }

    /// How far along `up` the surface sits for a fill fraction (volume-correct), given how much of
    /// `up` points at the tip (1 upright, -1 upside down).
    static func level(_ fill: Double, upY: Double = 1) -> Double {
        let rows = Drop.levels
        let a = acos(max(-1, min(1, upY))) / .pi * Double(rows.count - 1)
        let f = max(0.006, min(0.994, fill)) * Double(Drop.steps)
        let a0 = min(rows.count - 2, Int(a)), f0 = min(Drop.steps - 1, Int(f))
        let ta = a - Double(a0), tf = f - Double(f0)
        func row(_ r: [Double]) -> Double { r[f0] + (r[f0 + 1] - r[f0]) * tf }
        return row(rows[a0]) + (row(rows[a0 + 1]) - row(rows[a0])) * ta
    }
}

/// The inside of the droplet vessel: a round belly whose wall curves in to a soft tip. The numbers
/// match `DR`, `DY`, `DH`, `DJS`, `DG`, `DBT` and `DS` in `Shaders.metal`.
enum Drop {
    static let belly = 1.08, center = -0.58, rise = 2.16, join = 0.342, curve = 0.0913, taper = 0.4116, inner = 0.951
    /// Fill fractions per row of `levels`, from empty to full.
    static let steps = 64

    /// Inner radius at a height.
    static func radius(_ y: Double) -> Double {
        let t = (y - center) / inner
        if t < -belly || t > rise { return 0 }
        if t < belly * join { return inner * (belly * belly - t * t).squareRoot() }
        return inner * max(0, curve * (rise - t) * (rise - t) + taper * (rise - t)).squareRoot()
    }

    /// For 25 tilts from upright to upside down, the height of the surface along `up` at each fill
    /// fraction. The vessel is cut into thin columns once; sorting them by height along `up` and
    /// adding up their volume gives the surface height for every fill.
    static let levels: [[Double]] = {
        var columns: [(x: Double, y: Double, volume: Double)] = []
        let nx = 44, ny = 72, low = center - belly * inner, high = center + rise * inner
        for j in 0..<ny {
            let y = low + (Double(j) + 0.5) / Double(ny) * (high - low), r = radius(y)
            for i in 0..<nx {
                let x = ((Double(i) + 0.5) / Double(nx) * 2 - 1) * belly
                if abs(x) < r { columns.append((x, y, (r * r - x * x).squareRoot())) }
            }
        }
        let total = columns.reduce(0) { $0 + $1.volume }
        return (0...24).map { k in
            let tilt = Double(k) / 24 * .pi
            let heights = columns.map { (h: $0.x * sin(tilt) + $0.y * cos(tilt), volume: $0.volume) }.sorted { $0.h < $1.h }
            var out: [Double] = [], sum = 0.0, next = 0
            for c in heights {
                sum += c.volume
                while next <= steps && sum >= Double(next) / Double(steps) * total { out.append(c.h); next += 1 }
            }
            while out.count <= steps { out.append(heights.last?.h ?? 0) }
            return out
        }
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
                let u = sim.step(at: ctx.date.timeIntervalSinceReferenceDate, pull: Motion.shared.pull, lean: Motion.shared.tilt?.y)
                Rectangle()
                    .fill(.white)
                    .colorEffect(ShaderLibrary.waterGlass(
                        .float2(geo.size),
                        .float3(u.up.0, u.up.1, u.up.2),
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
