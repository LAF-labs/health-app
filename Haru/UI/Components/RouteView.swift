import SwiftUI
import HaruCore

/// A looping route drawn as far as today's distance reaches toward the goal.
struct RouteView: View {
    var progress: Double
    @State private var shown: Double = 0

    private static let waypoints: [CGPoint] = [
        CGPoint(x: 78, y: 282), CGPoint(x: 52, y: 214), CGPoint(x: 96, y: 150), CGPoint(x: 70, y: 84), CGPoint(x: 140, y: 40),
        CGPoint(x: 214, y: 66), CGPoint(x: 196, y: 136), CGPoint(x: 262, y: 150), CGPoint(x: 306, y: 214), CGPoint(x: 270, y: 288),
        CGPoint(x: 196, y: 300), CGPoint(x: 150, y: 252), CGPoint(x: 112, y: 290), CGPoint(x: 78, y: 282),
    ]

    /// Catmull-Rom smoothed route.
    private static let points: [CGPoint] = {
        let w = waypoints
        func at(_ i: Int) -> CGPoint { w[max(0, min(w.count - 1, i))] }
        var pts: [CGPoint] = []
        for i in 0..<(w.count - 1) {
            let p0 = at(i - 1), p1 = at(i), p2 = at(i + 1), p3 = at(i + 2)
            for s in 0..<14 {
                let t = CGFloat(s) / 14, t2 = t * t, t3 = t2 * t
                func c(_ a: CGFloat, _ b: CGFloat, _ cc: CGFloat, _ d: CGFloat) -> CGFloat {
                    0.5 * (2 * b + (cc - a) * t + (2 * a - 5 * b + 4 * cc - d) * t2 + (3 * b - a - 3 * cc + d) * t3)
                }
                pts.append(CGPoint(x: c(p0.x, p1.x, p2.x, p3.x), y: c(p0.y, p1.y, p2.y, p3.y)))
            }
        }
        pts.append(w[w.count - 1])
        return pts
    }()

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width / 354, geo.size.height / 340)
            let full = Path { p in p.addLines(Self.points) }
            let frac = max(0, min(1, shown))
            ZStack {
                Ellipse().fill(Theme.runBloom).frame(width: 220, height: 180).blur(radius: 60).opacity(0.16)
                    .position(x: 177, y: 170)
                full.stroke(Theme.ringTrack, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                full.trim(from: 0, to: frac)
                    .stroke(RoutineID.run.hue, style: StrokeStyle(lineWidth: 12, lineCap: .round, lineJoin: .round))
                    .opacity(0.22).blur(radius: 7)
                full.trim(from: 0, to: frac)
                    .stroke(Theme.route, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                Circle().fill(Theme.bg).frame(width: 12, height: 12)
                    .overlay(Circle().strokeBorder(Theme.route, lineWidth: 2))
                    .position(Self.points[0])
                Circle().fill(Color.white).frame(width: 16, height: 16)
                    .overlay(Circle().stroke(RoutineID.run.hue.opacity(0.25), lineWidth: 4).padding(-2))
                    .shadow(color: RoutineID.run.hue, radius: 9)
                    .modifier(RouteHead(path: full, progress: frac))
            }
            .frame(width: 354, height: 340)
            .scaleEffect(s)
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .onAppear { withAnimation(.timingCurve(0.22, 0.9, 0.25, 1, duration: 1.2)) { shown = progress } }
        .onChange(of: progress) { _, v in withAnimation(.timingCurve(0.22, 0.9, 0.25, 1, duration: 0.9)) { shown = v } }
        .accessibilityHidden(true)
    }
}

/// Keeps the glowing dot on the tip of the drawn route while it animates.
struct RouteHead: ViewModifier, Animatable {
    var path: Path
    var progress: Double
    // Animatable is not main-actor isolated; progress is a plain Double, safe from any thread.
    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }
    func body(content: Content) -> some View {
        let p = path.trimmedPath(from: 0, to: max(0.0001, progress)).currentPoint ?? .zero
        return content.position(p)
    }
}
