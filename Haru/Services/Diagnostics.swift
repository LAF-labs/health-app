import Foundation
import MetricKit

/// Receives the crash, hang and launch-time reports iOS collects on the device (MetricKit) and
/// writes a one-line summary to the log. Nothing is sent anywhere; Xcode Organizer shows the same
/// reports for TestFlight and App Store installs.
final class Diagnostics: NSObject, MXMetricManagerSubscriber, @unchecked Sendable {
    static let shared = Diagnostics()

    func start() { MXMetricManager.shared.add(self) }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        for p in payloads {
            let crashes = p.crashDiagnostics?.count ?? 0
            let hangs = p.hangDiagnostics?.count ?? 0
            let disk = p.diskWriteExceptionDiagnostics?.count ?? 0
            Log.diagnostics.error("diagnostics: \(crashes) crashes, \(hangs) hangs, \(disk) disk-write exceptions")
        }
    }

    func didReceive(_ payloads: [MXMetricPayload]) {
        Log.diagnostics.info("metrics: \(payloads.count) daily reports")
    }
}
