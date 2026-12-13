import Foundation
import Observation
import WellnessServices

/// The user's Pro state: active subscription or early-user gift, the plans the
/// paywall offers, and purchase / restore. Does nothing while the subscription
/// is switched off (`ReleaseScope.proSubscription`), so `features` is then the
/// `pro…` flags alone — the app exactly as before.
@MainActor @Observable
public final class ProStore {
    public enum PlansState: Equatable, Sendable {
        case idle, loading, loaded, failed
    }

    /// A short result to show on the paywall or in Settings.
    public enum Notice: Equatable, Sendable {
        case purchasePending
        case purchaseFailed
        case restoreFoundNothing
        case restoreFailed
    }

    public private(set) var access: ProAccess = .none
    public private(set) var plans: [ProPlan] = []
    public private(set) var plansState: PlansState = .idle
    public private(set) var isWorking = false
    public var notice: Notice?

    public let isEnabled: Bool
    private let client: any ProStoreClient
    private let defaults: UserDefaults
    private let now: @Sendable () -> Date
    private let firstPaidVersion: String
    @ObservationIgnored private var listener: Task<Void, Never>?

    public init(
        client: any ProStoreClient,
        defaults: UserDefaults = .standard,
        isEnabled: Bool = ReleaseScope.proSubscription,
        firstPaidVersion: String = ReleaseScope.firstPaidAppVersion,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.client = client
        self.defaults = defaults
        self.isEnabled = isEnabled
        self.firstPaidVersion = firstPaidVersion
        self.now = now
    }

    /// The Pro features this user sees (the `\.proFeatures` environment value).
    public var features: ProFeatures {
        ProFeatures.resolved(hasPro: access.hasPro, subscriptionEnabled: isEnabled)
    }

    public var hasPro: Bool { access.hasPro }

    /// Reads the entitlement and starts listening for transaction updates. Safe to
    /// call more than once; a no-op while the subscription is off.
    public func start() async {
        guard isEnabled else { return }
        if listener == nil {
            let updates = client.updates()
            listener = Task { [weak self] in
                for await _ in updates {
                    await self?.refresh()
                }
            }
        }
        await refresh()
    }

    /// Recomputes `access` from StoreKit's on-device entitlements and the gift.
    public func refresh() async {
        guard isEnabled else { return }
        if let subscription = await client.activeSubscription() {
            access = .subscribed(subscription)
            return
        }
        // Once the gift has started its date is stored: no App Store call needed.
        let version = defaults.object(forKey: ProGift.startKey) == nil ? await client.originalAppVersion() : nil
        if let until = ProGift.activeUntil(originalVersion: version, now: now(),
                                           defaults: defaults, firstPaidVersion: firstPaidVersion) {
            access = .gift(until: until)
        } else {
            access = .none
        }
    }

    /// Loads the plans for the paywall (needs the App Store; fails offline).
    public func loadPlans() async {
        guard isEnabled, plansState != .loading else { return }
        plansState = .loading
        do {
            plans = try await client.plans()
            plansState = plans.isEmpty ? .failed : .loaded
        } catch {
            plansState = .failed
        }
    }

    /// Buys `plan`. Returns `true` when the user now has Pro.
    @discardableResult
    public func purchase(_ plan: ProPlan) async -> Bool {
        guard isEnabled, !isWorking else { return false }
        isWorking = true
        defer { isWorking = false }
        notice = nil
        do {
            switch try await client.purchase(plan.id) {
            case .purchased:
                await refresh()
            case .pending:
                notice = .purchasePending
            case .cancelled:
                break
            }
        } catch {
            notice = .purchaseFailed
        }
        return hasPro
    }

    /// Restore purchases. Returns `true` when the user now has Pro.
    @discardableResult
    public func restore() async -> Bool {
        guard isEnabled, !isWorking else { return false }
        isWorking = true
        defer { isWorking = false }
        notice = nil
        do {
            try await client.restore()
            await refresh()
            if case .subscribed = access {} else { notice = .restoreFoundNothing }
        } catch {
            notice = .restoreFailed
        }
        return hasPro
    }
}
