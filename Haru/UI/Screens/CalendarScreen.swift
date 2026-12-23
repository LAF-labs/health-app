import SwiftUI
import HaruCore

/// Month summary: one achievement ring per day, routine filter rows below,
/// swipe sideways for other months, tap a day for its details.
struct CalendarScreen: View {
    static var weekdayLetters: [String] {
        var c = Calendar(identifier: .gregorian); c.locale = Format.locale
        let s = c.veryShortStandaloneWeekdaySymbols
        let first = Calendar.current.firstWeekday - 1
        return Array(s[first...] + s[..<first])
    }
    @Environment(AppStore.self) private var store
    @Environment(\.ringsShown) private var ringsShown
    @Binding var monthOffset: Int
    @State private var filter: RoutineID? = nil
    @State private var drag: CGFloat = 0
    /// A sideways swipe is under way or just ended: the day under the finger must not also open.
    @State private var swiping = false
    @State private var swipeEnded = Date.distantPast
    @State private var selectedDay: Date? = nil
    @State private var daySheet = false

    private var cal: Calendar { Calendar.current }
    /// A week's row. The tour's words need the room on a short phone (iPhone SE).
    private var rowHeight: CGFloat { ringsShown != nil && UIScreen.main.bounds.height < 700 ? 47 : 58 }

    var body: some View {
        let month = monthStart(monthOffset)
        let ids = store.enabledIDs
        ZStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    Color.clear.frame(height: 59)
                    content(month: month, ids: ids)
                        .offset(x: drag)
                        .opacity(1 - min(0.7, abs(drag) / 300))
                        .padding(.horizontal, Theme.margin)
                    Color.clear.frame(height: 56)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            // Rows fade out under the month title when the list scrolls (short phones).
            .mask {
                VStack(spacing: 0) {
                    Color.clear.frame(height: 48)
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 12)
                    Color.black
                }
            }
            .simultaneousGesture(
                DragGesture(minimumDistance: 14)
                    .onChanged { v in
                        guard abs(v.translation.width) > abs(v.translation.height) else { return }
                        swiping = true
                        let edge = (v.translation.width < 0 && monthOffset == 0) || (v.translation.width > 0 && monthOffset <= minOffset)
                        drag = v.translation.width * (edge ? 0.3 : 1)
                    }
                    .onEnded { v in
                        if swiping { swipeEnded = Date() }
                        swiping = false
                        let w = v.translation.width
                        var next = monthOffset
                        if abs(w) > abs(v.translation.height) {
                            let p = v.predictedEndTranslation.width
                            if w < -60 || p < -200 { next = min(0, monthOffset + 1) } else if w > 60 || p > 200 { next = max(minOffset, monthOffset - 1) }
                        }
                        if next != monthOffset { Haptics.tick() }
                        withAnimation(Theme.ease) { monthOffset = next; drag = 0 }
                    })
            // VoiceOver: three-finger swipe or the actions menu change the month.
            .accessibilityScrollAction { edge in
                if edge == .trailing { stepMonth(1) } else if edge == .leading { stepMonth(-1) }
            }
            .accessibilityAction(named: "Previous month") { stepMonth(-1) }
            .accessibilityAction(named: "Next month") { stepMonth(1) }

