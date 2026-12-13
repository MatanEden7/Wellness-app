import Foundation
import Testing
import WellnessModels
import WellnessTestSupport
@testable import WellnessStores

@Suite("Intermittent fasting — FastingFeatureStore")
@MainActor
struct FastingFeatureStoreTests {
    @Test("start saves a running fast with the preset, remembers it and posts the end notification")
    func start() async throws {
        let h = try StoreHarness()
        let store = h.fasting
        #expect(await store.start(preset: .eighteenSix))
        let active = try #require(store.active)
        #expect(active.startedAt == referenceNow)
        #expect(active.targetMinutes == 18 * 60)
        #expect(active.preset == .eighteenSix)
        #expect(store.preset == .eighteenSix)
        #expect(h.fastingNotifier.calls == [.schedule(active)])
        #expect(try await h.data.allFastingSessions() == [active])
    }

    @Test("only one fast runs at a time")
    func oneAtATime() async throws {
        let h = try StoreHarness()
        #expect(await h.fasting.start(preset: .sixteenEight))
        #expect(await h.fasting.start(preset: .twentyFour) == false)
        #expect(try await h.data.allFastingSessions().count == 1)
    }

    @Test("stop ends the fast now, moves it to the history and withdraws the notification")
    func stop() async throws {
        let h = try StoreHarness()
        await h.fasting.start(preset: .sixteenEight)
        h.clock.advance(by: 17 * 3600)
        #expect(await h.fasting.stop())
        #expect(h.fasting.active == nil)
        let done = try #require(h.fasting.history.first)
        #expect(done.endedAt == referenceNow.addingTimeInterval(17 * 3600))
        #expect(h.fasting.summary.completed == 1)
        #expect(h.fastingNotifier.calls.last == .cancel)
        #expect(await h.fasting.stop() == false, "nothing left to stop")
    }

    @Test("custom hours are remembered and clamped; a backdated start is limited to a day, never the future")
    func customAndBackdate() async throws {
        let h = try StoreHarness()
        await h.fasting.start(preset: .custom, customHours: 30,
                              startedAt: referenceNow.addingTimeInterval(-3 * 24 * 3600))
        let a = try #require(h.fasting.active)
        #expect(a.targetMinutes == 24 * 60)
        #expect(h.fasting.customHours == 24)
        #expect(a.startedAt == referenceNow.addingTimeInterval(-FastingFeatureStore.maxBackdate))
        await h.fasting.delete(id: a.id)

        await h.fasting.start(preset: .sixteenEight, startedAt: referenceNow.addingTimeInterval(3600))
        #expect(h.fasting.active?.startedAt == referenceNow)
    }

    @Test("deleting the running fast discards it and withdraws the notification")
    func deleteActive() async throws {
        let h = try StoreHarness()
        await h.fasting.start(preset: .sixteenEight)
        let id = try #require(h.fasting.active?.id)
        #expect(await h.fasting.delete(id: id))
        #expect(h.fasting.active == nil)
        #expect(h.fasting.history.isEmpty)
        #expect(h.fastingNotifier.calls.last == .cancel)
    }

    @Test("refresh re-posts a fast still running and withdraws one past its target")
    func refresh() async throws {
        let h = try StoreHarness()
        await h.fasting.start(preset: .sixteenEight)
        let active = try #require(h.fasting.active)
        await h.fasting.refreshNotification()
        #expect(h.fastingNotifier.calls.last == .schedule(active))
        h.clock.advance(by: 16 * 3600)
        await h.fasting.refreshNotification()
        #expect(h.fastingNotifier.calls.last == .cancel)
    }

    @Test("two running fasts (two devices) load as the newest one")
    func newestActiveWins() async throws {
        let h = try StoreHarness()
        let old = FastingSession(id: "old", startedAt: at(2026, 3, 9, 20), targetMinutes: 960,
                                 preset: .sixteenEight, updatedAt: at(2026, 3, 9, 20))
        let new = FastingSession(id: "new", startedAt: at(2026, 3, 10, 8), targetMinutes: 960,
                                 preset: .sixteenEight, updatedAt: at(2026, 3, 10, 8))
        try await h.data.saveFastingSession(old)
        try await h.data.saveFastingSession(new)
        await h.fasting.load()
        #expect(h.fasting.active?.id == "new")
    }
}
