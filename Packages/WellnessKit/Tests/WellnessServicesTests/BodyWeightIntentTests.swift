import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessServices

// GAP-1: logging body weight (the App Intent's rule).

@Suite("Body-weight logging")
struct BodyWeightLoggingTests {
    @Test("records an in-range weight at the given time")
    func records() async throws {
        let store = try StoreBackend.swiftData.makeStores().bodyWeight
        try await BodyWeightLogging.record(weightKg: 82, store: store, now: referenceNow)
        let entries = try await store.allBodyWeightEntries()
        #expect(entries.count == 1)
        #expect(entries.first?.kg == 82)
        #expect(entries.first?.recordedAt == referenceNow)
    }

    @Test("rejects anything outside 20–400 kg without storing")
    func rejects() async throws {
        let store = try StoreBackend.swiftData.makeStores().bodyWeight
        for bad in [0.0, 19.99, 400.01, -5, .infinity, .nan] {
            await #expect(throws: BodyWeightLogging.LoggingError.outOfRange) {
                try await BodyWeightLogging.record(weightKg: bad, store: store, now: referenceNow)
            }
        }
        try await BodyWeightLogging.record(weightKg: 20, store: store, now: referenceNow)
        try await BodyWeightLogging.record(weightKg: 400, store: store, now: referenceNow)
        #expect(try await store.allBodyWeightEntries().count == 2)
    }
}
