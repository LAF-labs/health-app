import Foundation
import Testing
@testable import HaruCore

@Suite struct WidgetShareTests {
    private func defaults() -> UserDefaults {
        let name = "WidgetShareTests-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)
        d?.removePersistentDomain(forName: name)
        return d ?? .standard
    }

    private let cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC") ?? .current; return c }()

    private func snapshot(day: Date, ml: Int) -> WidgetSnapshot {
        WidgetSnapshot(dayStart: day, localeID: "en_US", items: [], waterML: ml, waterGoalML: 2000, waterStepML: 250)
    }

    @Test func roundTripsAndSkipsUnchangedWrites() throws {
        let d = defaults()
        let s = snapshot(day: Date(timeIntervalSince1970: 0), ml: 500)
        #expect(try WidgetShare.write(s, to: d))
        #expect(try WidgetShare.write(s, to: d) == false)
        #expect(WidgetShare.snapshot(in: d) == s)
    }

    @Test func pendingQueueIsTakenOnce() throws {
        let d = defaults()
        try WidgetShare.addPending(PendingWater(ml: 250, date: .now), to: d)
        try WidgetShare.addPending(PendingWater(ml: 500, date: .now), to: d)
        #expect(WidgetShare.takePending(from: d).map(\.ml) == [250, 500])
        #expect(WidgetShare.takePending(from: d).isEmpty)
    }

    @Test func waterCountsOnlyTheShownDay() {
        let day = Date(timeIntervalSince1970: 86_400 * 10)
        let next = day.addingTimeInterval(86_400)
        let s = snapshot(day: day, ml: 1000)
        let pending = [PendingWater(ml: 250, date: day.addingTimeInterval(3600)),
                       PendingWater(ml: 300, date: next.addingTimeInterval(60))]
        #expect(WidgetShare.waterML(s, pending: pending, on: day, calendar: cal) == 1250)
        #expect(WidgetShare.waterML(s, pending: pending, on: next, calendar: cal) == 300)
    }
}
