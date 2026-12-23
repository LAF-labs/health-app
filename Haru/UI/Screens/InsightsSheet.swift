import SwiftUI
import HaruCore

/// Per-routine insights in a floating sheet; swipe sideways to move between routines.
struct InsightsSheet: View {
    @Environment(AppStore.self) private var store
    @Binding var isPresented: Bool
    @Binding var active: RoutineID
    @State private var dx: CGFloat = 0
    @State private var dy: CGFloat = 0
    /// Which way the current drag goes, fixed by its first movement so a slow drag never flips axis.
    @State private var horizontal: Bool?

    var body: some View {
        let ids = store.enabledIDs
        let idx = max(0, ids.firstIndex(of: active) ?? 0)
        ZStack(alignment: .bottom) {
            if isPresented {
                Theme.insightsScrim
                    .background(.ultraThinMaterial.opacity(0.5))
                    .ignoresSafeArea()
                    .bleedSideways()
                    .onTapGesture { close() }
                    .transition(.opacity)
                    .accessibilityHidden(true)

                GeometryReader { geo in
                    // Laid out for a 720 pt sheet; shorter phones get the same layout scaled to fit.
                    let k = min(1, geo.size.height / Self.designHeight)
                    let W = geo.size.width / k
                    ZStack(alignment: .topTrailing) {
                        HStack(spacing: 0) {
                            ForEach(ids) { id in
                                InsightPage(id: id).frame(width: W).accessibilityHidden(id != active)
                            }
                        }
                        .offset(x: -CGFloat(idx) * W + dx / k)
                        .frame(width: W, alignment: .leading)

                        // Drawn at 36 like the original; the reach keeps it 44pt+ even when the sheet is scaled down (SE).
                        RoundButton(icon: Glyph.close, solid: true, label: L("Close insights"), haptic: false, reach: 10) { close() }
                            .padding(.top, 44).padding(.trailing, Theme.margin)

                        HStack(spacing: 8) {
                            ForEach(Array(ids.enumerated()), id: \.element) { i, id in
                                Capsule().fill(id.hue).frame(width: i == idx ? 20 : 6, height: 6)
                                    .opacity(i == idx ? 1 : 0.5)
                                    .shadow(color: i == idx ? id.hue.opacity(0.67) : .clear, radius: 5)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .padding(.bottom, 54)
                        .accessibilityHidden(true)
                    }
                    .frame(width: W, height: geo.size.height / k)
                    .scaleEffect(k, anchor: .topLeading)
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                    .background(SheetBackground())
                    .clipShape(RoundedRectangle(cornerRadius: 48, style: .continuous))
                    .overlay(alignment: .top) { Capsule().fill(Color.white.opacity(0.15)).frame(width: 36, height: 5).padding(.top, 13) }
                    .contentShape(Rectangle())
                    // Global space: the sheet moves under the finger, so local translations would feed
                    // back into themselves and shake on a slow drag.
                    .gesture(DragGesture(minimumDistance: 10, coordinateSpace: .global)
                        .onChanged { v in
                            if horizontal == nil { horizontal = abs(v.translation.width) > abs(v.translation.height) }
                            if horizontal == true {
                                let edge = (v.translation.width > 0 && idx == 0) || (v.translation.width < 0 && idx == ids.count - 1)
                                dx = v.translation.width * (edge ? 0.3 : 1)
                            } else { dy = max(0, v.translation.height) }
                        }
                        .onEnded { v in
                            let w = v.translation.width
                            let wasHorizontal = horizontal ?? (abs(w) > abs(v.translation.height))
                            horizontal = nil
                            if wasHorizontal {
                                var next = idx
                                if w < -60 || v.predictedEndTranslation.width < -200 { next = min(ids.count - 1, idx + 1) }
                                else if w > 60 || v.predictedEndTranslation.width > 200 { next = max(0, idx - 1) }
                                if next != idx { Haptics.tick() }
                                withAnimation(Theme.ease) { active = ids[next]; dx = 0; dy = 0 }
                            } else if v.translation.height > 90 || v.predictedEndTranslation.height > 240 {
                                close()
                            } else {
                                withAnimation(Theme.ease) { dx = 0; dy = 0 }
                            }
                        })
                }
                .frame(height: Self.sheetHeight)
                .padding(.horizontal, Theme.sheetInset)
                .padding(.bottom, Theme.sheetInset)
                .offset(y: dy)
                .transition(.move(edge: .bottom))
                .accessibilityElement(children: .contain)
                .accessibilityAddTraits(.isModal)
                .accessibilityAction(.escape) { close() }
                .accessibilityAction(named: "Next routine") { step(1, ids, idx) }
                .accessibilityAction(named: "Previous routine") { step(-1, ids, idx) }
            }
        }
        .ignoresSafeArea(edges: .bottom)
        .animation(Theme.ease, value: isPresented)
    }

    private static let designHeight: CGFloat = 720
    /// Leaves 120 pt above the sheet where there is room; short phones (SE) give some of it back.
    private static var sheetHeight: CGFloat {
        let h = UIScreen.main.bounds.height
        return min(designHeight, h - (h - 120 < designHeight * 0.9 ? 60 : 120))
    }

    private func step(_ by: Int, _ ids: [RoutineID], _ idx: Int) {
        let next = max(0, min(ids.count - 1, idx + by))
        guard next != idx else { return }
        Haptics.tick()
        withAnimation(Theme.ease) { active = ids[next] }
    }

    private func close() {
        Haptics.soft(0.5)
        isPresented = false
        dx = 0
        dy = 0
    }
}

struct SheetBackground: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 48, style: .continuous).fill(.ultraThinMaterial)
            RoundedRectangle(cornerRadius: 48, style: .continuous).fill(Theme.sheet)
            RoundedRectangle(cornerRadius: 48, style: .continuous)
                .fill(RadialGradient(colors: [Theme.sheetGlow, .clear], center: .top, startRadius: 0, endRadius: 260))
            RoundedRectangle(cornerRadius: 48, style: .continuous).strokeBorder(Color.white.opacity(0.07), lineWidth: 1)
            TopHighlight(shape: RoundedRectangle(cornerRadius: 48, style: .continuous), opacity: 0.10)
        }
    }
}

