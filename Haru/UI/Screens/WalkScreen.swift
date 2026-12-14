import SwiftUI
import HaruCore

struct WalkScreen: View {
    @Environment(AppStore.self) private var store
    @State private var bump = -1

    var body: some View {
        let steps = store.steps(store.today), goal = Double(store.settings.goals.steps)
        PageLayout(
            bloom: RoutineID.walk.bloom,
            statLeft: steps >= goal ? L("Goal reached") : L("\(Format.int(goal - steps)) to go"),
            // Steps only come from Apple Health: say so when it is switched off rather than show a silent 0.
            statRight: !store.settings.healthOn(.walk) ? StatTrailing.health(L("Apple Health off"))
                : store.healthSilent(.walk) ? StatTrailing.healthLink : StatTrailing.health(),
            hero: { footprints(lit: steps / max(1, goal) * 8) },
            number: { HeroNumber(parts: [(Format.int(steps), false)]) },
            sub: { subLine(L("of "), L("\(Format.int(goal)) steps"), "") },
            action: { Color.clear })
    }

    private func footprints(lit: Double) -> some View {
        GeometryReader { geo in
            let s = min(geo.size.width / 354, geo.size.height / 340)
            ZStack(alignment: .topLeading) {
                Ellipse().fill(Theme.walkBloom).frame(width: 200 * s, height: 220 * s).blur(radius: 70 * s).opacity(0.14)
                    .position(x: 177 * s, y: 170 * s)
                ForEach(0..<8, id: \.self) { i in
                    let side: Double = i % 2 == 1 ? 1 : -1
                    let sway = sin(Double(i) * 0.62) * 46
                    let k = max(0, min(1, lit - Double(i)))
                    let rot = atan2(cos(Double(i) * 0.62) * 46 * 0.62, 38) * 180 / .pi + side * 7
                    Footprint()
                        .fill(k > 0 ? Theme.stepLit : Theme.stepDim)
                        .frame(width: 26 * s, height: 37 * s)
                        .shadow(color: k > 0 ? Theme.stepGlow : .clear, radius: (4 + 8 * k) * s / 2)
                        .opacity(k > 0 ? 0.35 + 0.65 * k : 0.1)
                        .rotationEffect(.degrees(rot))
                        .scaleEffect(bump == i ? 1.18 : 1)
                        .position(x: (177 + side * 24 + sway) * s, y: (286 - Double(i) * 38 + 18.5) * s)
                        .animation(.timingCurve(0.3, 1.6, 0.4, 1, duration: 0.5), value: bump)
                        .animation(.easeOut(duration: 0.4), value: k)
                }
            }
            .frame(width: 354 * s, height: 340 * s)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
            .contentShape(Rectangle())
            .onTapGesture {
                let i = max(0, min(7, Int(ceil(lit)) - 1))
                bump = i
                Haptics.tap()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) { Haptics.tap() }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { bump = -1 }
            }
        }
        .accessibilityHidden(true)
    }
}

/// One footprint (sole + heel), 24×34 viewBox from the canvas.
struct Footprint: Shape {
    func path(in rect: CGRect) -> Path {
        let p = SVGPath.parse("M12 1c5 0 8 4.5 8 10.2 0 4-2 6.3-2.4 9.8H6.4C6 17.5 4 15.2 4 11.2 4 5.5 7 1 12 1ZM6.5 24h11v3.5a5.5 5.5 0 0 1-11 0Z")
        return p.applying(CGAffineTransform(scaleX: rect.width / 24, y: rect.height / 34).translatedBy(x: rect.minX, y: rect.minY))
    }
}
