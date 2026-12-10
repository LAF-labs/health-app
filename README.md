# Haru

A minimal iOS health app: water, sleep, walking, running, workout and daily routines, one screen each.
Sleep, steps, runs and workouts arrive from Apple Health on their own; water and routines are one tap.

- SwiftUI, iOS 17+, no third-party dependencies
- HealthKit read (sleep, steps, workouts) and write (water, manual runs, adjusted sleep)
- Metal shaders for the water glass, moon and heart (`Haru/UI/Shaders/Shaders.metal`)
- Local JSON storage, no account, no network

## Build

Open `Haru.xcodeproj` in Xcode 26 and run the `Haru` scheme. Build, test and lint commands,
launch arguments and the design rules are in [CLAUDE.md](CLAUDE.md).
Launch with `-demoData` to fill 60 days of sample history (used for screenshots).
