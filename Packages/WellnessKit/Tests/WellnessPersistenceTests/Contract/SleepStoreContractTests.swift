import Testing
import Foundation
import WellnessModels
import WellnessPersistence
import WellnessTestSupport

@Suite("SleepStore contract")
struct SleepStoreContractTests {

    @Test("insert stores every field and every read method finds it", arguments: StoreBackend.allCases)
    func insertRoundTrips(backend: StoreBackend) async throws {
        let sleep = try backend.makeStores().sleep
        let entry = Fixture.sleep(
            id: "s", startedAt: at(2026, 3, 1, 23), endedAt: at(2026, 3, 2, 7), quality: 4,
            note: "ok", sourceEventId: "ev")
        try await sleep.insertSleepEntry(entry)

        #expect(try await sleep.sleepEntry(byId: "s") == entry)
        #expect(try await sleep.allSleepEntries() == [entry])
        #expect(try await sleep.recentSleepEntries(limit: 5) == [entry])
        #expect(try await sleep.sleepEntry(byId: "missing") == nil)
    }

    @Test("insert of an existing id upserts instead of duplicating", arguments: StoreBackend.allCases)
    func insertUpserts(backend: StoreBackend) async throws {
        let sleep = try backend.makeStores().sleep
        try await sleep.insertSleepEntry(Fixture.sleep(id: "s", quality: 2))
        try await sleep.insertSleepEntry(Fixture.sleep(id: "s", quality: 5))

        let all = try await sleep.allSleepEntries()
        #expect(all.count == 1)
        #expect(all.first?.quality == 5)
    }

    @Test("update edits times, quality and note but keeps the event link", arguments: StoreBackend.allCases)
    func updateKeepsSourceEvent(backend: StoreBackend) async throws {
        let sleep = try backend.makeStores().sleep
        let start = at(2026, 3, 1, 23)
        try await sleep.insertSleepEntry(Fixture.sleep(
            id: "s", startedAt: start, endedAt: start.addingTimeInterval(3600), sourceEventId: "ev-2"))

        // A caller rebuilding the model from scratch.
        try await sleep.updateSleepEntry(Fixture.sleep(
            id: "s", startedAt: start, endedAt: start.addingTimeInterval(7200), quality: 4, note: "n"))

        let stored = try #require(try await sleep.sleepEntry(byId: "s"))
        #expect(stored.endedAt == start.addingTimeInterval(7200))
        #expect(stored.quality == 4)
        #expect(stored.note == "n")
        #expect(stored.sourceEventId == "ev-2")
    }

    @Test("update of an id that does not exist stores nothing", arguments: StoreBackend.allCases)
    func updateOfMissingIsNoOp(backend: StoreBackend) async throws {
        let sleep = try backend.makeStores().sleep
        try await sleep.updateSleepEntry(Fixture.sleep(id: "ghost"))
        #expect(try await sleep.allSleepEntries().isEmpty)
    }

    @Test("delete hides the row from every read method", arguments: StoreBackend.allCases)
    func deleteHidesFromEveryRead(backend: StoreBackend) async throws {
        let sleep = try backend.makeStores().sleep
        try await sleep.insertSleepEntry(Fixture.sleep(id: "gone", startedAt: at(2026, 3, 1, 23)))
        try await sleep.insertSleepEntry(Fixture.sleep(id: "kept", startedAt: at(2026, 3, 2, 23)))

        try await sleep.deleteSleepEntry(id: "gone")

        #expect(try await sleep.sleepEntry(byId: "gone") == nil)
        #expect(try await sleep.allSleepEntries().map(\.id) == ["kept"])
        #expect(try await sleep.recentSleepEntries(limit: 10).map(\.id) == ["kept"])
        #expect(try await sleep.sleepEntriesInRange(start: at(2026, 3, 1, 0), end: at(2026, 3, 4, 0)).map(\.id) == ["kept"])
    }

    @Test("re-inserting a deleted id revives it", arguments: StoreBackend.allCases)
    func reinsertRevives(backend: StoreBackend) async throws {
        let sleep = try backend.makeStores().sleep
        try await sleep.insertSleepEntry(Fixture.sleep(id: "s", quality: 1))
        try await sleep.deleteSleepEntry(id: "s")
        try await sleep.insertSleepEntry(Fixture.sleep(id: "s", quality: 3))

        #expect(try await sleep.allSleepEntries().map(\.quality) == [3])
    }

    @Test("recentSleepEntries returns `limit` live entries newest first, even when the newest are deleted",
          arguments: StoreBackend.allCases)
    func recentFiltersBeforeLimit(backend: StoreBackend) async throws {
        let sleep = try backend.makeStores().sleep
        for n in 0..<8 {
            try await sleep.insertSleepEntry(Fixture.sleep(id: "s\(n)", startedAt: at(2026, 3, 1 + n, 23)))
        }
        for n in 5..<8 { try await sleep.deleteSleepEntry(id: "s\(n)") }

        #expect(try await sleep.recentSleepEntries(limit: 5).map(\.id) == ["s4", "s3", "s2", "s1", "s0"])
    }

    @Test("sleepEntriesInRange includes startedAt == start and excludes startedAt == end",
          arguments: StoreBackend.allCases)
    func rangeBoundaries(backend: StoreBackend) async throws {
        let sleep = try backend.makeStores().sleep
        let start = at(2026, 3, 2, 0), end = at(2026, 3, 3, 0)
        for (id, when) in [("before", start.addingTimeInterval(-1)), ("atStart", start),
                           ("inside", at(2026, 3, 2, 12)), ("atEnd", end)] {
            try await sleep.insertSleepEntry(Fixture.sleep(id: id, startedAt: when))
        }

        let found = try await sleep.sleepEntriesInRange(start: start, end: end)
        #expect(Set(found.map(\.id)) == ["atStart", "inside"])
    }
}
