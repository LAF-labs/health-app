import WatchKit

/// The app's haptics in the watch's own vocabulary, under the names the shared views use.
@MainActor
enum Haptics {
    /// Plain taps.
    static func tap() { play(.click) }
    /// A logged entry.
    static func success() { play(.directionUp) }
    static func goal() { play(.success) }
    /// Taking something back.
    static func undo() { play(.directionDown) }
    private static func play(_ type: WKHapticType) { WKInterfaceDevice.current().play(type) }
}
