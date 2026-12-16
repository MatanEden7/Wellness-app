import Testing
import Foundation
import WellnessModels
import WellnessServices
import WellnessTestSupport
@testable import WellnessStores

/// The calendar's day view actions (CAL): skip a day and undo it, move one day's
/// occurrence to another day and undo it. Real store, today = 10 March 2026, noon.
@Suite("Calendar — day actions")
struct CalendarDayActionsTests {
    static let cal = Calendar.wellnessGregorian
    static func day(_ d: Int) -> Date { at(2026, 3, d, 0) }

    @MainActor
    static func store() async throws -> (StoreHarness, CalendarFeatureStore) {
        let h = try StoreHarness(now: referenceNow)
        try await h.calendar.addEvent(Fixture.event(id: "w", title: "Legs", type: .workout,
                                                    scheduledAt: at(2026, 3, 1, 18, 30), recurrence: .daily))
        try await h.calendar.addEvent(Fixture.event(id: "m", title: "Lunch", type: .meal, scheduledAt: at(2026, 3, 12, 13)))
        return (h, h.calendar)
    }

    @Test("skip hides the day's occurrence, lists it as skipped, and restore brings it back")
    @MainActor func skipAndRestore() async throws {
        let (_, store) = try await Self.store()
        try await store.skipOccurrence("w", on: Self.day(11))
        #expect(store.eventsForDate(Self.day(11)).isEmpty)
        #expect(store.skippedEvents(on: Self.day(11)).map(\.id) == ["w"])
        #expect(store.eventsForDate(Self.day(12)).map(\.id).contains("w"))      // the series stays
        try await store.restoreOccurrence("w", on: Self.day(11))
        #expect(store.eventsForDate(Self.day(11)).map(\.id) == ["w"])
        #expect(store.eventsForDate(Self.day(11)).first?.status == .planned)
        #expect(store.skippedEvents(on: Self.day(11)).isEmpty)
    }

    @Test("a one-off can be skipped too, and restore never touches a completion")
    @MainActor func oneOffAndCompletion() async throws {
        let (_, store) = try await Self.store()
        try await store.skipOccurrence("m", on: Self.day(12))
        #expect(store.eventsForDate(Self.day(12)).map(\.id) == ["w"])
        try await store.restoreOccurrence("m", on: Self.day(12))
        #expect(Set(store.eventsForDate(Self.day(12)).map(\.id)) == ["w", "m"])
        try await store.completeEvent("w", on: Self.day(9))
        try await store.restoreOccurrence("w", on: Self.day(9))                   // not skipped: nothing to do
        #expect(store.eventsForDate(Self.day(9)).first?.status == .completed)
    }

    @Test("a past day's skip shows as skipped, not missed")
    @MainActor func pastSkip() async throws {
        let (_, store) = try await Self.store()
        #expect(store.eventsForDate(Self.day(8)).first?.status == .missed)
        try await store.skipOccurrence("w", on: Self.day(8))
        #expect(store.daySummary(on: Self.day(8)).marks == [.skipped])
    }

    @Test("moving a recurring day: skipped there, a one-off copy at the same time on the new day, undone exactly")
    @MainActor func moveRecurring() async throws {
        let (h, store) = try await Self.store()
        let move = try #require(try await store.moveOccurrence("w", from: Self.day(11), to: Self.day(13)))
        #expect(store.eventsForDate(Self.day(11)).isEmpty)
        let thirteenth = store.eventsForDate(Self.day(13))
        #expect(thirteenth.count == 2)                                             // the series and the copy
        let copy = try #require(thirteenth.first { $0.id == move.copyId })
        #expect(copy.recurrenceType == .none && copy.title == "Legs" && copy.status == .planned)
        #expect(Self.cal.dateComponents([.hour, .minute], from: copy.scheduledAt) == DateComponents(hour: 18, minute: 30))
        try await store.undoMove(move)
        #expect(store.eventsForDate(Self.day(11)).map(\.id) == ["w"])
        #expect(store.eventsForDate(Self.day(13)).map(\.id) == ["w"])
        #expect(try await h.data.allScheduledEvents().count == 2)
    }

    @Test("moving a one-off changes its date and keeps its time; undo puts it back")
    @MainActor func moveOneOff() async throws {
        let (_, store) = try await Self.store()
        let move = try #require(try await store.moveOccurrence("m", from: Self.day(12), to: Self.day(15)))
        #expect(move.copyId == nil)
        #expect(!store.eventsForDate(Self.day(12)).contains { $0.id == "m" })
        let moved = try #require(store.eventsForDate(Self.day(15)).first { $0.id == "m" })
        #expect(Self.cal.component(.hour, from: moved.scheduledAt) == 13)
        try await store.undoMove(move)
        #expect(store.eventsForDate(Self.day(12)).contains { $0.id == "m" })
        #expect(try await store.moveOccurrence("m", from: Self.day(12), to: Self.day(12)) == nil)   // same day: nothing
    }

    @Test("actions on a day before the loaded window load it first (BR-4)")
    @MainActor func oldDay() async throws {
        let h = try StoreHarness(now: referenceNow)
        try await h.calendar.addEvent(Fixture.event(id: "w", type: .workout, scheduledAt: at(2025, 1, 1, 7), recurrence: .daily))
        let old = at(2025, 6, 3, 0)
        #expect((h.calendar.recordsFrom ?? .init(old, calendar: Self.cal)) > LocalDate(old, calendar: Self.cal))
        try await h.calendar.skipOccurrence("w", on: old)
        #expect(h.calendar.skippedEvents(on: old).map(\.id) == ["w"])
        try await h.calendar.restoreOccurrence("w", on: old)
        #expect(h.calendar.skippedEvents(on: old).isEmpty)
    }
}
