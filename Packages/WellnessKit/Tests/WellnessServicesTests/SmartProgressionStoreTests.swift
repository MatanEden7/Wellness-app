import Testing
import Foundation
import WellnessDomain
import WellnessTestSupport
@testable import WellnessServices

@Suite("Smart progression store (W-7)")
struct SmartProgressionStoreTests {
    @Test("state round-trips; empty or unreadable data is a fresh state")
    func roundTrip() {
        let defaults = TestDefaults.make()
        let store = SmartProgressionStore(defaults: defaults)
        #expect(store.load() == .init())
        let state = SmartProgression.State(cycleStart: at(2026, 3, 1), rows: ["r": .init(missStreak: 2)],
                                           processedSessionIds: ["s1"])
        store.save(state)
        #expect(store.load() == state)
        defaults.set(Data("nope".utf8), forKey: SmartProgressionStore.key)
        #expect(store.load() == .init())
        store.save(state)
        store.reset()
        #expect(store.load() == .init())
    }
}
