import Testing
import Foundation
import WellnessModels
import WellnessServices
import WellnessTestSupport
@testable import WellnessStores

@MainActor
@Suite("Apple Health store")
struct HealthStoreTests {
    private func makeStore(_ source: FakeHealthSource) -> HealthFeatureStore {
        HealthFeatureStore(source: source, prefs: Preferences(suiteName: "health-\(UUID().uuidString)"),
                           now: { referenceNow })
    }

    @Test("nothing is read or written before the user connects")
    func offUntilConnected() async {
        let source = FakeHealthSource()
        source.summary = HealthDaySummary(steps: 5000)
        let store = makeStore(source)
        await store.refresh()
        await store.record(weightKg: 80, at: referenceNow)
        #expect(!store.isEnabled)
        #expect(store.today.isEmpty)
        #expect(source.savedWeights.isEmpty)
    }

    @Test("connecting asks permission once, then imports and hands nights on")
    func connectImports() async {
        let source = FakeHealthSource()
        source.summary = HealthDaySummary(steps: 8200, activeEnergyKcal: 410)
        source.sleep = [HealthSleepSample(start: at(2026, 3, 9, 23), end: at(2026, 3, 10, 7))]
        source.weights = [HealthWeightSample(id: "x", date: at(2026, 3, 10, 7), kg: 79.5)]
        source.healthWorkouts = [
            HealthWorkout(id: "run", activity: .running, start: at(2026, 3, 9, 7), end: at(2026, 3, 9, 7, 30), sourceName: "Workout"),
            HealthWorkout(id: "own", activity: .strength, start: at(2026, 3, 8, 18), end: at(2026, 3, 8, 19),
                          sourceName: "Wellness", isFromThisApp: true),
        ]
        let store = makeStore(source)
        var handedOn: [SleepEntry] = []
        store.onRefresh = { handedOn = $0.sleep }

        let ok = await store.connect()

        #expect(ok)
        #expect(source.authorizationRequests == 1)
        #expect(store.today.steps == 8200)
        #expect(store.workouts.map(\.id) == ["run"])
        #expect(store.weighIns.map(\.id) == ["hk:x"])
        #expect(handedOn.count == 1)
    }

    @Test("a refused permission sheet leaves Health off")
    func refusedStaysOff() async {
        let source = FakeHealthSource()
        source.authorizationError = CocoaError(.userCancelled)
        let store = makeStore(source)
        #expect(await store.connect() == false)
        #expect(!store.isEnabled)
        #expect(store.didFail)
    }

    @Test("once connected, the user's logs are written; imported nights are not")
    func writesOwnLogsOnly() async {
        let source = FakeHealthSource()
        let store = makeStore(source)
        await store.connect()
        await store.record(session: Fixture.session(startedAt: at(2026, 3, 10, 18), endedAt: at(2026, 3, 10, 19)))
        await store.record(session: Fixture.session(startedAt: at(2026, 3, 10, 20)))
        await store.record(weightKg: 80, at: referenceNow)
        await store.record(sleep: Fixture.sleep(startedAt: at(2026, 3, 9, 23), endedAt: at(2026, 3, 10, 7)))
        await store.record(sleep: Fixture.sleep(id: "hk:sleep:1", startedAt: at(2026, 3, 8, 23), endedAt: at(2026, 3, 9, 7)))
        #expect(source.savedWorkouts.count == 1)
        #expect(source.savedWeights.count == 1)
        #expect(source.savedSleep.count == 1)
    }

    @Test("disconnecting clears the imports")
    func disconnectClears() async {
        let source = FakeHealthSource()
        source.summary = HealthDaySummary(steps: 100)
        let store = makeStore(source)
        await store.connect()
        store.disconnect()
        #expect(!store.isEnabled)
        #expect(store.today.isEmpty)
    }

    @Test("a device without Health can't connect")
    func unavailable() async {
        let store = makeStore(FakeHealthSource(isAvailable: false))
        #expect(!store.isAvailable)
        #expect(await store.connect() == false)
    }
}

@MainActor
@Suite("Sleep store — Health nights merged")
struct SleepHealthMergeTests {
    @Test("Health nights count toward last night and the week, and stay read-only")
    func importedNightsCount() async throws {
        let h = try StoreHarness()
        await h.sleep.load()
        h.sleep.importedNights = [Fixture.sleep(id: "hk:sleep:1", startedAt: at(2026, 3, 9, 23), endedAt: at(2026, 3, 10, 6))]
        #expect(h.sleep.lastNightHours == 7)
        #expect(h.sleep.nights.first?.isImported == true)
    }
}
