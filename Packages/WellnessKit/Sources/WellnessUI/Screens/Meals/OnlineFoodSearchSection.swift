import SwiftUI
import WellnessDomain
import WellnessModels
import WellnessServices
import WellnessStores

/// The food picker's "search more products online" step (Roadmap L10): an offer
/// under the local results, then the Open Food Facts answers. Nothing is sent
/// until the user taps the offer.
struct OnlineFoodSearchSection: View {
    let search: OnlineFoodSearch
    let text: String
    let onPick: (OnlineFoodProduct) -> Void
    let onCreate: () -> Void
    /// Off when the picker already shows "create" above (no local matches).
    var showsCreate = true

    var body: some View {
        switch search.state {
        case .idle:
            Section {
                Button { search.start(text) } label: {
                    Label { Text("onlineSearchOffer", bundle: .module) } icon: { Image(systemName: "globe") }
                }
                .accessibilityIdentifier("onlineSearchButton")
            } footer: {
                Text("onlineSearchPrivacyNote", bundle: .module)
            }
        case .loading:
            Section {
                HStack(spacing: 12) {
                    ProgressView()
                    Text("onlineSearchLoading", bundle: .module)
                        .foregroundStyle(.secondary)
                }
                .accessibilityIdentifier("onlineSearchLoading")
            }
        case .results(_, let products):
            Section {
                ForEach(Array(products.enumerated()), id: \.offset) { _, product in
                    Button { onPick(product) } label: { OnlineProductRow(product: product, highlight: text) }
                        .tint(.primary)
                }
                createButton
            } header: {
                Text("onlineSearchResultsHeader", bundle: .module)
            } footer: {
                Text("onlineSearchResultsFooter", bundle: .module)
            }
        case .noResults:
            message("onlineSearchNoResults", systemImage: "magnifyingglass", retry: false)
        case .offline:
            message("onlineSearchOffline", systemImage: "wifi.slash", retry: true)
        case .unavailable:
            message("onlineSearchUnavailable", systemImage: "clock.arrow.circlepath", retry: true)
        }
    }

    /// A calm line and the way on: create the food by hand (and try again when offline).
    private func message(_ key: LocalizedStringKey, systemImage: String, retry: Bool) -> some View {
        Section {
            Label { Text(key, bundle: .module) } icon: { Image(systemName: systemImage) }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("onlineSearchMessage")
            if retry {
                Button { search.start(text) } label: {
                    Label { Text("onlineSearchRetry", bundle: .module) } icon: { Image(systemName: "arrow.clockwise") }
                }
                .accessibilityIdentifier("onlineSearchRetry")
            }
            createButton
        }
    }

    @ViewBuilder private var createButton: some View {
        if showsCreate {
            Button(action: onCreate) {
                Label { Text("onlineSearchCreateFood", bundle: .module) } icon: { Image(systemName: "plus.circle") }
            }
            .accessibilityIdentifier("onlineSearchCreateFood")
        }
    }
}

/// One Open Food Facts product: name, brand, kcal and protein per 100 g, and a
/// mark when the label values are incomplete.
struct OnlineProductRow: View {
    @Environment(\.wellnessTheme) private var theme
    let product: OnlineFoodProduct
    var highlight: String = ""

    var body: some View {
        // Through FoodNutritionMath, as the editor will see it (implausible → 0).
        let food = product.food(id: product.barcode, now: .distantPast)
        let per100 = FoodNutritionMath.computeMacros(food, storedQuantity: 1)
        let reference = FoodNutritionMath.formatAmountLine(food, storedQuantity: 1, language: currentUnitLanguage())
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(FoodResultText.highlightedName(product.name, query: highlight))
                    .font(.body)
                    .lineLimit(2)
                Spacer()
                Text(FoodResultText.servingLine(amount: reference, kcal: per100.kcal))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
            HStack(spacing: 12) {
                if let brand = product.brand {
                    Text(brand)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                if product.proteinPer100g != nil {
                    MacroLabel(value: per100.protein, label: "macroP", color: theme.protein)
                        .font(.caption2)
                }
                if !product.isComplete {
                    Label { Text("onlineSearchIncomplete", bundle: .module) } icon: {
                        Image(systemName: "exclamationmark.circle")
                    }
                    .font(.caption2)
                    .foregroundStyle(.orange)
                    .accessibilityIdentifier("onlineSearchIncomplete")
                }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(FoodResultText.accessibilityLabel(name: product.name, brand: product.brand))
        .accessibilityValue(product.isComplete
            ? FoodResultText.accessibilityValue(kind: .per100g, amountLine: reference, macros: per100)
            : FoodResultText.accessibilityValue(kind: .per100g, amountLine: reference, macros: per100, proteinOnly: true)
              + ", " + String(localized: "onlineSearchIncomplete", bundle: .module))
        .accessibilityAddTraits(.isButton)
    }
}
