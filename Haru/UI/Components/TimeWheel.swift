import SwiftUI

/// Large, transparent Apple-style drum picker: hours and minutes (1-minute steps),
/// with inertia, a tick of haptics on every detent, and an AM/PM switch.
struct TimeWheel: View {
    /// Minutes since midnight.
    @Binding var minutes: Int

    var body: some View {
        let h24 = minutes / 60, m = minutes % 60
        VStack(spacing: 0) {
            ZStack {
                HStack(spacing: 0) {
                    if Format.uses24Hour {
                        // Where clocks run to 24 (de, fr, es, it, pt, zh…): 00–23, no AM/PM.
                        Drum(count: 24, value: Binding(
                            get: { h24 },
                            set: { h in minutes = h * 60 + m }),
                             label: { String(format: "%02d", $0) }, alignRight: true)
                    } else {
                        Drum(count: 12, value: Binding(
                            get: { (h24 % 12 + 11) % 12 },               // index 0 = "1"
                            set: { idx in minutes = Self.hour(from: h24, toIndex: idx) * 60 + m }),
                             label: { String($0 + 1) }, alignRight: true)
                    }
                    Drum(count: 60, value: Binding(
                        get: { m },
                        set: { v in minutes = h24 * 60 + v }),
                         label: { String(format: "%02d", $0) }, alignRight: false)
                }
                Text(":")
                    .font(Fonts.display(54, .ultraLight))
                    .foregroundStyle(Theme.soft)
                    .padding(.bottom, 10)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .frame(height: 260)
            // Rows past the drum's edge fade out instead of being cut by the tabs above.
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.16),
                                         .init(color: .black, location: 0.84), .init(color: .clear, location: 1)],
                                 startPoint: .top, endPoint: .bottom))

            if !Format.uses24Hour {
                HStack(spacing: 0) {
                    seg(L("AM"), on: h24 < 12) { if h24 >= 12 { minutes -= 720 } }
                    seg(L("PM"), on: h24 >= 12) { if h24 < 12 { minutes += 720 } }
                }
                .padding(4)
                .frame(width: 128, height: 44)
                .background(Capsule().fill(Theme.control))
                .overlay(TopHighlight(shape: Capsule(), opacity: 0.05))
                .padding(.top, 8)
            }
        }
    }

    /// The 24-hour hour after the hour drum moves to `idx` (0 = "1" … 11 = "12").
    /// Like the system picker, rolling past 11 ↔ 12 flips AM and PM, so 11 PM → 12 → 1 is 1 AM.
    nonisolated static func hour(from h24: Int, toIndex idx: Int) -> Int {
        let old = (h24 % 12 + 11) % 12
        var pm = h24 >= 12
        let forward = (idx - old + 12) % 12
        if forward != 0 && forward <= 6 {
            if (1...forward).contains((11 - old + 12) % 12) { pm.toggle() }
        } else if forward != 0 {
            if (1...(12 - forward)).contains((old - 10 + 12) % 12) { pm.toggle() }
        }
        return (idx + 1) % 12 + (pm ? 12 : 0)
    }

    private func seg(_ t: String, on: Bool, _ action: @escaping () -> Void) -> some View {
        Button { Haptics.tick(); action() } label: {
            Text(t).font(Fonts.body(15, .medium))
                .foregroundStyle(on ? Theme.inkOnLight : Theme.soft)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Capsule().fill(on ? AnyShapeStyle(Theme.primary) : AnyShapeStyle(Color.clear)))
                // The pill stays its drawn size; only the touch area reaches past it to 44pt.
                .contentShape(Rectangle().inset(by: -6))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .animation(.easeOut(duration: 0.2), value: on)
    }
}

/// One cylinder column.
private struct Drum: View {
    let count: Int
    @Binding var value: Int
    let label: (Int) -> String
    let alignRight: Bool

    @State private var pos: Double = 0
    @State private var dragStart: Double? = nil
    @State private var lastDetent = 0
    @State private var velocity: Double = 0
    @State private var lastSample: (pos: Double, t: TimeInterval) = (0, 0)
    @State private var glide: Task<Void, Never>? = nil
    @State private var spinning = false

