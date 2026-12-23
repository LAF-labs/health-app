import Foundation
import Testing
@testable import HaruCore

@Suite struct WatchShareTests {
    private let noon = Day(key: "2026-03-14")!.start().addingTimeInterval(12 * 3600)
    private var day: Day { Day(noon) }

    private func water(_ ml: Int = 250, after s: Double = 0) -> WatchEvent {
        WatchEvent(date: noon.addingTimeInterval(s), kind: .water(ml: ml))
    }

    private func phone(_ log: DayLog = DayLog(), received: [UUID] = [], at s: Double = 0, on d: Day? = nil) -> PhoneState {
        PhoneState(day: d ?? day, today: DayState(settings: AppSettings(habits: []), log: log), language: "ko",
                   received: received, sentAt: noon.addingTimeInterval(s))
    }

    // MARK: On the watch

    @Test func tapShowsAtOnceAndCountsOnceWhenThePhoneConfirms() {
        var m = WatchMemory()
        m.receive(phone())
        let tap = water()
        m.add(tap)
        #expect(m.state(on: day).waterML == 250)
        // The iPhone's own number now holds the tap, and names it.
        var log = DayLog(); log.apply(tap)
        m.receive(phone(log, received: [tap.id], at: 1))
        #expect(m.state(on: day).waterML == 250)
        #expect(m.pending.isEmpty)
    }

    @Test func tapTheStateAlreadyHoldsIsNotDoubledBeforeItIsConfirmed() {
        var m = WatchMemory()
        let tap = water()
        m.add(tap)
        var log = DayLog(); log.apply(tap)
        m.receive(phone(log))
        #expect(m.state(on: day).waterML == 250)
        #expect(m.pending == [tap])
    }

    @Test func aGlassRemovedOnThePhoneStaysRemoved() {
        var m = WatchMemory()
        let tap = water()
        m.add(tap)
        m.receive(phone(received: [tap.id]))
        #expect(m.state(on: day).waterML == 0)
    }

    @Test func olderStateArrivingLateIsIgnored() {
        var m = WatchMemory()
        let newer = m.receive(phone(DayLog(water: [WaterEntry(ml: 500, date: noon)]), at: 10))
        let older = m.receive(phone(at: 5))
        #expect(newer)
        #expect(!older)
        #expect(m.state(on: day).waterML == 500)
    }

    @Test func aPhoneClockThatWasAheadDoesNotSilenceIt() {
        var m = WatchMemory()
        m.receive(phone(at: 86_400), now: noon)   // the iPhone's clock ran a day ahead
        let taken = m.receive(phone(DayLog(water: [WaterEntry(ml: 500, date: noon)]), at: 5), now: noon.addingTimeInterval(5))
        #expect(taken)
        #expect(m.state(on: day).waterML == 500)
    }

    @Test func aNewDayStartsEmptyWithTheSameSettings() {
        var m = WatchMemory()
        var state = phone(DayLog(water: [WaterEntry(ml: 500, date: noon)]))
        state.today.settings.goals.waterML = 3000
        m.receive(state)
        let tomorrow = Day(noon.addingTimeInterval(86_400))
        #expect(m.state(on: tomorrow).waterML == 0)
        #expect(m.state(on: tomorrow).settings.goals.waterML == 3000)
        // Yesterday's unconfirmed tap still waits to be sent, but is not today's water.
        m.add(water())
        #expect(m.state(on: tomorrow).waterML == 0)
        #expect(m.pending.count == 1)
    }

    @Test func undoTakesBackThatTapOnly() {
        var m = WatchMemory()
        let a = water(250), b = water(500, after: 1)
        m.add(a); m.add(b)
        m.add(WatchEvent(date: noon.addingTimeInterval(2), kind: .undo(b.id)))
        #expect(m.state(on: day).waterML == 250)
    }

