import Foundation

/// The two Pro products. They must match App Store Connect and
/// `App/Resources/WellnessX.storekit` exactly (one subscription group).
public enum ProProductID {
    public static let monthly = "wellnessx.pro.monthly"
    public static let yearly = "wellnessx.pro.yearly"
    public static let all = [monthly, yearly]
}

/// How long one paid period of a plan lasts.
public enum ProPlanPeriod: String, Sendable, Equatable {
    case month
    case year
}

/// A plan as the paywall shows it. Built from a StoreKit `Product` (price
/// localized by the App Store) or by a fake in tests.
public struct ProPlan: Sendable, Equatable, Identifiable {
    public var id: String
    public var period: ProPlanPeriod
    /// Localized price for one period, as the App Store formats it ("₪14.90").
    public var displayPrice: String
    /// Days of free trial this user can still get on this plan, or `nil`.
    public var freeTrialDays: Int?

    public init(id: String, period: ProPlanPeriod, displayPrice: String, freeTrialDays: Int? = nil) {
        self.id = id
        self.period = period
        self.displayPrice = displayPrice
        self.freeTrialDays = freeTrialDays
    }
}

/// An active, verified Pro subscription.
public struct ProSubscription: Sendable, Equatable {
    public var productId: String
    public var expiresAt: Date?
    public var willRenew: Bool
    public var isInTrial: Bool

    public init(productId: String, expiresAt: Date?, willRenew: Bool, isInTrial: Bool = false) {
        self.productId = productId
        self.expiresAt = expiresAt
        self.willRenew = willRenew
        self.isInTrial = isInTrial
    }

    public var period: ProPlanPeriod? {
        switch productId {
        case ProProductID.monthly: .month
        case ProProductID.yearly: .year
        default: nil
        }
    }
}

/// Why the user has Pro, if they do.
public enum ProAccess: Sendable, Equatable {
    case none
    case subscribed(ProSubscription)
    /// The early-user gift (`ProGift`), until this date.
    case gift(until: Date)

    public var hasPro: Bool { self != .none }
}

public enum ProPurchaseOutcome: Sendable, Equatable {
    case purchased
    case cancelled
    /// Waiting for approval (Ask to Buy, a bank check); `Transaction.updates` brings it later.
    case pending
}

public enum ProStoreError: Error, Sendable, Equatable {
    case productUnavailable
    case unverified
}

/// What the app needs from the App Store. `StoreKitProClient` is the real one;
/// tests use `FakeProStoreClient`. No other network access.
public protocol ProStoreClient: Sendable {
    /// Both plans with localized prices. Throws when the App Store can't be reached.
    func plans() async throws -> [ProPlan]
    /// The current verified Pro subscription, from StoreKit's on-device cache
    /// (works offline), or `nil`.
    func activeSubscription() async -> ProSubscription?
    func purchase(_ productId: String) async throws -> ProPurchaseOutcome
    /// Restore purchases (`AppStore.sync`).
    func restore() async throws
    /// `AppTransaction.originalAppVersion` (the build number on iOS), or `nil`
    /// when it can't be read yet (first launch offline).
    func originalAppVersion() async -> String?
    /// Fires after every transaction change (renewal, refund, a purchase made on
    /// another device, Ask to Buy approved). Transactions are already finished.
    func updates() -> AsyncStream<Void>
}
