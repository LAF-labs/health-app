import SwiftUI
import HaruCore

struct RunScreen: View {
    @Environment(AppStore.self) private var store
    @State private var sheet = false
    @State private var addKm = 5.0
    @State private var addMin = 30
    /// How long ago the run ended, in minutes: 0 is now; back as far as two days, in 15-minute steps.
    @State private var endedAgo = 0
    @State private var toast: ToastItem? = nil
    @State private var list = false

    var body: some View {
        let day = store.today
        let km = store.runKm(day), secs = store.runSeconds(day), goal = store.settings.goals.runKm
        let runs = store.log(day).runs
        ZStack {
            PageLayout(
                bloom: RoutineID.run.bloom,
                statLeft: km > 0 ? "\(Format.duration(secs)) · \(Format.pace(secs, km)) /km" : L("No run yet"),
                // Runs logged by hand get a tappable count, so they can be removed later;
                // otherwise the source line says the distance comes from Apple Health.
                statRight: !runs.isEmpty
                    ? StatTrailing(icon: Glyph.clock, text: runs.count == 1 ? L("1 run") : L("\(runs.count) runs"), action: { list = true })
                    : store.healthSilent(.run) ? StatTrailing.healthLink
                    : store.settings.healthOn(.run) ? StatTrailing.health() : nil,
                hero: { RouteView(progress: km / max(0.1, goal)) },
                number: { HeroNumber(parts: [(Format.km(km), false), ("km", true)]) },
                sub: { subLine(L("of "), "\(Format.decimal(goal)) km", L(" goal")) },
                action: {
                    GlassButton(action: { sheet = true }) {
                        Icon(d: Glyph.plus, size: 21, color: Theme.text)
                        Text("Add run")
                    }
                })

            FloatingSheet(isPresented: $sheet) {
                VStack(alignment: .leading, spacing: 0) {
                    SheetTitle(title: L("Add run")) { sheet = false }
                        .onAppear { endedAgo = 0 }
                    // 0.1 km and 1 minute, so the run on the watch can be copied exactly; hold to run faster.
                    stepper(String(format: "%.1f km", locale: Format.locale, addKm), less: { addKm = max(0.1, ((addKm - 0.1) * 10).rounded() / 10) }, more: { addKm = min(60, ((addKm + 0.1) * 10).rounded() / 10) }, what: L("distance"))
                        .padding(.top, 10)
                    stepper(L("\(addMin) min"), less: { addMin = max(1, addMin - 1) }, more: { addMin = min(600, addMin + 1) }, what: L("time"))
                    stepper(endedText, size: 22, less: { endedAgo = min(2880, endedAgo + 15) }, more: { endedAgo = max(0, endedAgo - 15) }, what: L("Ended"))
                    Text("\(Format.pace(Double(addMin * 60), addKm)) /km")
                        .bodyStyle(Theme.muted).monospacedDigit()
                        .frame(maxWidth: .infinity)
                        .padding(.top, 14)
                    PrimaryButton(haptic: false, action: save) { Text("Add run") }
                        .padding(.top, 18)
                }
            }

            FloatingSheet(isPresented: $list) {
                VStack(alignment: .leading, spacing: 0) {
                    SheetTitle(title: L("Today")) { list = false }
                    EntryList(rows: runs.reversed().map { .init(id: $0.id, title: "\(Format.km($0.km)) km · \(Format.duration($0.seconds))", date: $0.date) }) { id in
                        if let r = runs.first(where: { $0.id == id }) { store.removeRun(r) }
                    }
                    .padding(.top, 24)
                }
            }
        }
        .toast($toast)
        .onChange(of: runs.count) { _, n in if n == 0 { list = false } }
    }

    /// When the run ended: "Today 7:30 AM", "Yesterday 11:45 PM".
    private var endedText: String {
        let end = store.clock.now.addingTimeInterval(-Double(endedAgo) * 60)
        let cal = store.calendar
        let h = cal.component(.hour, from: end), m = cal.component(.minute, from: end)
        let day = cal.isDate(end, inSameDayAs: store.clock.now) ? L("Today")
            : cal.isDate(end, inSameDayAs: cal.adding(.day, -1, to: store.clock.now)) ? L("Yesterday")
            : end.formatted(.dateTime.weekday(.abbreviated).locale(Format.locale))
        return "\(day) \(Format.ampm(h, m))"
    }

    private func stepper(_ value: String, size: CGFloat = 36, less: @escaping () -> Void, more: @escaping () -> Void, what: String) -> some View {
        HStack {
            RoundButton(icon: Glyph.minus, size: 44, iconSize: 20, color: Theme.text, solid: true, label: L("Less \(what)"), haptic: false) { Haptics.tick(); less() }
                .buttonRepeatBehavior(.enabled)
            Spacer()
            Text(value).font(Fonts.display(size)).tracking(size > 30 ? -1.2 : -0.5).monospacedDigit().foregroundStyle(Theme.text)
                .lineLimit(1).minimumScaleFactor(0.7)
                .contentTransition(.numericText())
                .animation(.snappy, value: value)
                .accessibilityLabel(what.prefix(1).uppercased() + what.dropFirst())
                .accessibilityValue(Format.spoken(value))
                .accessibilityAdjustableAction { d in Haptics.tick(); if d == .increment { more() } else { less() } }
            Spacer()
            RoundButton(icon: Glyph.plusSmall, size: 44, iconSize: 20, color: Theme.text, solid: true, label: L("More \(what)"), haptic: false) { Haptics.tick(); more() }
                .buttonRepeatBehavior(.enabled)
        }
        .frame(height: 76)
    }

    private func save() {
        let before = store.runKm(store.today), goal = store.settings.goals.runKm
        let run = store.addRun(km: addKm, seconds: Double(addMin * 60), at: store.clock.now.addingTimeInterval(-Double(endedAgo) * 60))
        sheet = false
        // Only a run that ended today can reach today's goal.
        let today = store.calendar.isDate(run.date, inSameDayAs: store.today)
        let reached = today && before < goal && before + addKm >= goal
        toast = ToastItem(text: reached ? L("Daily goal reached") : L("\(Format.km(addKm)) km added")) { [store] in store.removeRun(run) }
        if reached { Haptics.goal() } else { Haptics.success() }
    }
}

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