// MARK: One routine

private struct Mark: Identifiable {
    let id = UUID()
    var x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat
    var style: AnyShapeStyle
    var glow: Color? = nil
    var ring: Color? = nil
    var opacity: Double = 1
}

struct InsightPage: View {
    @Environment(AppStore.self) private var store
    let id: RoutineID
    /// On the tour: without the 30-day strip, for a shorter sheet.
    var brief = false

    private var cal: Calendar { Calendar.current }
    private var week: [Date] { (0..<7).map { cal.adding(.day, $0 - 6, to: store.today) } }

    var body: some View {
        let d = data()
        GeometryReader { geo in
            let W = geo.size.width - Theme.margin * 2
            ZStack(alignment: .topLeading) {
                Ellipse().fill(id.hue).frame(width: 300, height: 240).blur(radius: 80).opacity(0.1)
                    .position(x: geo.size.width / 2, y: 310)

                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 10) {
                        Icon(d: id.icon, size: 26, color: id.hue, width: 1.8)
                        Text(id.name).titleStyle()
                    }
                    .frame(height: 44)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, 40)

                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(d.hero).font(Fonts.display(64)).tracking(-3).monospacedDigit().foregroundStyle(Theme.text)
                        if !d.unit.isEmpty { Text(d.unit).font(Fonts.display(26)).tracking(-0.8).foregroundStyle(Theme.muted) }
                    }
                    .frame(height: 70)
                    .padding(.top, 14)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Format.spoken("\(d.hero) \(d.unit) \(d.sub)"))
                    Text(d.sub).bodyStyle(Theme.muted).lineLimit(1).minimumScaleFactor(0.7).padding(.top, 2).accessibilityHidden(true)

                    chart(d, width: W)
                        .frame(width: W, height: 200)
                        .padding(.top, 28)

                    HStack(spacing: 0) {
                        ForEach(week.indices, id: \.self) { i in
                            Text(week[i].formatted(.dateTime.weekday(.narrow).locale(Format.locale)))
                                .font(Fonts.body(13, i == 6 ? .semibold : .regular))
                                .foregroundStyle(i == 6 ? Theme.text : Theme.muted)
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .frame(width: W, height: 20)
                    .padding(.top, 10)
                    .accessibilityHidden(true)

                    HStack(alignment: .top, spacing: 0) {
                        ForEach(d.stats.indices, id: \.self) { i in
                            VStack(alignment: .leading, spacing: 0) {
                                Text(d.stats[i].0).font(Fonts.display(22)).tracking(-0.6).monospacedDigit().foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
                                Text(d.stats[i].1).font(Fonts.body(13)).foregroundStyle(Theme.muted)
                                    .lineLimit(1).minimumScaleFactor(0.7)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("\(d.stats[i].1), \(Format.spoken(d.stats[i].0))")
                        }
                    }
                    .frame(width: W)
                    .padding(.top, 34)

                    if !brief {
                        strip(width: W).padding(.top, 22)
                        HStack {
                            Text("30 days")
                            Spacer()
                            Text("\(month.filter { $0 == .met }.count) on goal")
                        }
                        .font(Fonts.body(13)).foregroundStyle(Theme.muted)
                        .frame(width: W)
                        .padding(.top, 8)
                    }
                }
                .padding(.horizontal, Theme.margin)
            }
        }
    }

    // MARK: Chart

    private func chart(_ d: PageData, width W: CGFloat) -> some View {
        let cw = W / 7
        return ZStack(alignment: .topLeading) {
            if let g = d.goalY {
                Path { p in p.move(to: CGPoint(x: 0, y: g)); p.addLine(to: CGPoint(x: W, y: g)) }
                    .stroke(Theme.goalLine, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
            ForEach(d.marks(cw)) { m in
                ZStack {
                    RoundedRectangle(cornerRadius: min(m.w, m.h) / 2, style: .continuous).fill(m.style)
                    if let r = m.ring { RoundedRectangle(cornerRadius: min(m.w, m.h) / 2, style: .continuous).strokeBorder(r, lineWidth: 1.5) }
                }
                .frame(width: m.w, height: m.h)
                .shadow(color: m.glow ?? .clear, radius: 8)
                .opacity(m.opacity)
                .position(x: m.x, y: m.y + m.h / 2)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(L("\(id.name), last seven days"))
    }

    private var month: [Level] {
        (0..<30).map { store.level(id, cal.adding(.day, $0 - 29, to: store.today)) }
    }

    private func strip(width W: CGFloat) -> some View {
        let lv = month
        return ZStack(alignment: .topLeading) {
            ForEach(0..<30, id: \.self) { i in
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(lv[i] == .met ? id.hue : lv[i] == .some ? id.hue.opacity(0.35) : Theme.track)
                    .frame(width: 8, height: 24)
                    .offset(x: CGFloat(i) * (W - 8) / 29)
            }
        }
        .frame(width: W, height: 24, alignment: .leading)
        .accessibilityElement()
        .accessibilityLabel(L("Last 30 days, \(lv.filter { $0 == .met }.count) on goal"))
    }

    // MARK: Data

    fileprivate struct PageData {
        var hero: String
        var unit: String
        var sub: String
        var goalY: CGFloat?
        var stats: [(String, String)]
        var marks: (CGFloat) -> [Mark]
    }

    private func data() -> PageData {
        let days = week
        func cx(_ i: Int, _ cw: CGFloat) -> CGFloat { (CGFloat(i) + 0.5) * cw }
        let goal = store.goal(id)
        switch id {
        case .water:
            let v = days.map { Double(store.waterML($0)) / 1000 }
            let g = goal / 1000, top = max(g * 1.2, v.max() ?? 0)
            return PageData(
                hero: String(format: "%.1f", locale: Format.locale, counted(v, days)), unit: "L", sub: L("a day, last 7 days"), goalY: 200 - g / top * 200,
                stats: [(L("\(v.filter { $0 >= g }.count) of 7"), L("Goal met")), (streak() == 1 ? L("1 day") : L("\(streak()) days"), L("Streak")), (String(format: "%.1f L", locale: Format.locale, v.max() ?? 0), L("Best day"))],
                marks: { cw in
                    days.indices.map { i in Mark(x: cx(i, cw), y: 0, w: 30, h: 200, style: AnyShapeStyle(Theme.chartColumn)) } +
                    days.indices.filter { v[$0] > 0 }.map { i in
                        let h = max(30, v[i] / top * 200), met = v[i] >= g
                        return Mark(x: cx(i, cw), y: 200 - h, w: 30, h: h, style: AnyShapeStyle(Theme.Chart.water), glow: met ? id.hue.opacity(0.33) : nil, opacity: met ? 1 : 0.5)
                    }
                })
        case .sleep:
            let wins = days.map { store.sleep($0) }
            let mins = days.map { store.sleepMinutes($0) }
            // Wall-clock hours from that day's midnight (negative the evening before), right on DST days too.
            func hrs(_ d: Date, _ day: Date) -> Double {
                let c = cal.dateComponents([.hour, .minute], from: d)
                let t = Double(c.hour ?? 0) + Double(c.minute ?? 0) / 60
                return d < day ? t - 24 : t
            }
            let beds = days.indices.compactMap { i in wins[i].map { hrs($0.start, days[i]) } }
            let wakes = days.indices.compactMap { i in wins[i].map { hrs($0.end, days[i]) } }
            func sy(_ t: Double) -> CGFloat { CGFloat((max(-4, min(11, t)) + 2) / 13 * 200) }
            let has = mins.filter { $0 > 0 }
            return PageData(
                hero: Format.hm(avg(has)), unit: "", sub: L("a night, last 7 days"), goalY: nil,
                stats: [(beds.isEmpty ? "–" : clock(avg(beds)), L("Asleep")), (wakes.isEmpty ? "–" : clock(avg(wakes)), L("Awake")), (L("\(mins.filter { $0 >= goal }.count) of 7"), L("Goal met"))],
                marks: { cw in
                    days.indices.compactMap { i in
                        guard let w = wins[i] else { return nil }
                        let a = sy(hrs(w.start, days[i])), b = sy(hrs(w.end, days[i])), met = mins[i] >= goal
                        return Mark(x: cx(i, cw), y: a, w: 22, h: max(22, b - a), style: AnyShapeStyle(Theme.Chart.sleep), glow: met ? id.hue.opacity(0.33) : nil, opacity: met ? 1 : 0.55)
                    }
                })
        case .walk:
            let v = days.map { store.steps($0) }
            let top = max(goal * 1.375, v.max() ?? 0)
            return PageData(
                hero: Format.int(counted(v, days)), unit: L("steps"), sub: L("a day, last 7 days"), goalY: 200 - goal / top * 200,
                stats: [(L("\(v.filter { $0 >= goal }.count) of 7"), L("Goal met")), (Format.int(v.max() ?? 0), L("Best day")), (Format.int(v.reduce(0, +)), L("Total"))],
                marks: { cw in
                    days.indices.map { i in
                        let h = max(30, v[i] / top * 200), met = v[i] >= goal
                        return Mark(x: cx(i, cw), y: 200 - h, w: 30, h: h, style: AnyShapeStyle(Theme.Chart.walk), glow: met ? id.hue.opacity(0.33) : nil, opacity: v[i] <= 0 ? 0.15 : met ? 1 : 0.5)
                    }
                })
        case .run:
            let v = days.map { store.runKm($0) }, secs = days.map { store.runSeconds($0) }
            let top = max(goal * 1.5, v.max() ?? 0), total = v.reduce(0, +), totalS = secs.reduce(0, +)
            let n = v.filter { $0 > 0 }.count
            return PageData(
                hero: Format.km(total), unit: "km", sub: L("last 7 days"), goalY: 200 - goal / top * 200,
                stats: [(Format.hm(totalS / 60), L("Time")), (Format.pace(totalS, total), L("Pace /km")), (n == 1 ? L("1 run") : L("\(n) runs"), L("7 days"))],
                marks: { cw in
                    days.indices.map { i in
                        if v[i] <= 0 { return Mark(x: cx(i, cw), y: 194, w: 6, h: 6, style: AnyShapeStyle(Theme.emptyDot)) }
                        let h = max(30, v[i] / top * 200), met = v[i] >= goal
                        return Mark(x: cx(i, cw), y: 200 - h, w: 30, h: h, style: AnyShapeStyle(Theme.Chart.run), glow: met ? id.hue.opacity(0.33) : nil, opacity: met ? 1 : 0.5)
                    }
                })
        case .workout:
            let v = days.map { store.workoutMinutes($0) }
            return PageData(
                hero: "\(Int(counted(v, days).rounded()))", unit: L("min"), sub: L("a day, last 7 days"), goalY: nil,
                stats: [({ let n = v.filter { $0 > 0 }.count; return n == 1 ? L("1 session") : L("\(n) sessions") }(), L("7 days")), (L("\(v.filter { $0 >= goal }.count) of 7"), L("Goal met")), (L("\(Int(v.max() ?? 0)) min"), L("Longest"))],
                marks: { cw in
                    days.indices.map { i in Mark(x: cx(i, cw), y: 80, w: 40, h: 40, style: AnyShapeStyle(Color.clear), ring: Theme.heartRing) } +
                    days.indices.filter { v[$0] > 0 }.map { i in
                        let d = max(14, 40 * sqrt(v[i] / goal))
                        return Mark(x: cx(i, cw), y: 100 - d / 2, w: d, h: d, style: AnyShapeStyle(RadialGradient(colors: Theme.Chart.heart, center: UnitPoint(x: 0.36, y: 0.3), startRadius: 0, endRadius: d * 0.6)), glow: Theme.heartGlow, opacity: v[i] >= goal ? 1 : 0.8)
                    }
                })
        case .routine:
            let habits = store.settings.habits
            let done = days.map { store.log($0).habitsDone }
            let n = max(1, habits.count)
            let total = days.reduce(0) { $0 + store.habitsDone($1) }
            let pct = habits.isEmpty ? 0 : Int((Double(total) / Double(7 * habits.count) * 100).rounded())
            // Nothing kept this week: no "most kept" to name.
            let most = habits.max { a, b in done.filter { $0.contains(a.id) }.count < done.filter { $0.contains(b.id) }.count }
                .flatMap { h in done.contains { $0.contains(h.id) } ? h : nil }
            let rowH = min(48, 200 / CGFloat(n))
            // Sit the dot grid on the chart's floor so a short list does not leave a gap above the weekdays.
            // Up to eight rows fit the chart's 200 pt: dots shrink a little past six.
            let dot = min(22, rowH - 4)
            let top = 200 - CGFloat(n) * rowH + (rowH - dot) / 2
            return PageData(
                hero: "\(pct)", unit: "%", sub: L("done, last 7 days"), goalY: nil,
                stats: [(L("\(days.filter { store.level(.routine, $0) == .met }.count) of 7"), L("Perfect days")), (streak() == 1 ? L("1 day") : L("\(streak()) days"), L("Perfect streak")), (most?.displayName ?? "–", L("Most kept"))],
                marks: { cw in
                    days.indices.flatMap { i in
                        habits.indices.map { k in
                            let on = done[i].contains(habits[k].id)
                            return Mark(x: cx(i, cw), y: top + CGFloat(k) * rowH, w: dot, h: dot, style: AnyShapeStyle(on ? Theme.checkFill : Color.clear), glow: on ? Theme.checkGlowSoft : nil, ring: on ? nil : Theme.checkRingFaint)
                        }
                    }
                })
        }
    }

    private func avg(_ a: [Double]) -> Double { Stats.mean(a) }

    /// The average over the days that count: none from before the person started, and today only once
    /// it has something, so a first week or a fresh morning does not drag the number down.
    private func counted(_ v: [Double], _ days: [Date]) -> Double {
        let first = store.firstDay
        let kept = days.indices.filter { days[$0] >= first && (days[$0] < store.today || v[$0] > 0) }.map { v[$0] }
        return Stats.mean(kept)
    }

    private func clock(_ hoursFromMidnight: Double) -> String {
        let t = Int(((hoursFromMidnight + 24).truncatingRemainder(dividingBy: 24) * 60).rounded()) % 1440
        return Format.ampm(t / 60, t % 60)
    }

    /// Days in a row the goal was met, counting back from today (or yesterday if today is still open).
    private func streak() -> Int {
        Stats.streak(today: store.today, calendar: cal) { store.level(id, $0) == .met }
    }
}
