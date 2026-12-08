import SwiftUI

/// Per-routine insights in a floating sheet; swipe sideways to move between routines.
struct InsightsSheet: View {
    @Environment(AppStore.self) private var store
    @Binding var isPresented: Bool
    @Binding var active: RoutineID
    @State private var dx: CGFloat = 0
    @State private var dy: CGFloat = 0

    var body: some View {
        let ids = store.enabledIDs
        let idx = max(0, ids.firstIndex(of: active) ?? 0)
        ZStack(alignment: .bottom) {
            if isPresented {
                Color(hex: 0x030713, alpha: 0x66)
                    .background(.ultraThinMaterial.opacity(0.5))
                    .ignoresSafeArea()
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
                        RoundButton(icon: Glyph.close, solid: true, label: "Close insights", haptic: false, reach: 10) { close() }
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
                    .gesture(DragGesture(minimumDistance: 10)
                        .onChanged { v in
                            if abs(v.translation.width) > abs(v.translation.height) {
                                let edge = (v.translation.width > 0 && idx == 0) || (v.translation.width < 0 && idx == ids.count - 1)
                                dx = v.translation.width * (edge ? 0.3 : 1)
                            } else { dy = max(0, v.translation.height) }
                        }
                        .onEnded { v in
                            let w = v.translation.width
                            if abs(w) > abs(v.translation.height) {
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
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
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
                .fill(RadialGradient(colors: [Color(hex: 0x182133, alpha: 0x80), .clear], center: .top, startRadius: 0, endRadius: 260))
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
                        Text(id.label).titleStyle()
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
                    Text(d.sub).bodyStyle(Theme.muted).padding(.top, 2).accessibilityHidden(true)

                    chart(d, width: W)
                        .frame(width: W, height: 200)
                        .padding(.top, 28)

                    HStack(spacing: 0) {
                        ForEach(week.indices, id: \.self) { i in
                            Text(week[i].formatted(.dateTime.weekday(.narrow)))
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
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("\(d.stats[i].1), \(Format.spoken(d.stats[i].0))")
                        }
                    }
                    .frame(width: W)
                    .padding(.top, 34)

                    strip(width: W).padding(.top, 22)
                    HStack {
                        Text("30 days")
                        Spacer()
                        Text("\(month.filter { $0 == 2 }.count) on goal")
                    }
                    .font(Fonts.body(13)).foregroundStyle(Theme.muted)
                    .frame(width: W)
                    .padding(.top, 8)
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
                    .stroke(Color(hex: 0xDCE8FF, alpha: 0x40), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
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
        .accessibilityLabel("\(id.label), last seven days")
    }

    private var month: [Int] {
        (0..<30).map { store.level(id, cal.adding(.day, $0 - 29, to: store.today)) }
    }

    private func strip(width W: CGFloat) -> some View {
        let lv = month
        return ZStack(alignment: .topLeading) {
            ForEach(0..<30, id: \.self) { i in
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(lv[i] == 2 ? id.hue : lv[i] == 1 ? id.hue.opacity(0.35) : Color(hex: 0xB7CCFF, alpha: 0x14))
                    .frame(width: 8, height: 24)
                    .offset(x: CGFloat(i) * (W - 8) / 29)
            }
        }
        .frame(width: W, height: 24, alignment: .leading)
        .accessibilityElement()
        .accessibilityLabel("Last 30 days, \(lv.filter { $0 == 2 }.count) on goal")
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
                hero: String(format: "%.1f", avg(v)), unit: "L", sub: "a day this week", goalY: 200 - g / top * 200,
                stats: [("\(v.filter { $0 >= g }.count) of 7", "Goal met"), (streak() == 1 ? "1 day" : "\(streak()) days", "Streak"), (String(format: "%.1f L", v.max() ?? 0), "Best day")],
                marks: { cw in
                    days.indices.map { i in Mark(x: cx(i, cw), y: 0, w: 30, h: 200, style: AnyShapeStyle(Color(hex: 0xB7CCFF, alpha: 0x0F))) } +
                    days.indices.filter { v[$0] > 0 }.map { i in
                        let h = max(30, v[i] / top * 200), met = v[i] >= g
                        return Mark(x: cx(i, cw), y: 200 - h, w: 30, h: h, style: AnyShapeStyle(LinearGradient(colors: [Color(hex: 0xBCD2FF), Color(hex: 0x5F8EF2)], startPoint: .top, endPoint: .bottom)), glow: met ? id.hue.opacity(0.33) : nil, opacity: met ? 1 : 0.5)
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
                hero: Format.hm(avg(has)), unit: "", sub: "a night this week", goalY: nil,
                stats: [(beds.isEmpty ? "–" : clock(avg(beds)), "Asleep"), (wakes.isEmpty ? "–" : clock(avg(wakes)), "Awake"), ("\(mins.filter { $0 >= goal }.count) of 7", "Goal met")],
                marks: { cw in
                    days.indices.compactMap { i in
                        guard let w = wins[i] else { return nil }
                        let a = sy(hrs(w.start, days[i])), b = sy(hrs(w.end, days[i])), met = mins[i] >= goal
                        return Mark(x: cx(i, cw), y: a, w: 22, h: max(22, b - a), style: AnyShapeStyle(LinearGradient(colors: [Color(hex: 0x5A50C4), Color(hex: 0xBDB4FF)], startPoint: .top, endPoint: .bottom)), glow: met ? id.hue.opacity(0.33) : nil, opacity: met ? 1 : 0.55)
                    }
                })
        case .walk:
            let v = days.map { store.steps($0) }
            let top = max(goal * 1.375, v.max() ?? 0)
            return PageData(
                hero: Format.int(avg(v)), unit: "steps", sub: "a day this week", goalY: 200 - goal / top * 200,
                stats: [("\(v.filter { $0 >= goal }.count) of 7", "Goal met"), (Format.int(v.max() ?? 0), "Best day"), (Format.int(v.reduce(0, +)), "Total")],
                marks: { cw in
                    days.indices.map { i in
                        let h = max(30, v[i] / top * 200), met = v[i] >= goal
                        return Mark(x: cx(i, cw), y: 200 - h, w: 30, h: h, style: AnyShapeStyle(LinearGradient(colors: [Color(hex: 0xC9F5E2), Color(hex: 0x4FBF96)], startPoint: .top, endPoint: .bottom)), glow: met ? id.hue.opacity(0.33) : nil, opacity: v[i] <= 0 ? 0.15 : met ? 1 : 0.5)
                    }
                })
        case .run:
            let v = days.map { store.runKm($0) }, secs = days.map { store.runSeconds($0) }
            let top = max(goal * 1.5, v.max() ?? 0), total = v.reduce(0, +), totalS = secs.reduce(0, +)
            let n = v.filter { $0 > 0 }.count
            return PageData(
                hero: Format.km(total), unit: "km", sub: "this week", goalY: 200 - goal / top * 200,
                stats: [(Format.hm(totalS / 60), "Time"), (Format.pace(totalS, total), "Pace /km"), ("\(n) run\(n == 1 ? "" : "s")", "This week")],
                marks: { cw in
                    days.indices.map { i in
                        if v[i] <= 0 { return Mark(x: cx(i, cw), y: 194, w: 6, h: 6, style: AnyShapeStyle(Color(hex: 0xB7CCFF, alpha: 0x40))) }
                        let h = max(30, v[i] / top * 200), met = v[i] >= goal
                        return Mark(x: cx(i, cw), y: 200 - h, w: 30, h: h, style: AnyShapeStyle(LinearGradient(colors: [Color(hex: 0xD2F5FB), Color(hex: 0x3FB4D0)], startPoint: .top, endPoint: .bottom)), glow: met ? id.hue.opacity(0.33) : nil, opacity: met ? 1 : 0.5)
                    }
                })
        case .workout:
            let v = days.map { store.workoutMinutes($0) }
            return PageData(
                hero: "\(Int(avg(v).rounded()))", unit: "min", sub: "a day this week", goalY: nil,
                stats: [({ let n = v.filter { $0 > 0 }.count; return n == 1 ? "1 session" : "\(n) sessions" }(), "This week"), ("\(v.filter { $0 >= goal }.count) of 7", "Goal met"), ("\(Int(v.max() ?? 0)) min", "Longest")],
                marks: { cw in
                    days.indices.map { i in Mark(x: cx(i, cw), y: 80, w: 40, h: 40, style: AnyShapeStyle(Color.clear), ring: Color(hex: 0xFF8F9C, alpha: 0x40)) } +
                    days.indices.filter { v[$0] > 0 }.map { i in
                        let d = max(14, 40 * sqrt(v[i] / goal))
                        return Mark(x: cx(i, cw), y: 100 - d / 2, w: d, h: d, style: AnyShapeStyle(RadialGradient(colors: [Color(hex: 0xFFF1F1), Color(hex: 0xFFA3AB), Color(hex: 0xE8485C), Color(hex: 0x8A1A2C)], center: UnitPoint(x: 0.36, y: 0.3), startRadius: 0, endRadius: d * 0.6)), glow: Color(hex: 0xE8485C, alpha: 0x66), opacity: v[i] >= goal ? 1 : 0.8)
                    }
                })
        case .routine:
            let habits = Array(store.settings.habits.prefix(6))
            let done = days.map { store.log($0).habitsDone }
            let n = max(1, habits.count)
            let total = days.reduce(0) { $0 + store.habitsDone($1) }
            let pct = habits.isEmpty ? 0 : Int((Double(total) / Double(7 * habits.count) * 100).rounded())
            let most = habits.max { a, b in done.filter { $0.contains(a.id) }.count < done.filter { $0.contains(b.id) }.count }
            let rowH = min(48, 200 / CGFloat(n))
            // Sit the dot grid on the chart's floor so a short list does not leave a gap above the weekdays.
            let top = max(17, 200 - CGFloat(n) * rowH + (rowH - 22) / 2)
            return PageData(
                hero: "\(pct)", unit: "%", sub: "done this week", goalY: nil,
                stats: [("\(days.filter { store.level(.routine, $0) == 2 }.count) of 7", "Perfect days"), (streak() == 1 ? "1 day" : "\(streak()) days", "Perfect streak"), (most?.name ?? "–", "Most kept")],
                marks: { cw in
                    days.indices.flatMap { i in
                        habits.indices.map { k in
                            let on = done[i].contains(habits[k].id)
                            return Mark(x: cx(i, cw), y: top + CGFloat(k) * rowH, w: 22, h: 22, style: AnyShapeStyle(on ? Color(hex: 0xEEF4FF) : Color.clear), glow: on ? Color(hex: 0xD5E5FF, alpha: 0x55) : nil, ring: on ? nil : Color(hex: 0xC3D6FF, alpha: 0x47))
                        }
                    }
                })
        }
    }

    private func avg(_ a: [Double]) -> Double { a.isEmpty ? 0 : a.reduce(0, +) / Double(a.count) }

    private func clock(_ hoursFromMidnight: Double) -> String {
        let t = Int(((hoursFromMidnight + 24).truncatingRemainder(dividingBy: 24) * 60).rounded())
        let h = t / 60 % 12 == 0 ? 12 : t / 60 % 12
        return "\(h):\(String(format: "%02d", t % 60)) \(t / 60 < 12 ? "AM" : "PM")"
    }

    /// Days in a row the goal was met, counting back from today (or yesterday if today is still open).
    private func streak() -> Int {
        var d = store.today
        if store.level(id, d) != 2 { d = cal.adding(.day, -1, to: d) }
        var n = 0
        while store.level(id, d) == 2 && n < 3650 { n += 1; d = cal.adding(.day, -1, to: d) }
        return n
    }
}
