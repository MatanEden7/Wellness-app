import Foundation
import Testing
import WellnessModels
import WellnessTestSupport
@testable import WellnessStores

/// When the database throws, every feature store raises `didFail` (the screen's alert),
/// reports the action as not done, and keeps what it had already loaded. One test per
/// store, over `FlakyStores`: the same data, then a switch that makes every call throw.
@Suite("Feature stores — a failing database raises didFail and changes nothing")
@MainActor
struct StoreFailurePathTests {
    @Test("measurements: load, save and delete raise didFail; the entry is kept")
    func measurements() async throws {
        let h = try StoreHarness()
        let store = h.flakyMeasurements()
        let entry = BodyMeasurementEntry(recordedAt: at(2026, 3, 1), waistCm: 80, updatedAt: at(2026, 3, 1))
        #expect(await store.save(entry))

        h.flaky.failing = true
        await store.load()
        #expect(store.didFail)
        #expect(store.entries.map(\.waistCm) == [80])

        store.didFail = false
        #expect(await store.save(entry) == false)
        #expect(store.didFail)

        store.didFail = false
        #expect(await store.delete(id: entry.id) == false)
        #expect(store.didFail)

        h.flaky.failing = false
        #expect(try await h.data.allBodyMeasurements().map(\.id) == [entry.id])
    }

    @Test("measurements: a photo that can't be written returns nil and raises didFail")
    func photoWriteFails() async throws {
        let h = try StoreHarness()
        // A file where the photo folder should be: nothing can be written inside it.
        let blocked = URL.temporaryDirectory.appending(path: "blocked-photos-\(UUID().uuidString)")
        try Data([1]).write(to: blocked)
        defer { try? FileManager.default.removeItem(at: blocked) }
        let store = MeasurementFeatureStore(
            store: h.data, photos: ProgressPhotoStore(directory: blocked), now: h.clock.read)
        #expect(store.addPhoto(Data([0xFF, 0xD8, 0xFF, 0xD9])) == nil)
        #expect(store.didFail)
    }

    @Test("fasting: load, start, stop and delete raise didFail; the running fast is kept")
    func fasting() async throws {
        let h = try StoreHarness()
        let store = h.flakyFasting()
        #expect(await store.start(preset: .sixteenEight))
        let running = try #require(store.active)

        h.flaky.failing = true
        await store.load()
        #expect(store.didFail)
        #expect(store.active?.id == running.id)

        store.didFail = false
        #expect(await store.stop() == false)
        #expect(store.didFail)

        store.didFail = false
        #expect(await store.delete(id: running.id) == false)
        #expect(store.didFail)

        h.flaky.failing = false
        #expect(try await h.data.fastingSession(byId: running.id)?.endedAt == nil)
    }

    @Test("fasting: a start that can't be saved schedules no notification")
    func fastingStartFails() async throws {
        let h = try StoreHarness()
        let store = h.flakyFasting()
        await store.load()
        h.flaky.failing = true
        #expect(await store.start(preset: .sixteenEight) == false)
        #expect(store.didFail)
        #expect(h.fastingNotifier.calls.isEmpty)
    }

    @Test("water: load, add, remove and a back-dated add raise didFail; the count is kept")
    func water() async throws {
        let h = try StoreHarness()
        let store = h.flakyWater()
        await store.load()
        #expect(await store.addGlass())
        #expect(store.glasses == 1)

        h.flaky.failing = true
        await store.load()
        #expect(store.didFail)
        #expect(store.glasses == 1)

        store.didFail = false
        #expect(await store.addGlass() == false)
        #expect(store.didFail)

        store.didFail = false
        #expect(await store.removeGlass() == false)
        #expect(store.didFail)

        store.didFail = false
        #expect(await store.addGlasses(2, on: LocalDate(year: 2026, month: 3, day: 9)) == false)
        #expect(store.didFail)

        h.flaky.failing = false
        #expect(store.glasses == 1)
    }

    @Test("body weight: load, add, update and delete raise didFail; entries are kept")
    func bodyWeight() async throws {
        let h = try StoreHarness()
        let store = h.flakyBodyWeight()
        #expect(await store.add(kg: 80))
        let entry = try #require(store.latest)

        h.flaky.failing = true
        await store.load()
        #expect(store.didFail)
        #expect(store.entries.map(\.id) == [entry.id])

        store.didFail = false
        #expect(await store.add(kg: 79) == false)
        #expect(store.didFail)

        store.didFail = false
        var heavier = entry
        heavier.kg = 81
        #expect(await store.update(heavier) == false)
        #expect(store.didFail)

        store.didFail = false
        #expect(await store.delete(id: entry.id) == false)
        #expect(store.didFail)
        #expect(store.isLoading == false)
    }

    @Test("sleep: load and a range read raise didFail; the range comes back empty")
    func sleep() async throws {
        let h = try StoreHarness()
        let store = h.flakySleep()
        try await store.insertSleep(Fixture.sleep(id: "n", startedAt: at(2026, 3, 9, 23), endedAt: at(2026, 3, 10, 7)))

        h.flaky.failing = true
        await store.load()
        #expect(store.didFail)

        store.didFail = false
        #expect(await store.entriesInRange(start: at(2026, 3, 1), end: at(2026, 3, 11)).isEmpty)
        #expect(store.didFail)
    }
}
