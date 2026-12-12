import Foundation
import StoreKit

/// The real App Store, through StoreKit 2. Only runs while
/// `ReleaseScope.proSubscription` is on (`ProStore.start` checks it). Every
/// transaction is verified before it counts and finished once handled.
public struct StoreKitProClient: ProStoreClient {
    public init() {}

    public func plans() async throws -> [ProPlan] {
        let products = try await Product.products(for: ProProductID.all)
        var plans: [ProPlan] = []
        for product in products {
            guard let subscription = product.subscription else { continue }
            let period: ProPlanPeriod = subscription.subscriptionPeriod.unit == .year ? .year : .month
            var trialDays: Int?
            if let offer = subscription.introductoryOffer, offer.paymentMode == .freeTrial,
               await subscription.isEligibleForIntroOffer {
                trialDays = Self.days(in: offer.period)
            }
            plans.append(ProPlan(id: product.id, period: period,
                                 displayPrice: product.displayPrice, freeTrialDays: trialDays))
        }
        // Yearly first: it is the better deal and carries the trial.
        return plans.sorted { $0.period == .year && $1.period != .year }
    }

    public func activeSubscription() async -> ProSubscription? {
        var best: ProSubscription?
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  ProProductID.all.contains(transaction.productID),
                  transaction.revocationDate == nil else { continue }
            var willRenew = false
            if let status = await transaction.subscriptionStatus,
               case .verified(let renewal) = status.renewalInfo {
                willRenew = renewal.willAutoRenew
            }
            let candidate = ProSubscription(
                productId: transaction.productID,
                expiresAt: transaction.expirationDate,
                willRenew: willRenew,
                isInTrial: transaction.offer?.paymentMode == .freeTrial
            )
            if best == nil || (candidate.expiresAt ?? .distantFuture) > (best?.expiresAt ?? .distantFuture) {
                best = candidate
            }
        }
        return best
    }

    public func purchase(_ productId: String) async throws -> ProPurchaseOutcome {
        guard let product = try await Product.products(for: [productId]).first else {
            throw ProStoreError.productUnavailable
        }
        switch try await product.purchase() {
        case .success(.verified(let transaction)):
            await transaction.finish()
            return .purchased
        case .success(.unverified):
            throw ProStoreError.unverified
        case .pending:
            return .pending
        case .userCancelled:
            return .cancelled
        @unknown default:
            return .cancelled
        }
    }

    public func restore() async throws {
        try await AppStore.sync()
    }

    public func originalAppVersion() async -> String? {
        guard let result = try? await AppTransaction.shared,
              case .verified(let transaction) = result else { return nil }
        return transaction.originalAppVersion
    }

    public func updates() -> AsyncStream<Void> {
        AsyncStream { continuation in
            let task = Task {
                // Anything left unfinished by an earlier run (a crash mid-purchase).
                for await result in Transaction.unfinished {
                    if case .verified(let transaction) = result { await transaction.finish() }
                }
                for await result in Transaction.updates {
                    if case .verified(let transaction) = result { await transaction.finish() }
                    continuation.yield()
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private static func days(in period: Product.SubscriptionPeriod) -> Int {
        switch period.unit {
        case .day: period.value
        case .week: period.value * 7
        case .month: period.value * 30
        case .year: period.value * 365
        @unknown default: period.value
        }
    }
}