    @Test func habitFollowsTheLastTap() {
        var m = WatchMemory()
        let habit = Habit(name: "Stretch")
        var state = phone()
        state.today.settings.habits = [habit]
        m.receive(state)
        m.add(WatchEvent(date: noon, kind: .habit(habit.id, done: true)))
        #expect(m.state(on: day).habitsDone == 1)
        m.add(WatchEvent(date: noon.addingTimeInterval(1), kind: .habit(habit.id, done: false)))
        #expect(m.state(on: day).habitsDone == 0)
    }

    @Test func measuredValuesNeverFallBehindEitherDevice() {
        var m = WatchMemory()
        var state = phone()
        state.today.health.steps = 4000
        state.today.health.runKm = 5; state.today.health.runSeconds = 1500
        m.receive(state)
        var here = HealthDay()
        here.steps = 4200; here.runKm = 3; here.runSeconds = 1600
        let shown = m.state(on: day, measured: here)
        #expect(shown.steps == 4200)
        #expect(shown.runKm == 5)
        #expect(shown.runSeconds == 1500)
    }

    // MARK: On the iPhone

    @Test func eachTapIsTakenOnce() {
        var inbox = WatchInbox()
        let tap = water()
        #expect(inbox.accept([tap]) == [tap])
        #expect(inbox.accept([tap]).isEmpty)
        #expect(inbox.received == [tap.id])
    }

    @Test func undoInTheSameDeliveryLeavesNothingToDo() {
        var inbox = WatchInbox()
        let tap = water(), undo = WatchEvent(date: noon.addingTimeInterval(1), kind: .undo(tap.id))
        #expect(inbox.accept([undo, tap]).isEmpty)
        #expect(Set(inbox.received) == [tap.id, undo.id])
    }

    @Test func undoThatOvertakesItsTapStillWins() {
        var inbox = WatchInbox()
        let tap = water(), undo = WatchEvent(date: noon.addingTimeInterval(1), kind: .undo(tap.id))
        #expect(inbox.accept([undo]).isEmpty)
        #expect(inbox.accept([tap]).isEmpty)
    }

    @Test func undoAfterItsTapWasTakenIsPassedOn() {
        var inbox = WatchInbox()
        let tap = water(), undo = WatchEvent(date: noon.addingTimeInterval(1), kind: .undo(tap.id))
        _ = inbox.accept([tap])
        #expect(inbox.accept([undo]) == [undo])
    }

    @Test func inboxForgetsOnlyTheOldest() {
        var inbox = WatchInbox()
        let taps = (0..<(WatchInbox.limit + 5)).map { water(100, after: Double($0)) }
        for t in taps { _ = inbox.accept([t]) }
        #expect(inbox.received.count == WatchInbox.limit)
        #expect(inbox.accept([taps[taps.count - 1]]).isEmpty)
    }

    @Test func aHugeDeliveryIsNotedInFull() {
        var inbox = WatchInbox()
        let taps = (0..<(WatchInbox.limit + 50)).map { water(100, after: Double($0)) }
        let first = inbox.accept(taps)
        #expect(first.count == taps.count)
        // Until the answer arrives the watch sends all of them again.
        #expect(inbox.accept(taps).isEmpty)
        #expect(Set(inbox.received) == Set(taps.map(\.id)))
    }

    // MARK: On the way

    @Test func everythingSurvivesTheTrip() throws {
        var state = phone(DayLog(water: [WaterEntry(ml: 500, date: noon)]), received: [UUID()])
        state.today.settings.habits = [Habit(name: "읽기")]
        state.today.health.steps = 1234
        let back = try JSONDecoder().decode(PhoneState.self, from: JSONEncoder().encode(state))
        #expect(back == state)
        let events = [water(), WatchEvent(date: noon, kind: .workout(minutes: 30)),
                      WatchEvent(date: noon, kind: .habit(UUID(), done: true)), WatchEvent(date: noon, kind: .undo(UUID()))]
        #expect(try JSONDecoder().decode([WatchEvent].self, from: JSONEncoder().encode(events)) == events)
    }

    @Test func sameNewsIgnoresOnlyTheTime() {
        #expect(phone().sameNews(as: phone(at: 60)))
        #expect(!phone().sameNews(as: phone(received: [UUID()])))
    }
}