    private let R: Double = 132
    private let step: Double = 24 * .pi / 180
    private var px: Double { R * step }

    var body: some View {
        GeometryReader { geo in
            let cy = geo.size.height / 2
            ZStack {
                ForEach(-3...3, id: \.self) { k in
                    let i = Int(pos.rounded()) + k
                    let th = (Double(i) - pos) * step
                    if abs(th) <= 1.4 {
                        let c = cos(th), a = abs(Double(i) - pos), lit = max(0, 1 - a)
                        Text(label(((i % count) + count) % count))
                            .font(Fonts.display(68, a < 0.5 ? .light : .ultraLight))
                            .tracking(-3)
                            .monospacedDigit()
                            .foregroundStyle(Theme.text)
                            .frame(width: 130, height: 90, alignment: alignRight ? .trailing : .leading)
                            .scaleEffect(x: 0.66 + 0.34 * lit, y: (0.66 + 0.34 * lit) * c, anchor: alignRight ? .trailing : .leading)
                            .opacity(pow(c, 3) * (0.3 + 0.7 * lit))
                            .blur(radius: spinning ? min(4, abs(velocity) * 0.1) : 0)
                            .position(x: alignRight ? geo.size.width - 12 - 65 : 12 + 65, y: cy + R * sin(th) - 4)
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { v in
                    let now = Date().timeIntervalSinceReferenceDate
                    if dragStart == nil {
                        glide?.cancel(); spinning = false
                        dragStart = pos; lastSample = (pos, now); velocity = 0
                    }
                    let p = (dragStart ?? pos) - Double(v.translation.height) / px
                    let dt = max(0.004, now - lastSample.t)
                    velocity = (p - lastSample.pos) / dt * 0.7 + velocity * 0.3
                    lastSample = (p, now)
                    set(p)
                }
                .onEnded { _ in
                    dragStart = nil
                    let idle = Date().timeIntervalSinceReferenceDate - lastSample.t
                    startGlide(idle > 0.09 ? 0 : max(-70, min(70, velocity)))
                })
        }
        .onAppear { pos = Double(value); lastDetent = value }
        .onChange(of: value) { _, v in
            // External change (e.g. AM/PM): jump unless we are the source.
            if dragStart == nil && glide == nil && ((Int(pos.rounded()) % count) + count) % count != v { pos = Double(v); lastDetent = v }
        }
        .accessibilityElement()
        .accessibilityLabel(alignRight ? L("Hour") : L("Minute"))
        .accessibilityValue(label(value))
        .accessibilityAdjustableAction { dir in
            let n = Int(pos.rounded()) + (dir == .increment ? 1 : -1)
            pos = Double(n); commit(n)
        }
    }

    private func set(_ p: Double) {
        pos = p
        let n = Int(p.rounded())
        if n != lastDetent { lastDetent = n; Haptics.tick(); commit(n) }
    }

    private func commit(_ n: Int) {
        let v = ((n % count) + count) % count
        if v != value { value = v }
    }

    private func startGlide(_ v0: Double) {
        glide?.cancel()
        var v = v0
        spinning = abs(v) > 2.2
        glide = Task { @MainActor in
            var target: Double? = abs(v) < 2.2 ? (pos + v * 0.12).rounded() : nil
            var last = Date().timeIntervalSinceReferenceDate
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 8_000_000)
                let now = Date().timeIntervalSinceReferenceDate
                let dt = min(0.04, now - last); last = now
                var p = pos
                if target == nil {
                    v *= exp(-dt * 1.9); p += v * dt
                    velocity = v
                    if abs(v) < 2.2 { target = (p + v * 0.12).rounded(); spinning = false }
                } else if let t = target {
                    let d = t - p
                    if abs(d) < 0.003 { set(t); break }
                    p += d * min(1, dt * 14)
                }
                set(p)
            }
            glide = nil
            spinning = false
        }
    }
}
