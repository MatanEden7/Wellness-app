import Testing
import Foundation
import WellnessDomain
import WellnessTestSupport
@testable import WellnessServices

@Suite("Rating prompt store")
struct RatingPromptStoreTests {

    @Test("the first launch starts the quiet period and later launches keep it")
    func firstLaunch() {
        let defaults = TestDefaults.make()
        let clock = TestClock(referenceNow)
        let store = RatingPromptStore(defaults: defaults, now: clock.read, version: "1.0")
        store.noteLaunch()
        clock.now = referenceNow.addingTimeInterval(86_400)
        store.noteLaunch()
        #expect(store.load().firstSeenAt == referenceNow)
    }

    @Test("a claim records the request so the same version never asks again")
    func claimOnce() {
        let defaults = TestDefaults.make()
        let clock = TestClock(referenceNow)
        let store = RatingPromptStore(defaults: defaults, now: clock.read, version: "1.0")
        store.noteLaunch()
        #expect(!store.claim(.personalBest, isOnboarding: false, isInWorkout: false))
        clock.now = referenceNow.addingTimeInterval(4 * 86_400)
        #expect(!store.claim(.personalBest, isOnboarding: false, isInWorkout: true))
        #expect(store.claim(.personalBest, isOnboarding: false, isInWorkout: false))
        #expect(!store.claim(.weeklyGoalMet, isOnboarding: false, isInWorkout: false))
        let reread = RatingPromptStore(defaults: defaults, now: clock.read, version: "1.0").load()
        #expect(reread.requestedAt == [clock.now])
        #expect(reread.lastVersion == "1.0")
    }

    @Test("unreadable stored data reads as a fresh history")
    func garbage() {
        let defaults = TestDefaults.make()
        defaults.set(Data("nope".utf8), forKey: RatingPromptStore.key)
        #expect(RatingPromptStore(defaults: defaults, version: "1.0").load() == RatingPrompt.History())
    }
}
