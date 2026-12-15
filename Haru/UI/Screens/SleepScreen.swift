import SwiftUI
import HaruCore

struct SleepScreen: View {
    @Environment(AppStore.self) private var store
    @State private var sheet = false
    @State private var editing = 0           // 0 = asleep, 1 = awake
    @State private var bed = 0               // minutes since midnight
    @State private var wake = 0
    @State private var toast: ToastItem? = nil

    var body: some View {
        let day = store.today
        let mins = store.sleepMinutes(day), goal = Double(store.settings.goals.sleepMinutes)
        let window = store.sleep(day)
        let t = Int(mins.rounded())
        ZStack {
            PageLayout(
                bloom: RoutineID.sleep.bloom,
                statLeft: window.map { w in
                    // AM/PM on the bedtime only when it differs from the wake time's: "11:58 PM – 7:21 AM", "1:10 – 7:21 AM".
                    let samePeriod = (Calendar.current.component(.hour, from: w.start) < 12) == (Calendar.current.component(.hour, from: w.end) < 12)
                    return "\(Format.clock(w.start, ampm: !samePeriod)) – \(Format.clock(w.end))"
                } ?? L("No sleep yet"),
                statRight: store.log(day).sleep != nil ? StatTrailing(icon: Glyph.check, text: L("Adjusted"))
                    : store.healthSilent(.sleep) ? StatTrailing.healthLink
                    : store.settings.healthOn(.sleep) ? StatTrailing.health(L("Logged automatically")) : nil,
                hero: { MoonView(phase: mins / max(1, goal)) },
                number: { HeroNumber(parts: [("\(t / 60)", false), (L("h"), true), (String(format: "%02d", t % 60), false), (L("m"), true)]) },
                sub: { subLine(L("of "), Format.wholeHours(goal), L(" goal")) },
                action: { GlassButton(action: openSheet) { Text("Adjust times") } })

            FloatingSheet(isPresented: $sheet) {
                SleepTimesSheet(editing: $editing, bed: $bed, wake: $wake,
                                cancel: { Haptics.tap(); sheet = false }, save: save)
            }
        }
        .toast($toast)
    }

    private func openSheet() {
        let cal = Calendar.current
        if let w = store.sleep(store.today) {
            bed = cal.component(.hour, from: w.start) * 60 + cal.component(.minute, from: w.start)
            wake = cal.component(.hour, from: w.end) * 60 + cal.component(.minute, from: w.end)
        } else {
            // Before 7 AM the night is not over yet: start the wake time at now, not in the future
            // (a wake time after now would be cut back to now on save).
            let now = cal.component(.hour, from: store.clock.now) * 60 + cal.component(.minute, from: store.clock.now)
            bed = 23 * 60 + 30; wake = now < 7 * 60 ? now / 5 * 5 : 7 * 60
        }
        editing = 0
        sheet = true
    }

    private func save() {
        let cal = Calendar.current
        let today = store.today
        // Wall-clock times, so a daylight-saving night is not off by an hour.
        var end = cal.at(minutes: wake, on: today)
        if end > store.clock.now { end = store.clock.now }
        var start = cal.at(minutes: bed, on: today)
        if start >= end { start = cal.at(minutes: bed, on: cal.adding(.day, -1, to: today)) }
        let before = store.log(today).sleep
        store.setSleep(SleepWindow(start: start, end: end), for: today)
        Haptics.success()
        sheet = false
        // Undo puts back the earlier adjustment, or what Apple Health measured.
        toast = ToastItem(text: L("Sleep adjusted")) { [store] in store.restoreSleep(before, for: today) }
    }
}

/// The Adjust times sheet. Its own view, so the Asleep and Awake labels and the duration
/// follow the bound values (they read 12:00 AM when the parent body owned them).
private struct SleepTimesSheet: View {
    @Binding var editing: Int
    @Binding var bed: Int
    @Binding var wake: Int
    var cancel: () -> Void
    var save: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                timeTab(L("Asleep"), bed, 0)
                timeTab(L("Awake"), wake, 1)
            }
            .padding(4)
            .background(Capsule().fill(Theme.control))
            .overlay(TopHighlight(shape: Capsule(), opacity: 0.05))

            TimeWheel(minutes: editing == 0 ? $bed : $wake)
                .id(editing)
                .padding(.top, 8)

            Text(Format.hm(Double(duration)))
                .bodyStyle(Theme.muted).monospacedDigit()
                .padding(.top, 14)

            HStack(spacing: 12) {
                Button(action: cancel) {
                    Text("Cancel").font(Fonts.body(16, .medium)).tracking(-0.35).foregroundStyle(Theme.text)
                        .frame(maxWidth: .infinity).frame(height: 56)
                        .background(Capsule().fill(Theme.control))
                        .overlay(TopHighlight(shape: Capsule(), opacity: 0.05))
                }.buttonStyle(PressStyle())
                PrimaryButton(haptic: false, action: save) { Text("Done") }
            }
            .padding(.top, 20)
        }
    }

    private var duration: Int { ((wake - bed) % 1440 + 1440) % 1440 }

    private func timeTab(_ title: String, _ value: Int, _ idx: Int) -> some View {
        let on = editing == idx
        return Button { Haptics.tick(); editing = idx } label: {
            HStack(spacing: 6) {
                Text(title).foregroundStyle(on ? Theme.inkOnLight.opacity(0.7) : Theme.muted)
                Text(clock(value)).foregroundStyle(on ? Theme.inkOnLight : Theme.text).monospacedDigit()
            }
            .font(Fonts.body(15, .medium))
            .lineLimit(1).minimumScaleFactor(0.75)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity).frame(minHeight: 44)
            .background(Capsule().fill(on ? AnyShapeStyle(Theme.primary) : AnyShapeStyle(Color.clear)))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? .isSelected : [])
        .animation(.easeOut(duration: 0.2), value: on)
    }

    private func clock(_ m: Int) -> String {
        let h = m / 60
        return Format.ampm(h, m % 60)
    }
}
