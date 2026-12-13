import SwiftUI
import StoreKit
import WellnessServices
import WellnessStores

/// Where the paywall's legal links go. Apple's standard licence agreement is the
/// terms of use unless App Store Connect gets a custom EULA.
public enum ProLinks {
    public static let termsOfUse = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
}

/// How the paywall names each Pro feature. Add a line with each new `ProFeature`.
enum ProFeatureCopy {
    static func titleKey(_ feature: ProFeature) -> LocalizedStringKey {
        switch feature {
        case .themeEditor: "proFeatureThemeEditor"
        case .micronutrients: "proFeatureMicronutrients"
        case .smartProgression: "proFeatureSmartProgression"
        case .deepInsights: "proFeatureDeepInsights"
        case .fasting: "proFeatureFasting"
        case .measurements: "proFeatureMeasurements"
        case .customHome: "proFeatureCustomHome"
        }
    }

    static func icon(_ feature: ProFeature) -> String {
        switch feature {
        case .themeEditor: "paintpalette"
        case .micronutrients: "pills"
        case .smartProgression: "chart.line.uptrend.xyaxis"
        case .deepInsights: "sparkles"
        case .fasting: "timer"
        case .measurements: "ruler"
        case .customHome: "square.grid.2x2"
        }
    }
}

/// The small "Pro" capsule on a locked entry.
struct ProBadge: View {
    var body: some View {
        Text("proBadge", bundle: .module)
            .font(.caption2.weight(.bold))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(Color.accentColor.opacity(0.15)))
            .foregroundStyle(Color.accentColor)
    }
}

/// A locked Pro feature's entry: its usual label plus a Pro badge; tapping opens
/// the paywall. Use it wherever `proFeatures.isLocked(feature)` is true.
struct ProLockedEntry<LabelContent: View>: View {
    let feature: ProFeature
    @ViewBuilder var label: () -> LabelContent
    @State private var showsPaywall = false

