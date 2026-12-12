import Testing
import Foundation
import WellnessModels
import WellnessDomain
import WellnessTestSupport
@testable import WellnessServices

@Suite("Insight dismissal store")
struct InsightDismissalStoreTests {
    private let insight = Insight(kind: .sleepDebt, tone: .warning, priority: 55)

    @Test("starts empty and keeps a dismissal on the device")
    func roundTrip() {
        let defaults = TestDefaults.make()
        let store = InsightDismissalStore(defaults: defaults)
        #expect(store.load() == InsightDismissals())
        store.dismiss(insight, now: referenceNow)
        let reread = InsightDismissalStore(defaults: defaults).load()
        #expect(reread.isHidden(insight, now: referenceNow.addingTimeInterval(3600)))
    }

    @Test("expired dismissals are dropped on the next save")
    func prunesOnSave() {
        let store = InsightDismissalStore(defaults: TestDefaults.make())
        store.dismiss(insight, now: referenceNow)
        let other = Insight(kind: .volumeDrop, tone: .warning, priority: 65)
        let saved = store.dismiss(other, now: referenceNow.addingTimeInterval(InsightDismissals.cooldown))
        #expect(saved.dismissedAt.count == 1)
        #expect(store.load() == saved)
    }

    @Test("unreadable stored data reads as no dismissals")
    func garbage() {
        let defaults = TestDefaults.make()
        defaults.set(Data("nope".utf8), forKey: InsightDismissalStore.key)
        #expect(InsightDismissalStore(defaults: defaults).load() == InsightDismissals())
    }
}
