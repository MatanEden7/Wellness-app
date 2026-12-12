import SwiftUI
import WellnessModels
import WellnessDomain

/// Quick add (F1): calories (required), protein / carbs / fat and a short name
/// (optional), logged without a catalog food behind them. Counts in totals,
/// analytics and insights like any item; Vitamins counts it as "no data".
struct QuickAddForm: View {
    @Environment(\.dismiss) private var dismiss

    /// Receives a ready item (`mealId` empty: the caller files it under its meal).
    let onAdd: (MealItem) -> Void
    /// Shown as a back button when the form sits inside the food picker.
    var onBack: (() -> Void)?

    @State private var name = ""
    @State private var kcal: Double?
    @State private var protein: Double?
    @State private var carbs: Double?
    @State private var fat: Double?
    @FocusState private var kcalFocused: Bool

    private var item: MealItem? {
        FoodNutritionMath.quickAddItem(
            id: UUID().uuidString, mealId: "", name: name,
            kcal: kcal, protein: protein, carbs: carbs, fat: fat)
    }

    /// Typed, but outside the limits (shown as a hint instead of a silent no-op).
    private var isOutOfRange: Bool {
        if let kcal, kcal > FoodNutritionMath.quickAddMaxKcal { return true }
        return [protein, carbs, fat].contains { ($0 ?? 0) > FoodNutritionMath.quickAddMaxGrams }
    }

    var body: some View {
        Form {
            Section {
                HStack {
                    TextField(String(localized: "calories", bundle: .module), value: $kcal, format: .number)
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                        .focused($kcalFocused)
                        .accessibilityIdentifier("quickAddCalories")
                    Text("kcal", bundle: .module)
                        .foregroundStyle(.secondary)
                }
                TextField(String(localized: "quickAddNamePlaceholder", bundle: .module), text: $name)
                    .accessibilityIdentifier("quickAddName")
            } footer: {
                Text("quickAddHint", bundle: .module)
            }

            Section {
                gramsField("protein", value: $protein)
                gramsField("carbs", value: $carbs)
                gramsField("fat", value: $fat)
            } header: {
                Text("quickAddMacrosOptional", bundle: .module)
            } footer: {
                if isOutOfRange {
                    Text("quickAddOutOfRange", bundle: .module)
                        .foregroundStyle(.red)
                }
            }

            Section {
                Button {
                    guard let item else { return }
                    onAdd(item)
                    dismiss()
                } label: {
                    Text("addToMeal", bundle: .module)
                        .frame(maxWidth: .infinity)
                }
                .disabled(item == nil)
                .accessibilityIdentifier("quickAddSubmit")
            }
        }
        .navigationTitle(Text("quickAdd", bundle: .module))
        .navigationBarBackButtonHidden(onBack != nil)
        .toolbar {
            if let onBack {
                ToolbarItem(placement: .navigation) {
                    Button(action: onBack) {
                        Label(String(localized: "back", bundle: .module), systemImage: "chevron.backward")
                    }
                }
            }
        }
        .onAppear { kcalFocused = true }
    }

    private func gramsField(_ label: LocalizedStringKey, value: Binding<Double?>) -> some View {
        HStack {
            Text(label, bundle: .module)
            Spacer()
            TextField("0", value: value, format: .number)
                #if os(iOS)
                .keyboardType(.decimalPad)
                #endif
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 90)
            Text("grams", bundle: .module)
                .foregroundStyle(.secondary)
        }
    }
}
