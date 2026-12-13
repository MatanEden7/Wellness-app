import Foundation
import Testing
import WellnessModels
import WellnessPersistence
import WellnessTestSupport

@Suite("FastingStore and BodyMeasurementStore contract")
struct FastingAndMeasurementContractTests {
    private func fast(_ id: String, _ start: Date, ended: Date? = nil) -> FastingSession {
        FastingSession(id: id, startedAt: start, targetMinutes: 960, preset: .sixteenEight,
                       endedAt: ended, updatedAt: start)
    }

    @Test("fasts round-trip every field, oldest first, and save replaces", arguments: StoreBackend.allCases)
    func fastingRoundTrip(backend: StoreBackend) async throws {
        let store = try backend.makeStores().fasting
        let late = fast("b", at(2026, 3, 2, 20))
        let early = FastingSession(id: "a", startedAt: at(2026, 3, 1, 20), targetMinutes: 840, preset: .custom,
                                   endedAt: at(2026, 3, 2, 11), updatedAt: at(2026, 3, 2, 11))
        try await store.saveFastingSession(late)
        try await store.saveFastingSession(early)
        #expect(try await store.allFastingSessions() == [early, late])
        #expect(try await store.fastingSession(byId: "a") == early)

        var ended = late
        ended.endedAt = at(2026, 3, 3, 12)
        try await store.saveFastingSession(ended)
        #expect(try await store.allFastingSessions().count == 2)
        #expect(try await store.fastingSession(byId: "b")?.endedAt == at(2026, 3, 3, 12))
    }

    @Test("deleting a fast hides it; saving it again brings it back", arguments: StoreBackend.allCases)
    func fastingDelete(backend: StoreBackend) async throws {
        let store = try backend.makeStores().fasting
        try await store.saveFastingSession(fast("a", at(2026, 3, 1, 20)))
        try await store.deleteFastingSession(id: "a")
        #expect(try await store.allFastingSessions().isEmpty)
        #expect(try await store.fastingSession(byId: "a") == nil)
        try await store.saveFastingSession(fast("a", at(2026, 3, 1, 21)))
        #expect(try await store.fastingSession(byId: "a")?.startedAt == at(2026, 3, 1, 21))
    }

    @Test("measurements round-trip every field (photo ids too), oldest first", arguments: StoreBackend.allCases)
    func measurementRoundTrip(backend: StoreBackend) async throws {
        let store = try backend.makeStores().measurements
        let b = BodyMeasurementEntry(id: "b", recordedAt: at(2026, 3, 8), waistCm: 80, updatedAt: at(2026, 3, 8))
        let a = BodyMeasurementEntry(id: "a", recordedAt: at(2026, 3, 1), waistCm: 81, chestCm: 100, hipsCm: 98,
                                     armCm: 35, thighCm: 58, note: "morning", photoIds: ["p1", "p2"],
                                     updatedAt: at(2026, 3, 1))
        try await store.saveBodyMeasurement(b)
        try await store.saveBodyMeasurement(a)
        #expect(try await store.allBodyMeasurements() == [a, b])
        #expect(try await store.bodyMeasurement(byId: "a") == a)

        try await store.deleteBodyMeasurement(id: "a")
        #expect(try await store.allBodyMeasurements() == [b])
        #expect(try await store.bodyMeasurement(byId: "a") == nil)
        try await store.saveBodyMeasurement(a)
        #expect(try await store.allBodyMeasurements().count == 2)
    }
}
