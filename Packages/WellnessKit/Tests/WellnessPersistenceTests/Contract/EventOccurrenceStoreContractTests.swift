import Testing
import Foundation
import WellnessModels
import WellnessPersistence
import WellnessTestSupport

@Suite("EventOccurrenceStore contract")
struct EventOccurrenceStoreContractTests {

    private let mar3 = LocalDate(year: 2026, month: 3, day: 3)
    private let mar4 = LocalDate(year: 2026, month: 3, day: 4)

    private func ids(_ store: any EventOccurrenceStore) async throws -> [String] {
        try await store.allEventOccurrences().map(\.id).sorted()
    }

    @Test("upsert stores one record per (event, day) with its status and link", arguments: StoreBackend.allCases)
    func upsertStores(backend: StoreBackend) async throws {
        let occurrences = try backend.makeStores().occurrences
        let done = Fixture.occurrence(eventId: "e", date: mar3, status: .completed, linkedLogId: "meal-1")
        let skipped = Fixture.occurrence(eventId: "e", date: mar4, status: .skipped)
        try await occurrences.upsertEventOccurrence(done)
        try await occurrences.upsertEventOccurrence(skipped)

        let all = try await occurrences.allEventOccurrences()
        #expect(Set(all) == [done, skipped])
        #expect(all.count == 2)
    }

    @Test("upserting the same (event, day) again overwrites instead of duplicating", arguments: StoreBackend.allCases)
    func upsertOverwrites(backend: StoreBackend) async throws {
        let occurrences = try backend.makeStores().occurrences
        try await occurrences.upsertEventOccurrence(Fixture.occurrence(eventId: "e", date: mar3, status: .skipped))
        try await occurrences.upsertEventOccurrence(
            Fixture.occurrence(eventId: "e", date: mar3, status: .completed, linkedLogId: "log"))

        let all = try await occurrences.allEventOccurrences()
        #expect(all.count == 1)
        #expect(all.first?.status == .completed)
        #expect(all.first?.linkedLogId == "log")
    }

    @Test("deleteEventOccurrence removes just that day of that event", arguments: StoreBackend.allCases)
    func deleteOneDay(backend: StoreBackend) async throws {
        let occurrences = try backend.makeStores().occurrences
        try await occurrences.upsertEventOccurrence(Fixture.occurrence(eventId: "e", date: mar3))
        try await occurrences.upsertEventOccurrence(Fixture.occurrence(eventId: "e", date: mar4))
        try await occurrences.upsertEventOccurrence(Fixture.occurrence(eventId: "other", date: mar3))

        try await occurrences.deleteEventOccurrence(eventId: "e", date: mar3)

        #expect(try await ids(occurrences) == ["e|2026-03-04", "other|2026-03-03"])
    }

    @Test("deleting an occurrence that does not exist is not an error", arguments: StoreBackend.allCases)
    func deleteOfMissingIsNoOp(backend: StoreBackend) async throws {
        let occurrences = try backend.makeStores().occurrences
        try await occurrences.upsertEventOccurrence(Fixture.occurrence(eventId: "e", date: mar3))
        try await occurrences.deleteEventOccurrence(eventId: "e", date: mar4)
        try await occurrences.deleteEventOccurrence(eventId: "ghost", date: mar3)
        #expect(try await ids(occurrences) == ["e|2026-03-03"])
    }

    @Test("deleteEventOccurrences(forEvent:) removes every day of that event and no other event's",
          arguments: StoreBackend.allCases)
    func deleteWholeEvent(backend: StoreBackend) async throws {
        let occurrences = try backend.makeStores().occurrences
        try await occurrences.upsertEventOccurrence(Fixture.occurrence(eventId: "e", date: mar3))
        try await occurrences.upsertEventOccurrence(Fixture.occurrence(eventId: "e", date: mar4))
        try await occurrences.upsertEventOccurrence(Fixture.occurrence(eventId: "other", date: mar3))

        try await occurrences.deleteEventOccurrences(forEvent: "e")

        #expect(try await ids(occurrences) == ["other|2026-03-03"])
    }

    @Test("an occurrence deleted and upserted again is back", arguments: StoreBackend.allCases)
    func upsertAfterDeleteRevives(backend: StoreBackend) async throws {
        let occurrences = try backend.makeStores().occurrences
        try await occurrences.upsertEventOccurrence(Fixture.occurrence(eventId: "e", date: mar3, status: .skipped))
        try await occurrences.deleteEventOccurrence(eventId: "e", date: mar3)
        try await occurrences.upsertEventOccurrence(Fixture.occurrence(eventId: "e", date: mar3, status: .completed))

        let all = try await occurrences.allEventOccurrences()
        #expect(all.count == 1)
        #expect(all.first?.status == .completed)
    }
}