    var body: some View {
        Button {
            showsPaywall = true
        } label: {
            HStack {
                label()
                Spacer()
                ProBadge()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("pro.locked.\(feature.rawValue)")
        .accessibilityHint(Text("proLockedHint", bundle: .module))
        .sheet(isPresented: $showsPaywall) { PaywallScreen() }
    }
}

/// The Pro paywall. Opened only from a locked feature or Settings → Pro, never on
/// launch. Shows what Pro includes, both plans with price, length, trial and
/// renewal terms, the terms of use and privacy policy, and Restore purchases.
struct PaywallScreen: View {
    @Environment(ProStore.self) private var proStore: ProStore?
    @Environment(\.proFeatures) private var proFeatures
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    header
                    includes
                    if proStore?.hasPro == true {
                        Text("proYouHavePro", bundle: .module)
                            .font(.headline)
                            .multilineTextAlignment(.center)
                    } else {
                        plans
                    }
                    if let notice = proStore?.notice {
                        Text(ProNoticeCopy.key(notice), bundle: .module)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    terms
                }
                .padding()
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Text("close", bundle: .module) }
                        .accessibilityIdentifier("paywall.close")
                }
            }
            .navigationDestination(for: LegalDocument.self) { LegalDocumentScreen(document: $0) }
        }
        .task { await proStore?.loadPlans() }
        .accessibilityIdentifier("paywall")
    }

    private var header: some View {
        VStack(spacing: 8) {
            Image(systemName: "sparkles")
                .font(.system(size: 44))
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            Text("proPaywallTitle", bundle: .module)
                .font(.title2.bold())
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text("proPaywallSubtitle", bundle: .module)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private var includes: some View {
        VStack(spacing: 10) {
            Text("proIncludes", bundle: .module)
                .font(.headline)
            ForEach(proFeatures.offered, id: \.self) { feature in
                Label {
                    Text(ProFeatureCopy.titleKey(feature), bundle: .module)
                } icon: {
                    Image(systemName: ProFeatureCopy.icon(feature))
                        .foregroundStyle(Color.accentColor)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 16).fill(.quaternary.opacity(0.5)))
    }

    @ViewBuilder
    private var plans: some View {
        switch proStore?.plansState ?? .failed {
        case .idle, .loading:
            ProgressView()
        case .failed:
            VStack(spacing: 8) {
                Text("proPlansUnavailable", bundle: .module)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                if let proStore {
                    Button { Task { await proStore.loadPlans() } } label: { Text("retry", bundle: .module) }
                }
            }
        case .loaded:
            VStack(spacing: 12) {
                ForEach(proStore?.plans ?? []) { plan in
                    planButton(plan)
                }
                Button {
                    Task { await proStore?.restore() }
                } label: {
                    Text("proRestorePurchases", bundle: .module)
                }
                .disabled(proStore?.isWorking == true)
                .accessibilityIdentifier("paywall.restore")
            }
        }
    }

    private func planButton(_ plan: ProPlan) -> some View {
        Button {
            Task {
                if await proStore?.purchase(plan) == true { dismiss() }
            }
        } label: {
            VStack(spacing: 4) {
                Text(plan.period == .year ? "proPlanYearly" : "proPlanMonthly", bundle: .module)
                    .font(.headline)
                Text(plan.period == .year ? "proPricePerYear \(plan.displayPrice)" : "proPricePerMonth \(plan.displayPrice)",
                     bundle: .module)
                    .font(.subheadline)
                if let days = plan.freeTrialDays {
                    Text("proFreeTrialDays \(days)", bundle: .module)
                        .font(.caption.weight(.semibold))
                    Text("proTrialThenPrice \(plan.displayPrice)", bundle: .module)
                        .font(.caption)
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        }
        .buttonStyle(.borderedProminent)
        .disabled(proStore?.isWorking == true)
        .accessibilityIdentifier("paywall.plan.\(plan.period.rawValue)")
    }

    private var terms: some View {
        VStack(spacing: 10) {
            Text("proRenewalTerms", bundle: .module)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            HStack(spacing: 16) {
                Link(destination: ProLinks.termsOfUse) {
                    Text("proTermsOfUse", bundle: .module)
                }
                if let url = LegalInfo.privacyURL {
                    Link(destination: url) { Text("privacyPolicy", bundle: .module) }
                } else {
                    NavigationLink(value: LegalDocument.privacy) { Text("privacyPolicy", bundle: .module) }
                }
            }
            .font(.caption)
        }
    }
}

enum ProNoticeCopy {
    static func key(_ notice: ProStore.Notice) -> LocalizedStringKey {
        switch notice {
        case .purchasePending: "proPurchasePending"
        case .purchaseFailed: "proPurchaseFailed"
        case .restoreFoundNothing: "proRestoreNothing"
        case .restoreFailed: "proRestoreFailed"
        }
    }
}

/// Settings → Pro: status, plans, manage subscription, restore. Only reachable
/// while `ReleaseScope.proSubscription` is on.
struct ProSettingsScreen: View {
    @Environment(ProStore.self) private var proStore: ProStore?
    @State private var showsPaywall = false
    @State private var showsManage = false

    var body: some View {
        Form {
            Section {
                VStack(spacing: 6) {
                    Image(systemName: proStore?.hasPro == true ? "checkmark.seal.fill" : "sparkles")
                        .font(.largeTitle)
                        .foregroundStyle(Color.accentColor)
                        .accessibilityHidden(true)
                    Text(ProStatusCopy.titleKey(proStore?.access ?? .none), bundle: .module)
                        .font(.headline)
                    if let detail = ProStatusCopy.detail(proStore?.access ?? .none) {
                        detail
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }

            Section {
                if case .subscribed = proStore?.access {
                    Button { showsManage = true } label: {
                        Text("proManageSubscription", bundle: .module).frame(maxWidth: .infinity)
                    }
                    .accessibilityIdentifier("pro.manage")
                } else {
                    Button { showsPaywall = true } label: {
                        Text("proSeePlans", bundle: .module).frame(maxWidth: .infinity)
                    }
                    .accessibilityIdentifier("pro.seePlans")
                }
                Button {
                    Task { await proStore?.restore() }
                } label: {
                    Text("proRestorePurchases", bundle: .module).frame(maxWidth: .infinity)
                }
                .disabled(proStore?.isWorking == true)
                .accessibilityIdentifier("pro.restore")
            } footer: {
                if let notice = proStore?.notice {
                    Text(ProNoticeCopy.key(notice), bundle: .module)
                        .frame(maxWidth: .infinity)
                        .multilineTextAlignment(.center)
                }
            }
        }
        .navigationTitle(Text("proRowTitle", bundle: .module))
        .sheet(isPresented: $showsPaywall) { PaywallScreen() }
        #if os(iOS)
        .manageSubscriptionsSheet(isPresented: $showsManage)
        #endif
        .task { await proStore?.refresh() }
    }
}

enum ProStatusCopy {
    static func titleKey(_ access: ProAccess) -> LocalizedStringKey {
        switch access {
        case .none: "proStatusFree"
        case .subscribed: "proStatusActive"
        case .gift: "proStatusGift"
        }
    }

    static func detail(_ access: ProAccess) -> Text? {
        switch access {
        case .none:
            return Text("proPaywallSubtitle", bundle: .module)
        case .gift(let until):
            return Text("proGiftUntil \(until.formatted(date: .long, time: .omitted))", bundle: .module)
        case .subscribed(let sub):
            guard let end = sub.expiresAt else { return nil }
            let date = end.formatted(date: .long, time: .omitted)
            if sub.isInTrial {
                return Text("proTrialEndsOn \(date)", bundle: .module)
            }
            return sub.willRenew
                ? Text("proRenewsOn \(date)", bundle: .module)
                : Text("proEndsOn \(date)", bundle: .module)
        }
    }
}

/// The Settings row for Pro, with the current status on the trailing side.
struct ProSettingsRow: View {
    let proStore: ProStore

    var body: some View {
        NavigationLink {
            ProSettingsScreen()
        } label: {
            LabeledContent {
                Text(ProStatusCopy.titleKey(proStore.access), bundle: .module)
            } label: {
                Label(String(localized: "proRowTitle", bundle: .module), systemImage: "sparkles")
            }
        }
        .accessibilityIdentifier("settings.pro")
    }
}
