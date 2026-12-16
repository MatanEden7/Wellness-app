import SwiftUI
import WellnessDomain
import WellnessModels

/// Quick multi-add, step two: every picked food with its portion (starting at the
/// one used last time), the total, and one "Add" for all of them. Rows are form
/// rows (leading); the total and the add button are centered (docs/UI_ALIGNMENT.md).
struct MultiAddReviewView: View {
    @Environment(\.wellnessTheme) private var theme
    @Binding var picks: FoodMultiPick
    let onBack: () -> Void
    let onAdd: () -> Void

    var body: some View {
        Form {
            Section {
                ForEach(picks.entries) { entry in
                    row(entry)
                }
                .onDelete { offsets in
                    for i in offsets { picks.remove(picks.entries[i].id) }
                    if picks.isEmpty { onBack() }
                }
            } header: {
                Text("multiAddPortions", bundle: .module)
            }

            Section {
                let total = picks.totals
                VStack(spacing: 6) {
                    Text("\(FoodNutritionMath.roundedInt(total.kcal)) \(String(localized: "kcal", bundle: .module))")
                        .font(.title2.weight(.semibold))
                        .monospacedDigit()
                    HStack(spacing: 12) {
                        MacroLabel(value: total.protein, label: "macroP", color: theme.protein)
                        MacroLabel(value: total.carbs, label: "macroC", color: theme.carbs)
                        MacroLabel(value: total.fat, label: "macroF", color: theme.fat)
                    }
                    .font(.caption)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("multiAddTotal", bundle: .module))
                .accessibilityValue(FoodResultText.spokenTotals(total))
                .accessibilityIdentifier("multiAddTotal")
            } header: {
                Text("multiAddTotal", bundle: .module)
            }

            Section {
                Button(action: onAdd) {
                    Text("multiAddConfirm \(picks.count)", bundle: .module)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!picks.canAdd)
                .listRowBackground(Color.clear)
                .accessibilityIdentifier("multiAddConfirm")
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button(action: onBack) {
                    Label(String(localized: "back", bundle: .module), systemImage: "chevron.backward")
                }
            }
        }
    }

    private func row(_ entry: FoodMultiPick.Entry) -> some View {
        let unit = FoodNutritionMath.localizedUnit(
            language: currentUnitLanguage(), unit: FoodNutritionMath.displayUnitLabel(entry.food))
        let amount = Binding(
            get: { entry.amount },
            set: { picks.setAmount($0, for: entry.id) })
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(entry.food.name)
                    .font(.body)
                    .lineLimit(2)
                Spacer()
                Text("\(FoodNutritionMath.roundedInt(entry.macros.kcal)) \(String(localized: "kcal", bundle: .module))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            HStack {
                TextField(String(localized: "amount", bundle: .module), value: amount, format: .number)
                    #if os(iOS)
                    .keyboardType(.decimalPad)
                    #endif
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 90)
                    .accessibilityLabel(Text(verbatim: "\(String(localized: "amount", bundle: .module)), \(entry.food.name)"))
                    .accessibilityValue(Text(verbatim: FoodResultText.spokenAmount(entry.amount, food: entry.food, unit: unit)))
                    .accessibilityIdentifier("multiAddAmount-\(entry.id)")
                Text(unit)
                    .foregroundStyle(.secondary)
                if !entry.isValid {
                    Image(systemName: "exclamationmark.circle")
                        .foregroundStyle(.orange)
                        .accessibilityLabel(Text("multiAddAmountMissing", bundle: .module))
                }
            }
        }
        .padding(.vertical, 2)
    }
}
