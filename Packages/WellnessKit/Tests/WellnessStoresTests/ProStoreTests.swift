import Testing
import Foundation
import WellnessServices
import WellnessTestSupport
@testable import WellnessStores

@MainActor
@Suite("Pro store — entitlement, purchase, restore, gift")
struct ProStoreTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private let monthly = ProSubscription(productId: ProProductID.monthly, expiresAt: nil, willRenew: true)

    private func make(_ client: FakeProStoreClient, enabled: Bool = true, clock: TestClock? = nil,
                      defaults: UserDefaults = TestDefaults.make()) -> ProStore {
        ProStore(client: client, defaults: defaults, isEnabled: enabled, firstPaidVersion: "100",
                 now: (clock ?? TestClock(start)).read)
    }

    @Test("switched off: no App Store calls, features follow the flags")
    func offDoesNothing() async {
        let client = FakeProStoreClient()
        client.subscription = monthly
        let store = make(client, enabled: false)
        await store.start()
        await store.loadPlans()
        #expect(store.access == .none)
        #expect(store.plansState == .idle)
        #expect(client.versionReads == 0)
        #expect(store.features == ProFeatures.resolved(hasPro: false, subscriptionEnabled: false))
        #expect(!(await store.purchase(FakeProStoreClient.monthly)))
        #expect(client.purchases.isEmpty)
    }

    @Test("an active subscription gives Pro and unlocks the flagged features")
    func subscribed() async {
        let client = FakeProStoreClient()
        client.subscription = monthly
        let store = make(client)
        await store.start()
        #expect(store.access == .subscribed(monthly))
        #expect(store.features == ProFeatures.resolved(hasPro: true, subscriptionEnabled: true))
    }

    @Test("a transaction update (refund) is picked up without a relaunch")
    func listensForUpdates() async {
        let client = FakeProStoreClient()
        client.subscription = monthly
        let store = make(client)
        await store.start()
        client.subscription = nil
        client.pushUpdate()
        #expect(await eventually { store.access == .none })
    }

    @Test("plans load for the paywall; offline shows the failed state")
    func plans() async {
        let client = FakeProStoreClient()
        let store = make(client)
        await store.loadPlans()
        #expect(store.plansState == .loaded)
        #expect(store.plans.first?.freeTrialDays == 7)

        let offline = FakeProStoreClient()
        offline.plansFail = true
        let failing = make(offline)
        await failing.loadPlans()
        #expect(failing.plansState == .failed)
    }

    @Test("purchase: bought gives Pro; cancelled is silent; pending and errors say so")
    func purchase() async {
        let client = FakeProStoreClient()
        let store = make(client)
        await store.start()

        client.purchaseOutcome = .cancelled
        #expect(!(await store.purchase(FakeProStoreClient.yearly)))
        #expect(store.notice == nil)

        client.purchaseOutcome = .pending
        #expect(!(await store.purchase(FakeProStoreClient.yearly)))
        #expect(store.notice == .purchasePending)

        client.purchaseThrows = true
        #expect(!(await store.purchase(FakeProStoreClient.yearly)))
        #expect(store.notice == .purchaseFailed)

        client.purchaseThrows = false
        client.purchaseOutcome = .purchased
        #expect(await store.purchase(FakeProStoreClient.yearly))
        #expect(store.notice == nil)
        #expect(client.purchases.last == ProProductID.yearly)
        #expect(!store.isWorking)
    }

    @Test("restore brings a subscription back, or says nothing was found")
    func restore() async {
        let client = FakeProStoreClient()
        let store = make(client)
        await store.start()
        #expect(!(await store.restore()))
        #expect(store.notice == .restoreFoundNothing)

        client.restoreFinds = monthly
        #expect(await store.restore())
        #expect(store.notice == nil)
        #expect(store.access == .subscribed(monthly))
    }

    @Test("an early user gets the 30-day gift, then loses it")
    func earlyUserGift() async {
        let client = FakeProStoreClient()
        client.originalVersion = "7"
        let clock = TestClock(start)
        let defaults = TestDefaults.make()
        let store = make(client, clock: clock, defaults: defaults)
        await store.start()
        #expect(store.access == .gift(until: start.addingTimeInterval(30 * 86_400)))
        #expect(store.hasPro)

        clock.advance(by: 31 * 86_400)
        await store.refresh()
        #expect(store.access == .none)
        #expect(store.features.locked == ProFeatures.resolved(hasPro: false, subscriptionEnabled: true).locked)
    }

    @Test("a subscription wins over the gift; a new user gets no gift")
    func giftPrecedence() async {
        let client = FakeProStoreClient()
        client.originalVersion = "7"
        client.subscription = monthly
        let store = make(client)
        await store.start()
        #expect(store.access == .subscribed(monthly))

        let newUser = FakeProStoreClient()
        newUser.originalVersion = "100"
        let fresh = make(newUser)
        await fresh.start()
        #expect(fresh.access == .none)
    }
}
