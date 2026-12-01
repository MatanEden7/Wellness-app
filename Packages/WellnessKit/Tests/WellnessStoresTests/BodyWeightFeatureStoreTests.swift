import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessStores

@Suite("Body weight — BodyWeightFeatureStore")
struct BodyWeightStoreTests {

    @Test("accepts 20–400 kg and rejects everything else")
    @MainActor func validation() async throws {
        let store = try StoreHarness().bodyWeight
        #expect(await store.add(kg: 82.5))
        #expect(await store.add(kg: 20))
        #expect(await store.add(kg: 400))
        #expect(await store.add(kg: 19.9) == false)
        #expect(await store.add(kg: 400.1) == false)
        #expect(await store.add(kg: .nan) == false)
        #expect(await store.add(kg: -70) == false)
        #expect(store.entries.count == 3)
    }

    @Test("add, edit and delete round trip; newest first")
    @MainActor func crud() async throws {
        let store = try StoreHarness().bodyWeight
        await store.add(kg: 81, at: at(2026, 3, 1))
        await store.add(kg: 80, at: at(2026, 3, 8))
        #expect(store.entries.map(\.kg) == [80, 81])
        #expect(store.latest?.kg == 80)

        var newest = try #require(store.entries.first)
        newest.kg = 79.4
        #expect(await store.update(newest))
        #expect(store.entries.first?.kg == 79.4)
        newest.kg = 500
        #expect(await store.update(newest) == false)             // invalid edit refused
        #expect(store.entries.first?.kg == 79.4)

        #expect(await store.delete(id: newest.id))
        #expect(store.entries.map(\.kg) == [81])
    }

    @Test("a new entry defaults to the injected now")
    @MainActor func defaultsToNow() async throws {
        let store = try StoreHarness(now: at(2026, 3, 10)).bodyWeight
        await store.add(kg: 70)
        #expect(store.entries.first?.recordedAt == at(2026, 3, 10))
    }
}
