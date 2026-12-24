import SwiftUI

/// The real-time glass vessel. Tap to make a ripple, drag or tilt the phone to slosh.
struct WaterGlass: View {
    var fill: Double
    @State private var sim: FluidSim
    /// Only the slow idle waves are left: half the frames look the same, and spare the battery.
    @State private var resting = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.pageActive) private var active

    init(fill: Double) {
        self.fill = fill
        _sim = State(initialValue: FluidSim(fill: fill))
    }

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(minimumInterval: resting ? Frames.resting : Frames.interval,
                                    paused: !active || (resting && reduceMotion))) { ctx in
                let u = sim.step(at: ctx.date.timeIntervalSinceReferenceDate, pull: Motion.shared.pull, lean: Motion.shared.tilt?.y)
                Rectangle()
                    .fill(.white)
                    .colorEffect(ShaderLibrary.waterGlass(
                        .float2(geo.size),
                        .float3(u.up.0, u.up.1, u.up.2),
                        .float2(u.pose),
                        .float4(u.ripple.0, u.ripple.1, u.ripple.2, u.ripple.3),
                        .float(u.phase), .float(u.energy), .float(u.level)))
                    .onChange(of: sim.quiet) { _, quiet in resting = quiet }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        let began = v.translation == .zero
                        sim.touch(x: v.location.x / geo.size.width * 2 - 1, y: v.location.y / geo.size.height * 2 - 1, began: began)
                        resting = false
                        if began { Haptics.soft(0.6) }
                    }
                    .onEnded { _ in sim.release() })
        }
        .onChange(of: fill) { _, v in sim.setFill(v); resting = false }
        .onAppear { sim.reduceMotion = reduceMotion }
        .onChange(of: reduceMotion) { _, v in sim.reduceMotion = v; resting = false }
        .motionWhile(active && !reduceMotion)
        .accessibilityElement()
        .accessibilityHidden(true)
    }
}
