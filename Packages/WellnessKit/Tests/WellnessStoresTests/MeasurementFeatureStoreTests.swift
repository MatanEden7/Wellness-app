import Foundation
import Testing
import WellnessModels
import WellnessTestSupport
@testable import WellnessStores

@Suite("Body measurements — MeasurementFeatureStore")
@MainActor
struct MeasurementFeatureStoreTests {
    private let jpeg = Data([0xFF, 0xD8, 0xFF, 0xD9])

    @Test("an empty entry is refused; a measured one is saved, oldest first")
    func save() async throws {
        let h = try StoreHarness()
        let store = h.measurements
        #expect(await store.save(BodyMeasurementEntry(recordedAt: at(2026, 3, 1), updatedAt: at(2026, 3, 1))) == false)
        #expect(await store.save(BodyMeasurementEntry(recordedAt: at(2026, 3, 8), waistCm: 80, updatedAt: at(2026, 3, 8))))
        #expect(await store.save(BodyMeasurementEntry(recordedAt: at(2026, 3, 1), waistCm: 81, updatedAt: at(2026, 3, 1))))
        #expect(store.entries.map(\.waistCm) == [81, 80])
        #expect(store.latest?.waistCm == 80)
        #expect(store.entries.allSatisfy { $0.updatedAt == referenceNow })
    }

    @Test("saving without a photo deletes its file; deleting the entry deletes the rest")
    func photosFollowTheEntry() async throws {
        let h = try StoreHarness()
        let store = h.measurements
        let p1 = try #require(store.addPhoto(jpeg))
        let p2 = try #require(store.addPhoto(jpeg))
        var e = BodyMeasurementEntry(recordedAt: at(2026, 3, 1), photoIds: [p1, p2], updatedAt: at(2026, 3, 1))
        #expect(await store.save(e))
        #expect(store.photoData(p1) == jpeg)

        e.photoIds = [p2]
        #expect(await store.save(e))
        #expect(store.photoData(p1) == nil)
        #expect(store.photoData(p2) == jpeg)

        #expect(await store.delete(id: e.id))
        #expect(store.entries.isEmpty)
        #expect(store.photoData(p2) == nil)
    }

    @Test("photos no entry refers to are removed; discarded editor photos go at once")
    func orphans() async throws {
        let h = try StoreHarness()
        let store = h.measurements
        let kept = try #require(store.addPhoto(jpeg))
        let orphan = try #require(store.addPhoto(jpeg))
        let discarded = try #require(store.addPhoto(jpeg))
        await store.save(BodyMeasurementEntry(recordedAt: at(2026, 3, 1), photoIds: [kept], updatedAt: at(2026, 3, 1)))
        store.discardPhotos([discarded])
        #expect(store.photoData(discarded) == nil)
        #expect(store.removeOrphanPhotos() == 1)
        #expect(store.photoData(orphan) == nil)
        #expect(store.photoData(kept) == jpeg)
    }
}
