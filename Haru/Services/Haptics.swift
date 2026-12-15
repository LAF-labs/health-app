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

    /// Settings → Haptics. On unless the person turned it off.
    static var enabled: Bool = saved {
        didSet { UserDefaults.standard.set(enabled, forKey: "haptics") }
    }

    nonisolated static var saved: Bool { UserDefaults.standard.object(forKey: "haptics") as? Bool ?? true }

    static func prepare() { light.prepare(); select.prepare(); softGen.prepare() }

    /// Wheel detents, picker ticks.
    static func tick() { guard enabled else { return }; select.selectionChanged(); select.prepare() }
    /// Plain taps on buttons and rows.
    static func tap() { guard enabled else { return }; light.impactOccurred(intensity: 0.7); light.prepare() }
    /// Opening sheets, switching screens.
    static func soft(_ intensity: CGFloat = 0.8) { guard enabled else { return }; softGen.impactOccurred(intensity: intensity) }
    /// A logged entry: two quick beats.
    static func success() {
        guard enabled else { return }
        rigid.impactOccurred(intensity: 0.6)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) { softGen.impactOccurred(intensity: 1) }
    }
    static func goal() { guard enabled else { return }; notify.notificationOccurred(.success) }
    /// Heart thump: lub-dub.
    static func heartbeat() {
        guard enabled else { return }
        rigid.impactOccurred(intensity: 0.9)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { softGen.impactOccurred(intensity: 0.55) }
    }
}
