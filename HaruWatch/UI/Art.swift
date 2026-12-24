import ImageIO
import SwiftUI

/// Frames of the glass droplet, moon and heart, rendered from the iPhone's Metal shaders by
/// `scripts/watch/render.py`: SwiftUI shaders do not exist on watchOS.
@MainActor
enum Art {
    static let waterLevels = 41, moonPhases = 21, heartLevels = 41
    /// The water surface in each cell of a strip, from the left end to the right, in degrees.
    static let tilts = 19, tiltStep = 2.0

    private static var strip: (level: Int, cells: [CGImage]) = (-1, [])
    private static var still: [String: CGImage?] = [:]

    /// The droplet at one fill level, one image per tilt. Only the level on screen stays in memory.
    static func water(_ level: Int) -> [CGImage] {
        if strip.level == level { return strip.cells }
        // A missing strip is remembered too, so it is not looked for again on every frame.
        guard let sheet = load("water", level) else { strip = (level, []); return [] }
        let width = sheet.width / tilts
        strip = (level, (0..<tilts).compactMap {
            sheet.cropping(to: CGRect(x: $0 * width, y: 0, width: width, height: sheet.height))
        })
        return strip.cells
    }

    static func moon(_ phase: Double) -> CGImage? { frame("moon", phase, of: moonPhases) }
    static func heart(_ fill: Double) -> CGImage? { frame("heart", fill, of: heartLevels) }

    /// The nearest frame, but empty and full only when they are true.
    static func index(_ fraction: Double, of count: Int) -> Int {
        let last = count - 1
        if fraction >= 1 { return last }
        if fraction <= 0 { return 0 }
        return min(last - 1, max(1, Int((fraction * Double(last)).rounded())))
    }

    private static func frame(_ name: String, _ fraction: Double, of count: Int) -> CGImage? {
        let i = index(fraction, of: count), key = "\(name)\(i)"
        if let hit = still[key] { return hit }
        // One moon and one heart are enough to keep.
        still = still.filter { !$0.key.hasPrefix(name) }
        let image = load(name, i)
        still[key] = .some(image)
        return image
    }

    private static func load(_ name: String, _ index: Int) -> CGImage? {
        let file = String(format: "%@-%02d", name, index)
        // Decoded here, once, instead of on every draw.
        let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        guard let url = Bundle.main.url(forResource: file, withExtension: "heic"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, options) else {
            Log.diagnostics.fault("missing art \(file)")
            return nil
        }
        return image
    }
}

/// The glass droplet. The water leans with the wrist and pours up to a new level.
struct WatchDroplet: View {
    var fill: Double
    var visible: Bool
    @State private var sim: FluidSim
    /// The water lies still: look in on it ten times a second instead of drawing thirty, to spare the battery.
    @State private var resting = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(fill: Double, visible: Bool) {
        self.fill = fill
        self.visible = visible
        _sim = State(initialValue: FluidSim(fill: fill))
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: resting ? 0.1 : 1.0 / 30, paused: !visible)) { ctx in
            let pull = reduceMotion ? nil : Motion.shared.pull
            let u = sim.step(at: ctx.date.timeIntervalSinceReferenceDate, pull: pull, lean: nil)
            let level = abs(sim.fill - fill) < 0.004 ? fill : sim.fill
            let lean = atan2(-u.up.0, u.up.1) * 180 / .pi / Art.tiltStep + Double(Art.tilts / 2)
            let at = max(0, min(Double(Art.tilts - 1), lean))
            // In steps too fine to see, so that water at rest gives the same frame and is not drawn again.
            DropletFrame(level: Art.index(level, of: Art.waterLevels), at: (at * 50).rounded() / 50)
                .equatable()
                .onChange(of: sim.calm) { _, calm in resting = calm }
        }
        .contentShape(Rectangle())
        .onTapGesture { location in
            sim.touch(x: location.x > 60 ? 0.8 : -0.8, y: 0, began: true)
            sim.release()
            resting = false
            Haptics.tap()
        }
        .onChange(of: fill) { _, v in sim.setFill(v); resting = false }
        .onAppear { sim.reduceMotion = reduceMotion }
        .onChange(of: reduceMotion) { _, v in sim.reduceMotion = v }
        .motionWhile(visible && !reduceMotion)
        .accessibilityHidden(true)
    }
}

/// The droplet at one level, its surface at `at` cells along the strip of tilts.
private struct DropletFrame: View, Equatable {
    var level: Int
    var at: Double

    var body: some View {
        let cells = Art.water(level)
        Canvas { g, size in
            guard cells.count == Art.tilts, let first = cells.first else { return }
            let s = min(size.width / CGFloat(first.width), size.height / CGFloat(first.height))
            let w = CGFloat(first.width) * s, h = CGFloat(first.height) * s
            let box = CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h)
            let i = min(Art.tilts - 2, Int(at))
            g.draw(Image(decorative: cells[i], scale: 1).interpolation(.high), in: box)
            // The next tilt fades in over this one, so the surface glides between them.
            g.opacity = at - Double(i)
            g.draw(Image(decorative: cells[i + 1], scale: 1).interpolation(.high), in: box)
        }
    }
}

struct WatchMoon: View {
    var phase: Double

    var body: some View {
        // The empty base holds the space, so the number stays put whatever is drawn.
        Color.clear.overlay {
            if let moon = Art.moon(phase) {
                // The disc fills 70% of its frame, the rest is glow and stars.
                Image(decorative: moon, scale: 1).resizable().interpolation(.high).scaledToFit().scaleEffect(1.2)
            }
        }
    }
}

/// The glass heart with the calm resting beat of the iPhone's; a tap or a log thumps it.
struct WatchHeart: View {
    var fill: Double
    var visible: Bool
    var pulse: Int
    @State private var hitAt = Date.distantPast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !visible || reduceMotion)) { ctx in
            // Rounded, so the pause between two beats is one still frame.
            let beat = reduceMotion ? 0 : (beat(ctx.date) * 100).rounded() / 100
            Color.clear.overlay {
                if let heart = Art.heart(max(fill, 0.001)) {
                    Image(decorative: heart, scale: 1).resizable().interpolation(.high).scaledToFit()
                        .scaleEffect(1.3 * (1 + beat * 0.03))
                        .brightness(beat * 0.05)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { hitAt = Date(); Haptics.tap() }
        .onChange(of: pulse) { _, _ in hitAt = Date() }
        .accessibilityHidden(true)
    }

    /// About 57 beats a minute with a soft second beat, as in `HeartView`.
    private func beat(_ now: Date) -> Double {
        let p = (now.timeIntervalSinceReferenceDate * 0.95).truncatingRemainder(dividingBy: 1)
        func bump(_ centre: Double, _ width: Double) -> Double { exp(-pow((p - centre) / width, 2)) }
        return (bump(0.1, 0.07) + 0.5 * bump(0.34, 0.08)) * 0.55 + exp(-max(0, now.timeIntervalSince(hitAt)) * 5)
    }
}
