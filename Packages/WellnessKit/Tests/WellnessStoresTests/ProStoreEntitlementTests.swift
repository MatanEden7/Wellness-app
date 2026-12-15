import Testing
import Foundation
import WellnessServices
import WellnessTestSupport
@testable import WellnessStores

// The Pro entitlement as the app sees it. StoreKit decides the state (`StoreKitProClient`,
// device only): it hands back the current verified subscription — active, in a free
// trial, or in the billing grace period — and nothing once it has expired, been
// revoked (Family Sharing ended) or refunded. These tests drive `ProStore` through each
// of those answers with the fake client behind `ProStoreClient`.

@MainActor
@Suite("Pro store — entitlement states, restore, offline launch")
struct ProStoreEntitlementTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func sub(_ id: String = ProProductID.yearly, expires: TimeInterval? = 86_400 * 300,
                     renews: Bool = true, trial: Bool = false) -> ProSubscription {
        ProSubscription(productId: id, expiresAt: expires.map { start.addingTimeInterval($0) },
                        willRenew: renews, isInTrial: trial)
    }

    private func make(_ client: FakeProStoreClient, clock: TestClock? = nil,
                      defaults: UserDefaults = TestDefaults.make(), enabled: Bool = true) -> ProStore {
        ProStore(client: client, defaults: defaults, isEnabled: enabled, firstPaidVersion: "100",
                 now: (clock ?? TestClock(start)).read)
    }

    private let allFlags = Set(ProFeature.allCases)

    // MARK: States

    @Test("none: no subscription and not an early user — every flagged feature locked")
    func none() async {
        let client = FakeProStoreClient()
        client.originalVersion = "120"
        let store = make(client)
        await store.start()
        #expect(store.access == .none && !store.hasPro)
        #expect(store.features == ProFeatures.resolved(hasPro: false, subscriptionEnabled: true))
    }

    @Test("active, in a free trial, or in the billing grace period: Pro")
    func activeTrialGrace() async {
        for state in [sub(), sub(trial: true), sub(expires: -86_400, renews: true)] {   // grace: past its date
            let client = FakeProStoreClient()
            client.subscription = state
            let store = make(client)
            await store.start()
            #expect(store.access == .subscribed(state))
            #expect(store.features == ProFeatures.resolved(hasPro: true, subscriptionEnabled: true))
        }
    }

    @Test("expired, revoked or refunded while the app runs: Pro goes at the next transaction update")
    func endsWithoutRelaunch() async {
        for _ in ["expired", "revoked", "refunded"] {
            let client = FakeProStoreClient()
            client.subscription = sub()
            let store = make(client)
            await store.start()
            #expect(store.hasPro)
            client.subscription = nil                       // StoreKit no longer lists it
            client.pushUpdate()
            #expect(await eventually { !store.hasPro })
            #expect(store.access == .none)
        }
    }

    @Test("a refund during the early-user gift falls back to the gift, not to nothing")
    func refundDuringGift() async {
        let client = FakeProStoreClient()
        client.originalVersion = "7"
        client.subscription = sub()
        let store = make(client)
        await store.start()
        client.subscription = nil
        await store.refresh()
        #expect(store.access == .gift(until: start.addingTimeInterval(30 * 86_400)))
    }

    @Test("a plan switch (monthly → yearly) is the new subscription; period follows the product")
    func planSwitch() async {
        let client = FakeProStoreClient()
        client.subscription = sub(ProProductID.monthly)
        let store = make(client)
        await store.start()
        #expect(store.access == .subscribed(sub(ProProductID.monthly)))
        client.subscription = sub(ProProductID.yearly)
        client.pushUpdate()
        #expect(await eventually { store.access == .subscribed(sub(ProProductID.yearly)) })
        #expect(sub(ProProductID.monthly).period == .month && sub(ProProductID.yearly).period == .year)
        #expect(sub("com.other.product").period == nil)
    }

    // MARK: Restore

    @Test("restore: finds the subscription; finds nothing; fails; a gift isn't a restored purchase")
    func restore() async {
        let client = FakeProStoreClient()
        let store = make(client)
        await store.start()

        client.restoreThrows = true
        #expect(!(await store.restore()))
        #expect(store.notice == .restoreFailed && !store.isWorking)

        client.restoreThrows = false
        client.restoreFinds = sub()
        #expect(await store.restore())
        #expect(store.notice == nil && store.access == .subscribed(sub()))

        let gifted = FakeProStoreClient()
        gifted.originalVersion = "7"
        let giftStore = make(gifted)
        await giftStore.start()
        #expect(await giftStore.restore())                  // still has Pro (the gift)…
        #expect(giftStore.notice == .restoreFoundNothing)   // …but no purchase was found
    }

    @Test("switched off: restore, purchase, plans and refresh make no App Store call")
    func offMakesNoCalls() async {
        let client = FakeProStoreClient()
        client.subscription = sub()
        let store = make(client, enabled: false)
        await store.start(); await store.refresh(); await store.loadPlans()
        #expect(!(await store.restore()))
        #expect(!(await store.purchase(FakeProStoreClient.yearly)))
        #expect(client.subscriptionReads == 0 && client.purchases.isEmpty && store.plansState == .idle)
        #expect(store.features == ProFeatures.resolved(hasPro: false, subscriptionEnabled: false))
    }

    // MARK: Persistence and the offline launch

    @Test("offline launch: the on-device entitlement gives Pro while the paywall's plans fail")
    func offlineLaunch() async {
        let client = FakeProStoreClient()
        client.subscription = sub()          // StoreKit's on-device cache, no network needed
        client.plansFail = true
        let store = make(client)
        await store.start()
        await store.loadPlans()
        #expect(store.hasPro && store.plansState == .failed)
    }

    @Test("first launch offline: no gift until the download version is known, then it starts that day")
    func firstLaunchOffline() async {
        let client = FakeProStoreClient()
        client.originalVersion = nil          // AppTransaction can't be read yet
        let clock = TestClock(start)
        let defaults = TestDefaults.make()
        let store = make(client, clock: clock, defaults: defaults)
        await store.start()
        #expect(store.access == .none)
        clock.advance(by: 2 * 86_400)
        client.originalVersion = "7"
        await store.refresh()
        #expect(store.access == .gift(until: start.addingTimeInterval(32 * 86_400)))
    }

    @Test("the gift's start is stored: a relaunch keeps the same end and asks the App Store nothing")
    func giftPersists() async {
        let client = FakeProStoreClient()
        client.originalVersion = "7"
        let defaults = TestDefaults.make()
        let clock = TestClock(start)
        let first = make(client, clock: clock, defaults: defaults)
        await first.start()
        let reads = client.versionReads

        clock.advance(by: 10 * 86_400)
        client.originalVersion = nil          // relaunch offline
        let relaunch = make(client, clock: clock, defaults: defaults)
        await relaunch.start()
        #expect(relaunch.access == first.access)
        #expect(client.versionReads == reads)
    }

    @Test("start twice listens once: one update, one refresh")
    func startTwice() async {
        let client = FakeProStoreClient()
        let store = make(client)
        await store.start(); await store.start()
        let before = client.subscriptionReads
        client.subscription = sub()
        client.pushUpdate()
        #expect(await eventually { store.hasPro })
        #expect(await eventually(timeout: .milliseconds(150)) { client.subscriptionReads > before + 1 } == false)
    }
}

