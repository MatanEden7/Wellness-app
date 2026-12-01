import Testing
import Foundation
import WellnessModels
import WellnessPersistence
import WellnessTestSupport

@Suite("BodyWeightStore contract")
struct BodyWeightStoreContractTests {

    @Test("insert stores every field and every read method finds it", arguments: StoreBackend.allCases)
    func insertRoundTrips(backend: StoreBackend) async throws {
        let weights = try backend.makeStores().bodyWeight
        let entry = Fixture.bodyWeight(id: "bw", recordedAt: at(2026, 3, 1, 7), kg: 82.5, note: "Morning")
        try await weights.insertBodyWeightEntry(entry)

        #expect(try await weights.bodyWeightEntry(byId: "bw") == entry)
        #expect(try await weights.allBodyWeightEntries() == [entry])
        #expect(try await weights.recentBodyWeightEntries(limit: 5) == [entry])
        #expect(try await weights.bodyWeightEntry(byId: "missing") == nil)
    }

    @Test("insert of an existing id upserts instead of duplicating", arguments: StoreBackend.allCases)
    func insertUpserts(backend: StoreBackend) async throws {
        let weights = try backend.makeStores().bodyWeight
        try await weights.insertBodyWeightEntry(Fixture.bodyWeight(id: "bw", kg: 80))
        try await weights.insertBodyWeightEntry(Fixture.bodyWeight(id: "bw", kg: 79))

        #expect(try await weights.allBodyWeightEntries().map(\.kg) == [79])
    }

    @Test("update rewrites the stored entry", arguments: StoreBackend.allCases)
    func updateRewrites(backend: StoreBackend) async throws {
        let weights = try backend.makeStores().bodyWeight
        try await weights.insertBodyWeightEntry(Fixture.bodyWeight(id: "bw", kg: 82.5, note: "Morning"))

        var edited = Fixture.bodyWeight(id: "bw", kg: 82.0, note: "Evening")
        edited.recordedAt = at(2026, 3, 1, 20)
        try await weights.updateBodyWeightEntry(edited)

        let stored = try #require(try await weights.bodyWeightEntry(byId: "bw"))
        #expect(stored.kg == 82.0)
        #expect(stored.note == "Evening")
        #expect(stored.recordedAt == at(2026, 3, 1, 20))
        #expect(try await weights.allBodyWeightEntries().count == 1)
    }

    @Test("update of an id that does not exist stores nothing", arguments: StoreBackend.allCases)
    func updateOfMissingIsNoOp(backend: StoreBackend) async throws {
        let weights = try backend.makeStores().bodyWeight
        try await weights.updateBodyWeightEntry(Fixture.bodyWeight(id: "ghost"))
        #expect(try await weights.allBodyWeightEntries().isEmpty)
    }

    @Test("delete hides the row from every read method", arguments: StoreBackend.allCases)
    func deleteHidesFromEveryRead(backend: StoreBackend) async throws {
        let weights = try backend.makeStores().bodyWeight
        try await weights.insertBodyWeightEntry(Fixture.bodyWeight(id: "gone", recordedAt: at(2026, 3, 1)))
        try await weights.insertBodyWeightEntry(Fixture.bodyWeight(id: "kept", recordedAt: at(2026, 3, 2)))

        try await weights.deleteBodyWeightEntry(id: "gone")

        #expect(try await weights.bodyWeightEntry(byId: "gone") == nil)
        #expect(try await weights.allBodyWeightEntries().map(\.id) == ["kept"])
        #expect(try await weights.recentBodyWeightEntries(limit: 10).map(\.id) == ["kept"])
        #expect(try await weights.bodyWeightEntriesInRange(start: at(2026, 3, 1, 0), end: at(2026, 3, 5, 0)).map(\.id) == ["kept"])
    }

    @Test("re-inserting a deleted id revives it", arguments: StoreBackend.allCases)
    func reinsertRevives(backend: StoreBackend) async throws {
        let weights = try backend.makeStores().bodyWeight
        try await weights.insertBodyWeightEntry(Fixture.bodyWeight(id: "bw", kg: 80))
        try await weights.deleteBodyWeightEntry(id: "bw")
        try await weights.insertBodyWeightEntry(Fixture.bodyWeight(id: "bw", kg: 81))

        #expect(try await weights.allBodyWeightEntries().map(\.kg) == [81])
    }

    @Test("recentBodyWeightEntries returns `limit` live entries newest first, even when the newest are deleted",
          arguments: StoreBackend.allCases)
    func recentFiltersBeforeLimit(backend: StoreBackend) async throws {
        let weights = try backend.makeStores().bodyWeight
        for n in 0..<8 {
            try await weights.insertBodyWeightEntry(Fixture.bodyWeight(id: "b\(n)", recordedAt: at(2026, 3, 1 + n)))
        }
        for n in 5..<8 { try await weights.deleteBodyWeightEntry(id: "b\(n)") }

        #expect(try await weights.recentBodyWeightEntries(limit: 5).map(\.id) == ["b4", "b3", "b2", "b1", "b0"])
    }

    @Test("bodyWeightEntriesInRange is oldest first, includes recordedAt == start and excludes recordedAt == end",
          arguments: StoreBackend.allCases)
    func rangeBoundaries(backend: StoreBackend) async throws {
        let weights = try backend.makeStores().bodyWeight
        let start = at(2026, 3, 2, 0), end = at(2026, 3, 4, 0)
        // Inserted out of order on purpose.
        for (id, when) in [("atEnd", end), ("late", at(2026, 3, 3, 12)), ("before", start.addingTimeInterval(-1)),
                           ("atStart", start)] {
            try await weights.insertBodyWeightEntry(Fixture.bodyWeight(id: id, recordedAt: when))
        }

        #expect(try await weights.bodyWeightEntriesInRange(start: start, end: end).map(\.id) == ["atStart", "late"])
    }
}
