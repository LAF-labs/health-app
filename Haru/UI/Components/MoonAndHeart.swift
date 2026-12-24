import SwiftUI

/// Moon lit by how much of the sleep goal was reached. Parallax follows touch or tilt.
struct MoonView: View {
    var phase: Double
    @State private var touch: CGPoint? = nil
    @State private var box = SmoothBox()
    /// Turned as far as it will go, only the stars twinkle: half the frames look the same.
    @State private var resting = false
    @State private var start = Date().timeIntervalSinceReferenceDate
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.pageActive) private var active

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(minimumInterval: resting ? Frames.resting : Frames.interval,
                                    paused: !active || (resting && reduceMotion))) { ctx in
                let t = ctx.date.timeIntervalSinceReferenceDate
                let tilt = smoothedTilt(t)
                Rectangle()
                    .fill(.white)
                    .colorEffect(ShaderLibrary.moon(
                        .float2(geo.size), .float(reduceMotion ? 4 : t - start),
                        .float(max(0.02, min(1, phase))), .float2(tilt)))
                    .onChange(of: box.settled, initial: true) { _, settled in resting = settled }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { v in
                    if touch == nil { Haptics.soft(0.4) }
                    touch = CGPoint(x: (v.location.x / geo.size.width - 0.5) * 2, y: (v.location.y / geo.size.height - 0.5) * 2)
                    wake()
                }
                .onEnded { _ in touch = nil; wake() })
        }
        .motionWhile(active && !reduceMotion)
        .accessibilityElement()
        .accessibilityLabel(L("A moon, \(Int(phase * 100)) percent lit for last night's sleep"))
    }

    /// Full speed again; the next frame that finds it settled puts it back to rest.
    private func wake() {
        resting = false
        box.settled = false
    }

    private func smoothedTilt(_ t: Double) -> CGPoint {
        var target = CGPoint.zero
        if let p = touch { target = p }
        else if let m = Motion.shared.tilt { target = CGPoint(x: max(-1, min(1, m.x * 2)), y: max(-1, min(1, -m.y * 2))) }
        let dt = box.last == 0 ? 0.016 : min(0.05, t - box.last)
        let k = 1 - exp(-dt * 4)
        box.point = CGPoint(x: box.point.x + (target.x - box.point.x) * k, y: box.point.y + (target.y - box.point.y) * k)
        box.last = t
        // Two limits, so that a hand's tremble does not flip it back and forth.
        let toGo = hypot(target.x - box.point.x, target.y - box.point.y)
        if toGo < 0.01 { box.settled = true } else if toGo > 0.04 { box.settled = false }
        return CGPoint(x: box.point.x, y: -box.point.y)
    }
}

/// Glass heart filled with red liquid to the workout goal; a calm heartbeat.
/// Tapping thumps it with a haptic lub-dub.
struct HeartView: View {
    var fill: Double
    var pulse: Int
    @State private var box = SmoothBox()
    @State private var hitAt: Double = -10
    @State private var start = Date().timeIntervalSinceReferenceDate
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.pageActive) private var active

    var body: some View {
        GeometryReader { geo in
            // A resting heartbeat needs no more than 30 frames a second, and none at all with Reduce
            // Motion, where it holds still (a tap still thumps it through the haptic).
            TimelineView(.animation(minimumInterval: Frames.resting, paused: !active || reduceMotion)) { ctx in
                let t = ctx.date.timeIntervalSinceReferenceDate - start
                let u = uniforms(t)
                Rectangle()
                    .fill(.white)
                    .colorEffect(ShaderLibrary.glassHeart(
                        .float2(geo.size), .float(reduceMotion ? 4 : t),
                        .float(u.fill), .float(u.beat), .float(u.wave)))
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { thump() }
        .onChange(of: pulse) { _, _ in thump() }
        .accessibilityElement()
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(L("Heart, \(Int(fill * 100)) percent of today's workout goal"))
    }

    private func thump() {
        hitAt = Date().timeIntervalSinceReferenceDate - start
        Haptics.heartbeat()
    }

    /// Calm resting rhythm (~57 bpm) with a soft secondary beat.
    private func uniforms(_ t: Double) -> (fill: Double, beat: Double, wave: Double) {
        let target = max(0.06, min(1, fill))
        if box.value < 0 { box.value = target }
        box.value += (target - box.value) * 0.05
        let smooth = box.value
        let p = reduceMotion ? 0.5 : (t * 0.95).truncatingRemainder(dividingBy: 1)
        func g(_ c: Double, _ w: Double) -> Double { exp(-pow((p - c) / w, 2)) }
        let hit = exp(-max(0, t - hitAt) * 5)
        let beat = (g(0.1, 0.07) + 0.5 * g(0.34, 0.08)) * 0.55 + hit * 1.0
        return (smooth, beat, p)
    }
}

/// Per-frame smoothing state that must not trigger view updates.
final class SmoothBox {
    var point = CGPoint.zero
    var last: Double = 0
    var value: Double = -1
    var settled = false
}

/// How often the live visuals redraw: 60 a second normally, 30 in Low Power Mode.
enum Frames {
    static var interval: Double { ProcessInfo.processInfo.isLowPowerModeEnabled ? 1.0 / 30 : 1.0 / 60 }
    /// For a visual at rest, whose own drift is too slow to need more.
    static let resting = 1.0 / 30
}