@Suite("Pro features: resolved across every flag combination")
struct ProFeaturesResolvedTests {
    @Test("every set of flags × Pro or not × subscription on or off")
    func everyCombination() {
        let all = ProFeature.allCases
        for mask in 0..<(1 << all.count) {
            let flags = Set(all.enumerated().filter { mask & (1 << $0.offset) != 0 }.map(\.element))
            for hasPro in [false, true] {
                // Subscription off: the flags alone decide; nothing is ever locked.
                let off = ProFeatures.resolved(hasPro: hasPro, subscriptionEnabled: false, flags: flags)
                #expect(Set(all.filter(off.isEnabled)) == flags && off.locked.isEmpty)
                // Subscription on: flagged features open with Pro, locked (badge) without.
                let on = ProFeatures.resolved(hasPro: hasPro, subscriptionEnabled: true, flags: flags)
                #expect(Set(all.filter(on.isEnabled)) == (hasPro ? flags : []))
                #expect(on.locked == (hasPro ? [] : flags))
                #expect(Set(on.offered) == flags)
                // A feature whose flag is off is never shown, either way.
                for feature in all where !flags.contains(feature) {
                    #expect(!on.isEnabled(feature) && !on.isLocked(feature) && !off.isEnabled(feature))
                }
            }
        }
    }
}
