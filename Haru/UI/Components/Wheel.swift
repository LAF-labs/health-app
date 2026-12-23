import SwiftUI
import HaruCore

/// The curved routine wheel. Resting, it is a hair-thin arc with one colored dot per routine.
/// Touching it swells it open like a volume slider: slide to switch, and tap the current
/// routine again while it is open to see its insights.
struct Wheel: View {
    let ids: [RoutineID]
    @Binding var active: RoutineID
    var onInsights: (RoutineID) -> Void
    /// Stays open, for the tour's look at the second tap.
    var holdOpen = false
    /// A ring on the current routine: tap here.
    var hint = false
    /// A finger landed on the wheel.
    var touched: () -> Void = {}

    @State private var open = false
    @State private var wasOpen = false
    @State private var touching = false
    @State private var moved = false
    @State private var tapCandidate: RoutineID? = nil
    @State private var closeTask: Task<Void, Never>? = nil

    static let height: CGFloat = 84
    private let R: CGFloat = 880
    private let topY: CGFloat = 34.05

    var body: some View {
        GeometryReader { geo in
            let W = geo.size.width
            let ai = max(0, ids.firstIndex(of: active) ?? 0)
            let L = layout(W: W, n: ids.count, ai: ai)
            ZStack(alignment: .topLeading) {
                arcPath(W: W)
                    .stroke(Theme.wheelTrack, style: StrokeStyle(lineWidth: open ? 68 : 15.5, lineCap: .round))
                arcPath(W: W)
                    .stroke(Theme.control, style: StrokeStyle(lineWidth: open ? 66.5 : 14, lineCap: .round))
                    .shadow(color: .black.opacity(0.25), radius: 10, y: 10)

                // Resting dots
                ForEach(Array(ids.enumerated()), id: \.element) { i, id in
                    let cx = dotX(i, W: W)
                    let a = arc(cx, W: W)
                    let w: CGFloat = i == ai ? 20 : 6
                    Capsule()
                        .fill(id.hue)
                        .frame(width: w, height: 6)
                        .shadow(color: i == ai ? id.hue.opacity(0.67) : .clear, radius: 5)
                        .rotationEffect(.degrees(a.rot))
                        .position(x: cx, y: 31 + a.drop + 3)
                        .opacity(open ? 0 : (i == ai ? 1 : 0.6))
                }

                // Open state: thumb + icons
                let t = L[ai]
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(Theme.wheelDot)
                    .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(Color.white.opacity(0.11), lineWidth: 1).mask(LinearGradient(colors: [.white, .clear], startPoint: .top, endPoint: .center)))
                    .shadow(color: .black.opacity(0.19), radius: 2.5, y: 1)
                    .frame(width: t.w, height: 56)
                    .rotationEffect(.degrees(t.rot))
                    .scaleEffect(open ? 1 : 0.6)
                    .position(x: t.left + t.w / 2, y: t.top + 28)
                    .opacity(open ? 1 : 0)

                ForEach(Array(ids.enumerated()), id: \.element) { i, id in
                    let p = L[i]
                    let isActive = i == ai
                    HStack(spacing: 8) {
                        Icon(d: id.icon, size: 24, color: isActive ? id.hue : Theme.muted, width: isActive ? 1.9 : 1.65)
                        if isActive {
                            Text(id.name).font(Fonts.body(15)).tracking(-0.3).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
                        }
                    }
                    .frame(width: p.w, height: 56)
                    .rotationEffect(.degrees(p.rot))
                    .scaleEffect(open ? 1 : 0.6)
                    .position(x: p.left + p.w / 2, y: p.top + 28)
                    .opacity(open ? 1 : 0)
                }
                if hint { TapRing().position(x: t.left + t.w / 2, y: t.top + 28) }
            }
            .frame(width: W, height: Wheel.height)
            .contentShape(Rectangle())
            .gesture(drag(W: W))
            .animation(.timingCurve(0.22, 0.9, 0.25, 1, duration: 0.36), value: open)
            .animation(.timingCurve(0.22, 0.9, 0.25, 1, duration: 0.32), value: active)
        }
        .frame(height: Wheel.height)
        .onChange(of: holdOpen, initial: true) { _, hold in
            if hold { open = true } else if !touching { open = false }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Routines")
        .accessibilityValue(active.name)
        .accessibilityAdjustableAction { dir in
            let i = ids.firstIndex(of: active) ?? 0
            let j = dir == .increment ? min(ids.count - 1, i + 1) : max(0, i - 1)
            pick(ids[j])
        }
        .accessibilityAction(named: "Insights") { onInsights(active) }
    }

