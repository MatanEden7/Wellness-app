import SwiftUI
import WellnessWidgetsUI
import WellnessModels
import WellnessDomain
import WellnessServices

/// Offers a calorie target based on what the user really burns
/// (`AdaptiveExpenditure`), when it differs enough from the current one.
/// "Apply" saves it as the calorie goal override; "Not now" hides it for a week.
struct TargetSuggestionCard: View {
    @Environment(\.wellnessTheme) private var theme
    let estimate: EnergyEstimate?
    let currentTarget: Double
    /// Called after Apply or Not now, so the screen re-reads its targets.
    var onChange: () -> Void = {}

    static let snoozeDays = 7

    var body: some View {
        if let estimate, isVisible(estimate) {
            let suggested = AdaptiveExpenditure.rounded(estimate.suggestedCalories)
            VStack(spacing: 10) {
                Label {
                    Text("adaptiveTargetTitle", bundle: .module)
                        .font(.headline)
                } icon: {
                    Image(systemName: "flame")
                        .foregroundStyle(theme.nutrition)
                }
                Text(String(format: String(localized: "adaptiveTargetBody", bundle: .module),
                            kcal(estimate.tdee), kcal(suggested), kcal(currentTarget)))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button {
                        Preferences().calorieOverride = suggested
                        onChange()
                    } label: {
                        Text("apply", bundle: .module)
                    }
                    .buttonStyle(.borderedProminent)
                    Button {
                        Preferences().targetSuggestionSnoozedUntil =
                            Calendar.current.date(byAdding: .day, value: Self.snoozeDays, to: .now)
                        onChange()
                    } label: {
                        Text("later", bundle: .module)
                    }
                    .buttonStyle(.bordered)
                }
                .controlSize(.small)
            }
            .padding()
            .frame(maxWidth: .infinity)
            .themeSurfaceText(theme.surfaceHex)

            .background(theme.surface(or: .regularMaterial), in: RoundedRectangle(cornerRadius: 16))
        }
    }

    private func isVisible(_ estimate: EnergyEstimate) -> Bool {
        if let until = Preferences().targetSuggestionSnoozedUntil, until > .now { return false }
        return AdaptiveExpenditure.isWorthSuggesting(estimate, currentTarget: currentTarget)
    }

    private func kcal(_ value: Double) -> String {
        "\(Int(value.rounded()).formatted()) \(String(localized: "kcal", bundle: .module))"
    }
}
