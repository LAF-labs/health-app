# Haru

Minimal iOS health app (SwiftUI, iOS 17+, HealthKit, Metal). No third-party runtime dependencies,
no network, no account. Trunk is `claude/ios-app` until PR 1 merges into `main`.

## Build and test

Xcode 26 (see `.xcode-version`). Cloud sessions cannot build iOS: see `.claude/skills/verify/SKILL.md`.

```sh
# App + unit tests on a simulator
xcodebuild -project Haru.xcodeproj -scheme Haru \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test

# Fast tier: pure model, plans and math, no simulator (also runs on Linux)
swift test --package-path Packages/HaruCore

# UI walkthrough + screenshots of every screen (attached to the test result)
xcodebuild -project Haru.xcodeproj -scheme HaruUITests \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test

# Design-system lint (must be clean)
swiftlint --strict
```

CI (`.github/workflows/ci.yml`) runs all four on every pull request. A PR is not done until it
compiles, the tests pass and the walkthrough passes. "Not compiled" is never a done state.

## Launch arguments

- `-demoData`: in-memory store filled with 60 days of sample history; Apple Health and reminders off.
  Debug builds still feed the widgets from it, for widget screenshots.
- `-uiTesting`: in-memory store, no Apple Health, no reminders, no notification prompt.
- `-fixedDate 2026-03-14T09:41:00`: pins the app clock (local time) so screens and tests are repeatable.
- `-screen sleep`, `-screen sleep-insights`, `-screen calendar` (DEBUG): open that view, for screenshots.
- `-onboarding YES`: shows the first-launch tour (TourScreen: the real screens on a sample day) even on
  a launch that already finished it. A real first launch shows it once and asks for Apple Health at its
  end, not at launch. Settings → Look around plays it again without the choosing step.
- `-tourStop walk` (or any routine, `insights`, `month`, `choose`; DEBUG, with `-onboarding YES`): opens
  the tour at that stop, holding still, for screenshots.
- On the watch app: `-demoData` (a sample day, no iPhone needed) and `-screen walk` (DEBUG; `water-amount` opens the sheet).
- `-soak YES` (DEBUG): pages through every view until killed, for memory checks.

## Layout

- `Packages/HaruCore`: Foundation only. Models, `DayKey`, `Level`, reminder `plan`, sleep math,
  insights stats. The compiler refuses SwiftUI, UIKit and HealthKit here. Put pure logic here.
- `Haru/Model/AppStore.swift`: the single `@Observable` source of truth. Time comes from its `clock`.
- `Haru/Services`: HealthKit, reminders, haptics, logging (`Log`), MetricKit.
- `Haru/UI`: screens, components, `Theme.swift` (every color and margin token), Metal shaders.
- `HaruWidgets`: home and lock screen widgets (WidgetKit extension). They only read a `WidgetSnapshot`
  the app writes to the App Group `group.com.laflabs.haru` (`Haru/Services/WidgetBridge.swift`); the
  widget's + button queues `PendingWater` that the app takes in when it comes to the front. The widget
  target also compiles `Theme.swift`, `RoutineStyle.swift`, `SVGPath.swift` and the fonts (see the
  exception set on the `Haru` folder in the project).
- `HaruWatch`: the watch app (watchOS 10+), embedded in the iPhone app. The iPhone owns the records: the
  watch shows the last `PhoneState` it was sent plus its own unconfirmed taps (`WatchMemory`), and each tap
  is resent until its id comes back, so none is lost or counted twice. That logic is in
  `HaruCore/WatchShare.swift`; the two ends of the line are `Haru/Services/WatchLink.swift` and
  `HaruWatch/Services/PhoneLink.swift`. The watch also compiles shared files from `Haru` (exception set)
  and its face widgets are the `HaruWidgets` folder built for watchOS.
- `HaruWatch/Resources/Art`: watchOS has no SwiftUI shaders, so the droplet, moon and heart are frames
  rendered from `Shaders.metal`, with the softer shapes under `#ifdef WATCH`. After changing a shader, run `python3 scripts/watch/render.py`.

## Design rules (from Yulmu; these outrank any "improvement")

- Never break the sense and feel of the original `Water.html` design. Matching it number for number
  is not required, and real improvements are fine, as long as the feel stays.
- Minimal: no tick marks, helper labels, explanations or visible chrome. The design must explain itself.
- No cards and no glass pill rows: content sits on the background itself.
- No underline dividers (`Divider()`, hairline rectangles).
- One left/right margin everywhere: `Theme.margin` (24pt). The stat row uses `Theme.statMargin`.
- Every color is a token in `Theme.swift` or `RoutineStyle.swift`. Never write `Color(hex:)` elsewhere.
- Touch targets grow invisibly (`contentShape`, frames), never by enlarging the visible control.
- Haptics on every interaction, one per tap.
- Sheets are floating dark panels inset 10pt (`Theme.sheetInset`), not system sheets.
- Today only: no weekly summaries on the main screens.
- Sleep, steps, runs and workouts arrive from Apple Health; never add a "Start" flow.
- Dynamic Type only as far as it does not hurt the design (capped at xxLarge).

`swiftlint --strict` enforces the colors, dividers and margins rules; the rest needs a human eye.

## Code rules

- Swift 6 language mode, complete concurrency checking. Warnings are errors in CI.
- Never drop an error silently: log it with `Log.storage` / `Log.health` / `Log.reminders`.
  No empty `catch {}`, no `try?` on a write.
- Use `store.clock.now` and `store.calendar`, not `Date()`, `.now` or `Calendar.current`, in model and
  service code, so tests and screenshots can pin the time.
- Saved state must survive app updates: every new field decodes with a fallback (see the tolerant
  decoding in `Models.swift`) and has a test that decodes the old shape.

## Quality

Static checks and unit tests are not proof of quality. Before calling UI work done, walk through it
in the simulator like a real user (log, undo, switch routines, insights, calendar, settings) and look
at the screenshots. Use human review only for what no tool decides: whether a visual change keeps
the feel, HealthKit semantics, copy, App Store answers.

Never upload a build to App Store Connect unless Yulmu asks for that release.