    // MARK: Geometry

    private func arc(_ cx: CGFloat, W: CGFloat) -> (drop: CGFloat, rot: Double) {
        let d = cx - W / 2
        return (R - sqrt(R * R - d * d), Double(asin(d / R) * 180 / .pi))
    }

    /// Resting dots spread along the track, inset so the wider active dash at either end
    /// stays inside the arc's rounded caps.
    private func dotX(_ i: Int, W: CGFloat) -> CGFloat {
        let n = ids.count, inset: CGFloat = 42
        return n > 1 ? inset + CGFloat(i) * (W - inset * 2) / CGFloat(n - 1) : W / 2
    }

    private func arcPath(W: CGFloat) -> Path {
        var p = Path()
        let c = CGPoint(x: W / 2, y: topY + R)
        let dx = W / 2 - 34
        let a = asin(dx / R)
        p.addArc(center: c, radius: R, startAngle: .radians(-.pi / 2 - a), endAngle: .radians(-.pi / 2 + a), clockwise: false)
        return p
    }

    private struct Slot { var left: CGFloat; var w: CGFloat; var top: CGFloat; var rot: Double }

    private func layout(W: CGFloat, n: Int, ai: Int) -> [Slot] {
        let pad: CGFloat = 6, aw: CGFloat = 108
        let sw = n > 1 ? (W - pad * 2 - aw) / CGFloat(n - 1) : W - pad * 2
        var x = pad
        var out: [Slot] = []
        for i in 0..<n {
            let w = i == ai ? aw : sw
            let a = arc(x + w / 2, W: W)
            out.append(Slot(left: x, w: w, top: 6 + a.drop, rot: a.rot))
            x += w
        }
        return out
    }

    // MARK: Touch

    private func index(at x: CGFloat, W: CGFloat, even: Bool) -> Int {
        let n = ids.count
        if even { return max(0, min(n - 1, Int(x / W * CGFloat(n)))) }
        let L = layout(W: W, n: n, ai: ids.firstIndex(of: active) ?? 0)
        if x < L[0].left { return 0 }
        for (i, s) in L.enumerated() where x >= s.left && x < s.left + s.w { return i }
        return n - 1
    }

    private func drag(W: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { v in
                if !touching {
                    touching = true
                    moved = false
                    touched()
                    closeTask?.cancel(); closeTask = nil
                    wasOpen = open
                    if !open { open = true; Haptics.soft(0.5) }
                    let before = active
                    let id = ids[index(at: v.startLocation.x, W: W, even: !wasOpen)]
                    tapCandidate = wasOpen && id == before ? id : nil
                    pick(id)
                    return
                }
                if !moved && abs(v.translation.width) < 6 { return }
                moved = true
                tapCandidate = nil
                pick(ids[index(at: v.location.x, W: W, even: true)])
            }
            .onEnded { _ in
                let tap = !moved ? tapCandidate : nil
                touching = false; moved = false; tapCandidate = nil
                if let tap {
                    open = false
                    Haptics.soft(0.9)
                    onInsights(tap)
                    return
                }
                closeTask = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 1_400_000_000)
                    if !Task.isCancelled, !holdOpen { open = false }
                }
            }
    }

    private func pick(_ id: RoutineID) {
        guard id != active else { return }
        active = id
        Haptics.tick()
    }
}
