import UIKit
import CoreHaptics

/// Every touch in the app answers with a small physical tick.
@MainActor
enum Haptics {
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let softGen = UIImpactFeedbackGenerator(style: .soft)
    private static let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private static let select = UISelectionFeedbackGenerator()
    private static let notify = UINotificationFeedbackGenerator()

    static func prepare() { light.prepare(); select.prepare(); softGen.prepare() }

    /// Wheel detents, picker ticks.
    static func tick() { select.selectionChanged(); select.prepare() }
    /// Plain taps on buttons and rows.
    static func tap() { light.impactOccurred(intensity: 0.7); light.prepare() }
    /// Opening sheets, switching screens.
    static func soft(_ intensity: CGFloat = 0.8) { softGen.impactOccurred(intensity: intensity) }
    /// A logged entry: two quick beats.
    static func success() {
        rigid.impactOccurred(intensity: 0.6)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) { softGen.impactOccurred(intensity: 1) }
    }
    static func goal() { notify.notificationOccurred(.success) }
    /// A refused change.
    static func warning() { notify.notificationOccurred(.warning) }
    /// Heart thump: lub-dub.
    static func heartbeat() {
        rigid.impactOccurred(intensity: 0.9)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { softGen.impactOccurred(intensity: 0.55) }
    }
}
