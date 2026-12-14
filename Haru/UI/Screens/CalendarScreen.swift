import SwiftUI
import HaruCore

/// Month summary: one achievement ring per day, routine filter rows below,
/// swipe sideways for other months, tap a day for its details.
struct CalendarScreen: View {
    /// Monday first, in the app's language: M T W… or 월 화 수….
    static var weekdayLetters: [String] {
        var c = Calendar(identifier: .gregorian); c.locale = Format.locale
        let s = c.veryShortStandaloneWeekdaySymbols
        return Array(s[1...] + s[..<1])
    }
    @Environment(AppStore.self) private var store
    @Binding var monthOffset: Int
    @State private var filter: RoutineID? = nil
    @State private var drag: CGFloat = 0
    /// A sideways swipe is under way or just ended: the day under the finger must not also open.
    @State private var swiping = false
    @State private var swipeEnded = Date.distantPast
    @State private var selectedDay: Date? = nil
    @State private var daySheet = false

    private var cal: Calendar { Calendar.current }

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

            FloatingSheet(isPresented: $daySheet) {
                if let d = selectedDay { DayDetail(day: d, ids: ids, step: stepDay) }
            }
        }
    }

    // MARK: Month grid

    private func content(month: Date, ids: [RoutineID]) -> some View {
        let shown = filter.map { [$0] } ?? ids
        let hue = filter?.hue ?? Theme.allRoutines
        let days = (cal.range(of: .day, in: .month, for: month)?.count ?? 30)
        let firstCol = (cal.component(.weekday, from: month) + 5) % 7      // Monday first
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
                        Color.clear.frame(height: 58)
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
        }
    }

    private func dayCell(_ date: Date, number: Int, shown: [RoutineID], hue: Color) -> some View {
        let past = date <= store.today && date >= firstDay
        let frac = past ? fraction(date, shown) : 0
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
            .frame(maxWidth: .infinity).frame(height: 58)
            .contentShape(Rectangle())
            .animation(Theme.ease, value: frac)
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
    private var firstDay: Date {
        let logged = store.logs.compactMap { k, l in l.isEmpty ? nil : k }
        let measured = store.health.compactMap { k, h in h.hasData ? k : nil }
        guard let first = (logged + measured).min() else { return store.today }
        return min(first.start(), store.today)
    }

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
        guard let d = selectedDay, let next = cal.date(byAdding: .day, value: step, to: d), next <= store.today, next >= firstDay else { return }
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
            VStack(spacing: 0) {
                ForEach(ids) { id in
                    let lv = store.level(id, day)
                    HStack(spacing: 14) {
                        Icon(d: id.icon, size: 24, color: id.hue, width: 1.7)
                        Text(id.name).bodyStyle().frame(maxWidth: .infinity, alignment: .leading)
                        Text(value(id)).bodyStyle(lv == .met ? Theme.text : Theme.muted).monospacedDigit()
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.track)
                            Capsule().fill(id.hue).frame(width: 44 * store.progress(id, day))
                        }
                        .frame(width: 44, height: 6)
                    }
                    .frame(minHeight: 62)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(id.name)
                    .accessibilityValue(Format.spoken(value(id)))
                }
            }
            .padding(.top, 14)
        }
        .id(day)
        .transition(.opacity)
        .offset(x: drag)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 10, coordinateSpace: .global)
            .onChanged { v in if abs(v.translation.width) > abs(v.translation.height) { drag = v.translation.width } }
            .onEnded { v in
                let w = v.translation.width
                withAnimation(Theme.ease) { drag = 0 }
                if w < -60 { step(1) } else if w > 60 { step(-1) }
            })
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Next day") { step(1) }
        .accessibilityAction(named: "Previous day") { step(-1) }
    }

    private func value(_ id: RoutineID) -> String {
        let v = store.value(id, day)
        if v <= 0 { return "–" }
        switch id {
        case .water: return String(format: "%.2g L", locale: Format.locale, v / 1000)
        case .sleep: return Format.hm(v)
        case .walk: return Format.int(v)
        case .run: return "\(Format.km(v)) km"
        case .workout: return L("\(Int(v)) min")
        case .routine: return "\(Int(v))/\(store.settings.habits.count)"
        }
    }
}
