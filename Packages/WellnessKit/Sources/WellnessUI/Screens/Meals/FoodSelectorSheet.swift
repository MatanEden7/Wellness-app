import SwiftUI
import WellnessModels
import WellnessStores
import WellnessDomain

struct FoodSelectorSheet: View {
    @Environment(MealFeatureStore.self) private var mealStore
    @Environment(\.dismiss) private var dismiss

    let onSelect: (MealItem) -> Void

    @State private var searchText = ""
    @State private var selectedCategory: FoodCategory?
    @State private var selectedFood: FoodItem?
    @State private var amount: Double = 100
    @State private var mealId = ""

    var body: some View {
        Group {
            if let food = selectedFood {
                amountView(food: food)
            } else {
                foodListView
            }
        }
        .navigationTitle(Text("addFood", bundle: .module))
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button { dismiss() } label: { Text("cancel", bundle: .module) }
            }
        }
    }

    private var foodListView: some View {
        List {
            Section {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        FilterChip(label: String(localized: "allCategories", bundle: .module), isSelected: selectedCategory == nil) {
                            selectedCategory = nil
                        }
                        ForEach(FoodCategory.displayOrder, id: \.self) { cat in
                            FilterChip(label: categoryLabel(cat), isSelected: selectedCategory == cat) {
                                selectedCategory = cat
                            }
                        }
                    }
                    .padding(.horizontal)
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }

            ForEach(filteredFoods) { food in
                Button {
                    amount = defaultAmount(for: food)
                    selectedFood = food
                } label: {
                    FoodRow(food: food)
                }
                .tint(.primary)
            }
        }
        .searchable(text: $searchText, prompt: Text("searchFoods", bundle: .module))
    }

    private func amountView(food: FoodItem) -> some View {
        let macros = FoodNutritionMath.computeMacrosFromDisplay(food, displayQuantity: amount)
        return Form {
            Section {
                HStack {
                    Text(food.name)
                        .font(.headline)
                    Spacer()
                    if let brand = food.brand {
                        Text(brand)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Section {
                HStack {
                    TextField(String(localized: "amount", bundle: .module), value: $amount, format: .number)
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                        .frame(width: 100)
                    Text(FoodNutritionMath.displayUnitLabel(food))
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 12) {
                    ForEach(quickAmounts(for: food), id: \.self) { q in
                        Button("\(Int(q))") { amount = q }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                    }
                }
            } header: {
                Text("amount", bundle: .module)
            }
            Section {
                LabeledContent(String(localized: "calories", bundle: .module), value: "\(Int(macros.kcal)) \(String(localized: "kcal", bundle: .module))")
                LabeledContent(String(localized: "protein", bundle: .module), value: gramsValue(Int(macros.protein)))
                LabeledContent(String(localized: "carbs", bundle: .module), value: gramsValue(Int(macros.carbs)))
                LabeledContent(String(localized: "fat", bundle: .module), value: gramsValue(Int(macros.fat)))
            } header: {
                Text("nutrition", bundle: .module)
            }
            Section {
                Button {
                    let stored = FoodNutritionMath.storedQuantity(food, displayQuantity: amount)
                    let m = FoodNutritionMath.computeMacros(food, storedQuantity: stored)
                    let item = MealItem(
                        id: UUID().uuidString, mealId: mealId,
                        foodId: food.id, amount: stored,
                        kcal: m.kcal, protein: m.protein,
                        carbs: m.carbs, fat: m.fat
                    )
                    onSelect(item)
                    dismiss()
                } label: {
                    Text("addToMeal", bundle: .module)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button { selectedFood = nil } label: {
                    Label(String(localized: "back", bundle: .module), systemImage: "chevron.backward")
                }
            }
        }
    }

    private var filteredFoods: [FoodItem] {
        var result = mealStore.foods
        if let cat = selectedCategory {
            result = result.filter { $0.category == cat }
        }
        if !searchText.isEmpty {
            let query = searchText.lowercased()
            result = result.filter { $0.name.lowercased().contains(query) }
        }
        return result
    }

    private func defaultAmount(for food: FoodItem) -> Double {
        switch food.servingKind {
        case .per100g: 100
        case .perGram: 100
        case .perMl:   250
        case .perOz:   4
        case .perCount: 1
        }
    }

    private func quickAmounts(for food: FoodItem) -> [Double] {
        switch food.servingKind {
        case .per100g:  [50, 100, 150, 200]
        case .perGram:  [50, 100, 150, 200]
        case .perMl:    [100, 200, 250, 500]
        case .perOz:    [1, 2, 4, 8]
        case .perCount: [1, 2, 3, 4]
        }
    }

    private func categoryLabel(_ cat: FoodCategory) -> String {
        foodCategoryLabel(cat)
    }
}

struct FoodRow: View {
    let food: FoodItem

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(food.name)
                    .font(.body)
                Spacer()
                Text("\(Int(food.kcalPerUnit)) \(String(localized: "kcal", bundle: .module))/\(food.unit)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 12) {
                MacroLabel(value: food.proteinPerUnit, label: "macroP", color: .blue)
                MacroLabel(value: food.carbsPerUnit, label: "macroC", color: .orange)
                MacroLabel(value: food.fatPerUnit, label: "macroF", color: .yellow)
            }
            .font(.caption2)
        }
        .padding(.vertical, 2)
    }
}

struct FilterChip: View {
    let label: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.caption)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(isSelected ? Color.accentColor : Color.secondary.opacity(0.2))
                .foregroundStyle(isSelected ? .white : .primary)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
