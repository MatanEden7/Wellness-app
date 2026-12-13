import SwiftUI
import WellnessCatalog

/// The credit Tzameret's open licence asks for, shown wherever a Tzameret food's
/// values are visible (amount screen, food editor). Nothing for other foods.
struct FoodSourceCredit: View {
    let foodId: String?

    static func applies(to foodId: String?) -> Bool {
        foodId.map(TzameretSource.isTzameret(foodId:)) ?? false
    }

    var body: some View {
        if Self.applies(to: foodId) {
            Text("foodSourceTzameret", bundle: .module)
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("foodSourceCredit")
        }
    }
}
