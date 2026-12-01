import Testing
import Foundation
import WellnessModels
import WellnessPersistence
import WellnessTestSupport

@Suite("ScheduledEventStore contract")
struct ScheduledEventStoreContractTests {

    @Test("insert stores every field and every read method finds it", arguments: StoreBackend.allCases)
    func insertRoundTrips(backend: StoreBackend) async throws {
        let events = try backend.makeStores().events
        let event = Fixture.event(
            id: "ev", title: "Push Day", description: "heavy", type: .workout,
            scheduledAt: at(2026, 3, 2, 7), completedAt: at(2026, 3, 2, 8), status: .completed,
            recurrence: .weekly, recurrenceDays: [1, 3, 5], customInterval: 2,
            recurrenceEndDate: at(2026, 6, 1), templateId: "wt")
        try await events.insertScheduledEvent(event)

        #expect(try await events.scheduledEvent(byId: "ev") == event)
        #expect(try await events.allScheduledEvents() == [event])
        #expect(try await events.scheduledEvent(byId: "missing") == nil)
    }

    @Test("insert of an existing id upserts instead of duplicating", arguments: StoreBackend.allCases)
    func insertUpserts(backend: StoreBackend) async throws {
        let events = try backend.makeStores().events
        try await events.insertScheduledEvent(Fixture.event(id: "ev", title: "Old"))
        try await events.insertScheduledEvent(Fixture.event(id: "ev", title: "New"))

        let all = try await events.allScheduledEvents()
        #expect(all.count == 1)
        #expect(all.first?.title == "New")
    }

    @Test("update rewrites the stored event", arguments: StoreBackend.allCases)
    func updateRewrites(backend: StoreBackend) async throws {
        let events = try backend.makeStores().events
        try await events.insertScheduledEvent(Fixture.event(id: "ev", title: "Lunch", scheduledAt: at(2026, 3, 2, 12)))

        var edited = Fixture.event(id: "ev", title: "Late lunch", scheduledAt: at(2026, 3, 2, 14))
        edited.status = .completed
        edited.completedAt = at(2026, 3, 2, 14, 30)
        edited.recurrenceType = .daily
        try await events.updateScheduledEvent(edited)

        let stored = try #require(try await events.scheduledEvent(byId: "ev"))
        #expect(stored.title == "Late lunch")
        #expect(stored.scheduledAt == at(2026, 3, 2, 14))
        #expect(stored.status == .completed)
        #expect(stored.completedAt == at(2026, 3, 2, 14, 30))
        #expect(stored.recurrenceType == .daily)
        #expect(try await events.allScheduledEvents().count == 1)
    }

    @Test("update of an id that does not exist stores nothing", arguments: StoreBackend.allCases)
    func updateOfMissingIsNoOp(backend: StoreBackend) async throws {
        let events = try backend.makeStores().events
        try await events.updateScheduledEvent(Fixture.event(id: "ghost"))
        #expect(try await events.allScheduledEvents().isEmpty)
    }

    @Test("delete hides the event from every read method", arguments: StoreBackend.allCases)
    func deleteHidesFromEveryRead(backend: StoreBackend) async throws {
        let events = try backend.makeStores().events
        try await events.insertScheduledEvent(Fixture.event(id: "gone", type: .workout, scheduledAt: at(2026, 3, 2, 7)))
        try await events.insertScheduledEvent(Fixture.event(id: "kept", type: .workout, scheduledAt: at(2026, 3, 2, 8)))

        try await events.deleteScheduledEvent(id: "gone")

        #expect(try await events.scheduledEvent(byId: "gone") == nil)
        #expect(try await events.allScheduledEvents().map(\.id) == ["kept"])
        #expect(try await events.scheduledEvents(byType: .workout).map(\.id) == ["kept"])
        #expect(try await events.scheduledEventsInRange(start: at(2026, 3, 2, 0), end: at(2026, 3, 3, 0)).map(\.id) == ["kept"])
    }

    @Test("re-inserting a deleted event id revives it", arguments: StoreBackend.allCases)
    func reinsertRevives(backend: StoreBackend) async throws {
        let events = try backend.makeStores().events
        try await events.insertScheduledEvent(Fixture.event(id: "ev", title: "A"))
        try await events.deleteScheduledEvent(id: "ev")
        try await events.insertScheduledEvent(Fixture.event(id: "ev", title: "B"))

        #expect(try await events.allScheduledEvents().map(\.title) == ["B"])
    }

    @Test("scheduledEventsInRange includes scheduledAt == start and excludes scheduledAt == end",
          arguments: StoreBackend.allCases)
    func rangeBoundaries(backend: StoreBackend) async throws {
        let events = try backend.makeStores().events
        let start = at(2026, 3, 2, 0), end = at(2026, 3, 3, 0)
        for (id, when) in [("before", start.addingTimeInterval(-1)), ("atStart", start),
                           ("inside", at(2026, 3, 2, 12)), ("atEnd", end)] {
            try await events.insertScheduledEvent(Fixture.event(id: id, scheduledAt: when))
        }

        let found = try await events.scheduledEventsInRange(start: start, end: end)
        #expect(Set(found.map(\.id)) == ["atStart", "inside"])
    }

    @Test("scheduledEvents(byType:) returns only events of that type", arguments: StoreBackend.allCases)
    func byTypeFilters(backend: StoreBackend) async throws {
        let events = try backend.makeStores().events
        try await events.insertScheduledEvent(Fixture.event(id: "m1", type: .meal))
        try await events.insertScheduledEvent(Fixture.event(id: "m2", type: .meal))
        try await events.insertScheduledEvent(Fixture.event(id: "w", type: .workout))

        #expect(try await events.scheduledEvents(byType: .meal).map(\.id).sorted() == ["m1", "m2"])
        #expect(try await events.scheduledEvents(byType: .workout).map(\.id) == ["w"])
        #expect(try await events.scheduledEvents(byType: .sleep).isEmpty)
    }

    @Test("deleteAllScheduledEvents empties the table and the store accepts new events afterwards",
          arguments: StoreBackend.allCases)
    func deleteAllClears(backend: StoreBackend) async throws {
        let events = try backend.makeStores().events
        try await events.insertScheduledEvent(Fixture.event(id: "a"))
        try await events.insertScheduledEvent(Fixture.event(id: "b"))

        try await events.deleteAllScheduledEvents()

        #expect(try await events.allScheduledEvents().isEmpty)
        #expect(try await events.scheduledEvent(byId: "a") == nil)
        // The restore path re-inserts the same ids straight afterwards.
        try await events.insertScheduledEvent(Fixture.event(id: "a", title: "Again"))
        #expect(try await events.allScheduledEvents().map(\.title) == ["Again"])
    }
}