            FloatingSheet(isPresented: $daySheet, dragFromContent: true) {
                if let d = selectedDay { DayDetail(day: d, ids: ids, step: stepDay) }
            }
        }
    }

    // MARK: Month grid

    private func content(month: Date, ids: [RoutineID]) -> some View {
        let shown = filter.map { [$0] } ?? ids
        let hue = filter?.hue ?? Theme.allRoutines
        let days = (cal.range(of: .day, in: .month, for: month)?.count ?? 30)
        // The week starts where the person's region starts it (Sunday in the US and Japan, Monday in Korea's ISO setting…).
        let firstCol = (cal.component(.weekday, from: month) - cal.firstWeekday + 7) % 7
        let perfect = (1...days).filter { d in
            let date = day(month, d)
            return date <= store.today && fraction(date, shown) >= 1
        }.count

        return VStack(spacing: 0) {
            HStack {
                Text(String(cal.component(.year, from: month)))
                Spacer()
                Text(filter == nil ? (perfect == 1 ? L("1 perfect day") : L("\(perfect) perfect days")) : (perfect == 1 ? L("1 goal day") : L("\(perfect) goal days")))
            }
            .bodyStyle(Theme.muted)
            .frame(minHeight: 24)

            HStack(spacing: 0) {
                ForEach(Self.weekdayLetters.indices, id: \.self) { i in
                    Text(Self.weekdayLetters[i]).font(Fonts.body(13)).foregroundStyle(Theme.muted).frame(maxWidth: .infinity)
                }
            }
            .frame(height: 20)
            .padding(.top, 14)
            .accessibilityHidden(true)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 0) {
                ForEach(0..<(firstCol + days), id: \.self) { i in
                    if i < firstCol {
                        Color.clear.frame(height: rowHeight)
                    } else {
                        dayCell(day(month, i - firstCol + 1), number: i - firstCol + 1, shown: shown, hue: hue)
                    }
                }
            }
            .padding(.top, 6)

            VStack(spacing: 0) {
                ForEach(ids) { id in filterRow(id, month: month, days: days) }
            }
            .padding(.top, 24)
            // The tour shows the rings alone.
            .opacity(ringsShown == nil ? 1 : 0)
        }
    }

    private func dayCell(_ date: Date, number: Int, shown: [RoutineID], hue: Color) -> some View {
        let past = date <= store.today && date >= firstDay
        let frac = past && ringsShown != false ? fraction(date, shown) : 0
        let full = past && frac >= 1
        let isToday = date == store.today
        let selected = daySheet && selectedDay == date
        return Button {
            // A swipe that started on this day lifts as a tap too: it only changes the month.
            guard past, !swiping, Date().timeIntervalSince(swipeEnded) > 0.35 else { return }
            selectedDay = date
            daySheet = true
            Haptics.soft(0.5)
        } label: {
            ZStack {
                Circle().fill(selected ? Theme.selectedDay : full ? hue.opacity(0.18) : .clear)
                Circle().stroke(past ? Theme.ringTrack : .clear, lineWidth: 3)
                Circle().trim(from: 0, to: frac)
                    .stroke(hue, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .opacity(frac > 0 ? 1 : 0)
                Text("\(number)")
                    .font(Fonts.body(14, isToday ? .semibold : .regular)).monospacedDigit()
                    .foregroundStyle(isToday ? Theme.text : past ? Theme.soft : Theme.muted.opacity(0.4))
            }
            .frame(width: 36, height: 36)
            .shadow(color: full ? hue.opacity(0.4) : .clear, radius: 2.5)
            .frame(maxWidth: .infinity).frame(height: rowHeight)
            .contentShape(Rectangle())
            // On the tour the rings draw in one day after another.
            .animation(ringsShown == nil ? Theme.ease : Theme.ease.delay(Double(number) * 0.035), value: frac)
        }
        .buttonStyle(.plain)
        // Not .disabled: that would dim the future numbers below the original's grey.
        .allowsHitTesting(past)
        .accessibilityRemoveTraits(past ? [] : .isButton)
        .accessibilityLabel(date.formatted(.dateTime.weekday(.wide).month(.wide).day().locale(Format.locale)) + (isToday ? L(", today") : ""))
        .accessibilityValue(past ? L("\(Int(frac * 100)) percent") : "")
    }

    private func filterRow(_ id: RoutineID, month: Date, days: Int) -> some View {
        let end = monthOffset == 0 ? cal.component(.day, from: store.today) : days
        let start = firstDay > month ? cal.component(.day, from: firstDay) : 1
        let last = max(0, end - start + 1)
        var full = 0
        for d in start...max(start, end) where d <= end && store.level(id, day(month, d)) == .met { full += 1 }
        // The bar shows the same thing as the number: days the goal was met, since the first day.
        let pct = Stats.fraction(met: full, of: last)
        let on = filter == id
        return Button {
            guard !swiping, Date().timeIntervalSince(swipeEnded) > 0.35 else { return }
            Haptics.tick()
            withAnimation(Theme.ease) { filter = on ? nil : id }
        } label: {
            HStack(spacing: 14) {
                Icon(d: id.icon, size: 24, color: id.hue, width: 1.7)
                VStack(spacing: 7) {
                    HStack {
                        Text(id.name).bodyStyle()
                        Spacer()
                        Text("\(full) of \(last)").bodyStyle(Theme.muted).monospacedDigit()
                    }
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.track)
                            Capsule().fill(id.hue).frame(width: g.size.width * pct)
                                .shadow(color: id.hue.opacity(0.4), radius: 5)
                        }
                    }
                    .frame(height: 6)
                }
            }
            .frame(minHeight: 60)
            .opacity(filter != nil && !on ? 0.35 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(id.name)
        .accessibilityValue(L("\(full) of \(last) days on goal"))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: Helpers

    /// The first day with anything in it, hand-logged or from Apple Health. Days before it are
    /// before the person started, so they get no empty "missed" ring and are not counted.
    private var firstDay: Date { store.firstDay }

    /// How far back months go: to the first month with anything in it, so a new person
    /// does not page through empty months from before they started.
    private var minOffset: Int {
        let months = cal.dateComponents([.month], from: cal.monthStart(0, from: firstDay), to: cal.monthStart(0, from: store.today)).month ?? 0
        return -min(24, max(0, months))
    }

    private func monthStart(_ off: Int) -> Date {
        cal.monthStart(off, from: store.today)
    }

    private func day(_ month: Date, _ d: Int) -> Date { cal.adding(.day, d - 1, to: month) }

    private func fraction(_ date: Date, _ ids: [RoutineID]) -> Double {
        guard !ids.isEmpty else { return 0 }
        return ids.reduce(0) { $0 + store.progress($1, date) } / Double(ids.count)
    }

    private func stepMonth(_ by: Int) {
        let next = max(minOffset, min(0, monthOffset + by))
        guard next != monthOffset else { return }
        Haptics.tick()
        withAnimation(Theme.ease) { monthOffset = next }
    }

    private func stepDay(_ step: Int) {
        guard let d = selectedDay, let next = cal.date(byAdding: .day, value: step, to: d) else { return }
        // Past today or before the first day: a soft bump says this is the end.
        guard next <= store.today, next >= firstDay else { Haptics.soft(0.35); return }
        Haptics.tick()
        withAnimation(Theme.ease) { selectedDay = next }
        let monthOf = cal.dateComponents([.year, .month], from: next), cur = cal.dateComponents([.year, .month], from: monthStart(monthOffset))
        if monthOf != cur { monthOffset += step > 0 ? 1 : -1 }
    }
}

