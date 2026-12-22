import Foundation
import os

/// On-device logs (Console.app, `log stream --predicate 'subsystem == "com.laflabs.haru"'`).
/// Nothing leaves the phone. Every error that used to be dropped silently is logged here.
enum Log {
    private static let subsystem = Bundle.main.bundleIdentifier ?? "com.laflabs.haru"
    static let storage = Logger(subsystem: subsystem, category: "storage")
    static let health = Logger(subsystem: subsystem, category: "health")
    static let reminders = Logger(subsystem: subsystem, category: "reminders")
    static let watch = Logger(subsystem: subsystem, category: "watch")
    static let diagnostics = Logger(subsystem: subsystem, category: "diagnostics")

    /// Intervals for Instruments (Points of Interest), such as the first 60-day Apple Health read.
    static let signposter = OSSignposter(subsystem: subsystem, category: .pointsOfInterest)
}
