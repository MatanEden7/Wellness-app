import Testing
import Foundation
import WellnessModels
import WellnessServices
import WellnessTestSupport
@testable import WellnessStores

/// The new-event sheet's soft conflict note and a saved repeat end. Real store,
/// today = 10 March 2026.
@Suite("Calendar — nearby events and repeat end")
struct CalendarNearbyTests {
    @MainActor
    static func store() async throws -> StoreHarness {
        let h = try StoreHarness(now: referenceNow)
        try await h.calendar.addEvent(Fixture.event(id: "w", title: "Legs", type: .workout,
                                                    scheduledAt: at(2026, 3, 1, 18, 30), recurrence: .daily))
        try await h.calendar.addEvent(Fixture.event(id: "m", title: "Dinner", type: .meal, scheduledAt: at(2026, 3, 12, 20)))
        return h
    }

    @Test("events within an hour on that day are nearby; further, other days, done and the edited one are not")
    @MainActor func nearby() async throws {
        let store = try await Self.store().calendar
        #expect(store.nearbyEvents(at: at(2026, 3, 12, 19, 15)).map(\.id).sorted() == ["m", "w"])
        #expect(store.nearbyEvents(at: at(2026, 3, 12, 19)).map(\.id) == ["w"])     // the meal is exactly an hour away
        #expect(store.nearbyEvents(at: at(2026, 3, 12, 17, 31)).map(\.id) == ["w"])
        #expect(store.nearbyEvents(at: at(2026, 3, 12, 17, 30)).isEmpty)          // exactly an hour: not nearby
        #expect(store.nearbyEvents(at: at(2026, 3, 11, 19, 15)).map(\.id) == ["w"])   // the meal is on the 12th
        #expect(store.nearbyEvents(at: at(2026, 3, 12, 19, 15), excluding: "m").map(\.id) == ["w"])
        try await store.completeEvent("w", on: at(2026, 3, 12, 0))
        #expect(store.nearbyEvents(at: at(2026, 3, 12, 19, 15)).map(\.id) == ["m"])
        try await store.skipOccurrence("m", on: at(2026, 3, 12, 0))
        #expect(store.nearbyEvents(at: at(2026, 3, 12, 19, 15)).isEmpty)
    }

    @Test("a repeat end is kept and ends the series after that day")
    @MainActor func repeatEnd() async throws {
        let h = try await Self.store()
        var event = try #require(h.calendar.events.first { $0.id == "w" })
        event.recurrenceEndDate = at(2026, 3, 14, 0)
        try await h.calendar.updateEvent(event)
        #expect(try await h.data.allScheduledEvents().first { $0.id == "w" }?.recurrenceEndDate == at(2026, 3, 14, 0))
        #expect(h.calendar.eventsForDate(at(2026, 3, 14, 0)).contains { $0.id == "w" })
        #expect(!h.calendar.eventsForDate(at(2026, 3, 15, 0)).contains { $0.id == "w" })
    }
}