/// Inside the day sheet: every routine's value that day. Swipe sideways for neighbouring days.
struct DayDetail: View {
    @Environment(AppStore.self) private var store
    let day: Date
    let ids: [RoutineID]
    var step: (Int) -> Void
    @State private var drag: CGFloat = 0
    /// The row opened for editing: a forgotten glass, workout or routine can be added to a past day.
    @State private var editing: RoutineID? = nil
    /// A sideways swipe to the next day must not also lift as a tap on the row under the finger.
    @State private var swiping = false
    @State private var swipeEnded = Date.distantPast
    private var tapAllowed: Bool { !swiping && Date().timeIntervalSince(swipeEnded) > 0.35 }

    var body: some View {
        let isToday = day == store.today
        let met = ids.filter { store.level($0, day) == .met }.count
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text((isToday ? L("Today") : day.formatted(.dateTime.weekday(.abbreviated).locale(Format.locale))) + " · " + day.formatted(.dateTime.month(.abbreviated).day().locale(Format.locale)))
                    .titleStyle()
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Text("\(met) of \(ids.count)").bodyStyle(Theme.muted)
            }
            // Short enough, it sits as it is; an open editor on a small phone scrolls instead of
            // pushing the sheet off the screen.
            // The sheet hugs the rows; only past the cap does it stop growing and scroll.
            CappedHeight(max: UIScreen.main.bounds.height * 0.66) {
                ViewThatFits(in: .vertical) {
                    rows
                    ScrollView(showsIndicators: false) { rows }.scrollBounceBehavior(.basedOnSize)
                }
            }
            .padding(.top, 14)
        }
        .id(day)
        .transition(.opacity)
        .offset(x: drag)
        .contentShape(Rectangle())
        // Simultaneous, so a downward drag still reaches the sheet and closes it.
        .simultaneousGesture(DragGesture(minimumDistance: 10, coordinateSpace: .global)
            .onChanged { v in if abs(v.translation.width) > abs(v.translation.height) { swiping = true; drag = v.translation.width } }
            .onEnded { v in
                if swiping { swipeEnded = Date() }
                swiping = false
                let w = v.translation.width
                withAnimation(Theme.ease) { drag = 0 }
                if w < -60 { step(1) } else if w > 60 { step(-1) }
            })
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Next day") { step(1) }
        .accessibilityAction(named: "Previous day") { step(-1) }
    }

    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(ids) { id in
                let lv = store.level(id, day)
                // A run that only came from Apple Health has nothing to take away here.
                let editable = Self.editable.contains(id) && (id != .run || !store.log(day).runs.isEmpty)
                Button {
                    guard editable, tapAllowed else { return }
                    Haptics.tap()
                    withAnimation(Theme.ease) { editing = editing == id ? nil : id }
                } label: {
                    HStack(spacing: 14) {
                        Icon(d: id.icon, size: 24, color: id.hue, width: 1.7)
                        Text(id.name).bodyStyle().frame(maxWidth: .infinity, alignment: .leading)
                        Text(value(id)).bodyStyle(lv == .met ? Theme.text : Theme.muted).monospacedDigit()
                            .contentTransition(.numericText())
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.track)
                            Capsule().fill(id.hue).frame(width: 44 * store.progress(id, day))
                        }
                        .frame(width: 44, height: 6)
                    }
                    .frame(minHeight: 62)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .allowsHitTesting(editable)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(id.name)
                .accessibilityValue(Format.spoken(value(id)))
                .accessibilityAddTraits(editable ? .isButton : [])
                if editing == id {
                    editor(id)
                        .padding(.leading, 24 + 14) // under the name: icon width + spacing
                        .padding(.bottom, 10)
                        .transition(.opacity)
                }
            }
        }
    }

    /// Rows that open for editing: the routines logged by hand. Steps and sleep come from Apple Health.
    private static let editable: Set<RoutineID> = [.water, .workout, .routine, .run]

    @ViewBuilder
    private func editor(_ id: RoutineID) -> some View {
        let log = store.log(day)
        switch id {
        case .water:
            // Each glass of that day (tap to take it away), then one more of the usual size.
            FlowLayout(spacing: 8) {
                ForEach(log.water) { e in
                    chip(Format.liters(e.ml), remove: true, label: L("Remove \(Format.liters(e.ml))")) { store.removeWater(e) }
                }
                chip("+ " + Format.liters(store.settings.waterAmount), remove: false, label: L("Add water")) {
                    store.addWater(store.settings.waterAmount, on: day)
                }
            }
        case .workout:
            FlowLayout(spacing: 8) {
                ForEach(log.workouts) { e in
                    chip(L("\(e.minutes) min"), remove: true, label: L("Remove \(L("\(e.minutes) min"))")) { store.removeWorkout(e) }
                }
                chip("+ " + L("\(store.settings.workoutAmount) min"), remove: false, label: L("Log \(store.settings.workoutAmount) min")) {
                    store.addWorkout(minutes: store.settings.workoutAmount, on: day)
                }
            }
        case .run:
            FlowLayout(spacing: 8) {
                ForEach(log.runs) { r in
                    let t = "\(Format.km(r.km)) km"
                    chip(t, remove: true, label: L("Remove \(t)")) { store.removeRun(r) }
                }
            }
        case .routine:
            VStack(spacing: 0) {
                ForEach(store.settings.habits) { h in
                    let on = log.habitsDone.contains(h.id)
                    Button {
                        guard tapAllowed else { return }
                        withAnimation(.timingCurve(0.3, 1.6, 0.4, 1, duration: 0.35)) { store.toggleHabit(h, on: day) }
                        if on { Haptics.tap() } else { Haptics.success() }
                    } label: {
                        HStack(spacing: 12) {
                            ZStack {
                                Circle().fill(on ? Theme.checkFill : .clear)
                                if !on { Circle().strokeBorder(Theme.checkRing, lineWidth: 1.5) }
                                Icon(d: Glyph.checkBold, size: 13, color: Theme.inkOnLight, width: 2.2).opacity(on ? 1 : 0)
                            }
                            .frame(width: 22, height: 22)
                            Text(h.displayName).bodyStyle(on ? Theme.text : Theme.soft).lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(h.displayName)
                    .accessibilityValue(on ? L("Done") : L("Not done"))
                    .accessibilityAddTraits(.isToggle)
                }
            }
        default:
            EmptyView()
        }
    }

    private func chip(_ text: String, remove: Bool, label: String, action: @escaping () -> Void) -> some View {
        Button {
            guard tapAllowed else { return }
            if remove { Haptics.tap() } else { Haptics.success() }
            withAnimation(Theme.ease) { action() }
        } label: {
            HStack(spacing: 6) {
                Text(text).font(Fonts.body(15)).monospacedDigit()
                if remove { Icon(d: Glyph.close, size: 13, color: Theme.muted, width: 1.6) }
            }
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 14).frame(height: 40)
            .background(Capsule().fill(Theme.glass))
            .overlay(GlassRim(shape: Capsule()))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
    }

    private func value(_ id: RoutineID) -> String {
        let v = store.value(id, day)
        if v <= 0 { return "–" }
        switch id {
        case .water: return Format.liters(Int(v))
        case .sleep: return Format.hm(v)
        case .walk: return Format.int(v)
        case .run: return "\(Format.km(v)) km"
        case .workout: return L("\(Int(v)) min")
        case .routine: return "\(Int(v))/\(store.settings.habits.count)"
        }
    }
}

/// Offers its content at most `max` points of height and takes only the height the content uses,
/// so a short list hugs it and a long one gets the capped height to scroll in.
private struct CappedHeight: Layout {
    var max: CGFloat
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let height = min(proposal.height ?? max, max)
        return subviews.first?.sizeThatFits(ProposedViewSize(width: proposal.width, height: height)) ?? .zero
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}
