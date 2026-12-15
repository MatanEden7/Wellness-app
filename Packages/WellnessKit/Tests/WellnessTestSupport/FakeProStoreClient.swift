import Foundation
import WellnessServices

/// A scripted App Store for `ProStore` tests. Set the fields, then call
/// `pushUpdate()` to simulate a transaction arriving (renewal, refund, Ask to Buy).
public final class FakeProStoreClient: ProStoreClient, @unchecked Sendable {
    private let lock = NSLock()
    private var _subscription: ProSubscription?
    private var _plans: [ProPlan]
    private var _plansError = false
    private var _purchaseOutcome: ProPurchaseOutcome = .purchased
    private var _purchaseThrows = false
    private var _restoreFinds: ProSubscription?
    private var _restoreThrows = false
    private var _subscriptionReads = 0
    private var _originalVersion: String?
    private var _purchases: [String] = []
    private var _versionReads = 0
    private var continuations: [AsyncStream<Void>.Continuation] = []

    public static let monthly = ProPlan(id: ProProductID.monthly, period: .month, displayPrice: "₪14.90")
    public static let yearly = ProPlan(id: ProProductID.yearly, period: .year, displayPrice: "₪89.90", freeTrialDays: 7)

    public init(plans: [ProPlan] = [FakeProStoreClient.yearly, FakeProStoreClient.monthly]) {
        _plans = plans
    }

    private func locked<T>(_ body: () -> T) -> T { lock.withLock(body) }

    public var subscription: ProSubscription? {
        get { locked { _subscription } } set { locked { _subscription = newValue } }
    }
    public var plansFail: Bool {
        get { locked { _plansError } } set { locked { _plansError = newValue } }
    }
    public var purchaseOutcome: ProPurchaseOutcome {
        get { locked { _purchaseOutcome } } set { locked { _purchaseOutcome = newValue } }
    }
    public var purchaseThrows: Bool {
        get { locked { _purchaseThrows } } set { locked { _purchaseThrows = newValue } }
    }
    /// What `restore()` brings back.
    public var restoreFinds: ProSubscription? {
        get { locked { _restoreFinds } } set { locked { _restoreFinds = newValue } }
    }
    /// `restore()` fails (no network, the Apple ID sign-in cancelled).
    public var restoreThrows: Bool {
        get { locked { _restoreThrows } } set { locked { _restoreThrows = newValue } }
    }
    /// How many times the app asked for the current entitlement.
    public var subscriptionReads: Int { locked { _subscriptionReads } }
    public var originalVersion: String? {
        get { locked { _originalVersion } } set { locked { _originalVersion = newValue } }
    }
    public var purchases: [String] { locked { _purchases } }
    public var versionReads: Int { locked { _versionReads } }

    public func plans() async throws -> [ProPlan] {
        if plansFail { throw ProStoreError.productUnavailable }
        return locked { _plans }
    }

    public func activeSubscription() async -> ProSubscription? {
        locked { _subscriptionReads += 1 }
        return subscription
    }

    public func purchase(_ productId: String) async throws -> ProPurchaseOutcome {
        locked { _purchases.append(productId) }
        if purchaseThrows { throw ProStoreError.unverified }
        let outcome = purchaseOutcome
        if outcome == .purchased {
            subscription = ProSubscription(productId: productId, expiresAt: nil, willRenew: true)
        }
        return outcome
    }

    public func restore() async throws {
        if restoreThrows { throw ProStoreError.unverified }
        if let found = restoreFinds { subscription = found }
    }

    public func originalAppVersion() async -> String? {
        locked { _versionReads += 1 }
        return originalVersion
    }

    public func updates() -> AsyncStream<Void> {
        AsyncStream { continuation in locked { continuations.append(continuation) } }
    }

    /// Simulates a transaction update reaching the app.
    public func pushUpdate() {
        for continuation in locked({ continuations }) { continuation.yield() }
    }
}
