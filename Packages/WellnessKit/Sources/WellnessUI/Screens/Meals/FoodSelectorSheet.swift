import SwiftUI
import WellnessModels
import WellnessStores
import WellnessDomain

struct FoodSelectorSheet: View {
    @Environment(MealFeatureStore.self) private var mealStore
    @Environment(\.dismiss) private var dismiss

    let onSelect: (MealItem) -> Void
    /// Offer "Quick add" (calories without a food). Off for templates and plans,
    /// whose items must point at a real food.
    var allowsQuickAdd = false
    /// A food that must not be offered (a recipe's own food while editing it).
    var excludedFoodId: String?

    @State private var searchText = ""
    @State private var selectedCategory: FoodCategory?
    @State private var selectedFood: FoodItem?
    @State private var amount: Double = 100
    @State private var mealId = ""
    @State private var recent: [RecentFood] = []
    @State private var quickAdding = false
    // Barcode scan (Q4): scanner → lookup → amount (own food) or editor (new food).
    @State private var scanning = false
    @State private var scannedCode: String?
    @State private var lookingUp = false
    @State private var draft: ScannedFoodDraft?
    @State private var creatingRecipe = false

    var body: some View {
        Group {
            if quickAdding {
                QuickAddForm(onAdd: onSelect, onBack: { quickAdding = false })
            } else if let food = selectedFood {
                amountView(food: food)
            } else {
                foodListView
            }
        }
        .navigationTitle(Text("addFood", bundle: .module))
        .task {
            // Opened from a long-press before Meals loaded the catalog: load it here
            // rather than show an empty list.
            if mealStore.foods.isEmpty { await mealStore.loadFoods() }
            if mealStore.recipes.isEmpty { await mealStore.loadTemplates() }
            recent = await mealStore.recentFoods()
            #if DEBUG
            if let code = DebugBarcode.fakeScan { await handleScan(code) }
            #endif
        }
        .sheet(isPresented: $scanning, onDismiss: {
            if let code = scannedCode {
                scannedCode = nil
                Task { await handleScan(code) }
            }
        }) {
            NavigationStack {
                BarcodeScannerSheet { scannedCode = $0 }
            }
        }
        .sheet(item: $draft) { draft in
            NavigationStack {
                FoodEditorSheet(draft: draft.food, notice: draft.notice) { saved in
                    open(saved)
                }
            }
        }
        .sheet(isPresented: $creatingRecipe) {
            NavigationStack {
                RecipeEditorScreen(recipeId: nil) { saved in open(saved) }
            }
        }
        .overlay {
            if lookingUp {
                ProgressView { Text("barcodeLookingUp", bundle: .module) }
                    .padding()
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button { dismiss() } label: { Text("cancel", bundle: .module) }
            }
        }
    }

    private var foodListView: some View {
        List {
            if searchText.isEmpty {
                Section {
                    Button { scanning = true } label: {
                        Label(String(localized: "scanBarcode", bundle: .module), systemImage: "barcode.viewfinder")
                    }
                    .accessibilityIdentifier("scanBarcodeRow")
                    if allowsQuickAdd {
                        Button { quickAdding = true } label: {
                            Label(String(localized: "quickAdd", bundle: .module), systemImage: "bolt.fill")
                        }
                        .accessibilityIdentifier("quickAddButton")
                    }
                    if offersRecipe { createRecipeRow }
                }
            }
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

            // Recent foods open at the amount used last time.
            if searchText.isEmpty && selectedCategory == nil && !recentFoods.isEmpty {
                Section {
                    ForEach(recentFoods, id: \.food.id) { entry in
                        Button {
                            amount = FoodNutritionMath.displayQuantity(entry.food, storedQuantity: entry.lastAmount)
                            selectedFood = entry.food
                        } label: {
                            FoodRow(food: entry.food)
                        }
                        .tint(.primary)
                    }
                } header: {
                    Text("recent", bundle: .module)
                }
            }

            Section {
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

            // Searching for a home-cooked dish that isn't there: build it (L11).
            if !searchText.isEmpty && offersRecipe {
                Section { createRecipeRow }
            }
        }
        .searchable(text: $searchText, prompt: Text("searchFoods", bundle: .module))
        .toolbar {
            // Beside the search field: scan instead of typing.
            ToolbarItem(placement: .primaryAction) {
                Button { scanning = true } label: {
                    Label(String(localized: "scanBarcode", bundle: .module), systemImage: "barcode.viewfinder")
                }
                .disabled(lookingUp)
                .accessibilityIdentifier("scanBarcodeButton")
            }
        }
    }

    /// "Create recipe" is offered when logging, not while picking a recipe's own
    /// ingredients (no recipe inside its own editor).
    private var offersRecipe: Bool { excludedFoodId == nil }

    private var createRecipeRow: some View {
        Button { creatingRecipe = true } label: {
            Label(String(localized: "createRecipe", bundle: .module), systemImage: "frying.pan")
        }
        .accessibilityIdentifier("createRecipeRow")
    }

    /// Own food → its amount screen (one tap adds it). Found online → the editor
    /// prefilled for review; not found / offline → the editor with only the barcode.
    private func handleScan(_ code: String) async {
        lookingUp = true
        let result = await mealStore.lookUpBarcode(code)
        lookingUp = false
        switch result {
        case .foundLocally(let food):
            open(food)
        case .foundOnline(let food):
            draft = ScannedFoodDraft(food: food, notice: .foundOnline)
        case .notFound(let code), .offline(let code):
            let empty = FoodNutritionMath.per100gFood(
                id: UUID().uuidString, name: "", brand: nil, barcode: code,
                kcal: nil, protein: nil, carbs: nil, fat: nil, now: .now)
            if case .offline = result {
                draft = ScannedFoodDraft(food: empty, notice: .offline)
            } else {
                draft = ScannedFoodDraft(food: empty, notice: .notFound)
            }
        }
    }

    /// Opens a food's amount screen at the amount used last time, else the default.
    private func open(_ food: FoodItem) {
        let last = recent.first { $0.foodId == food.id }?.lastAmount
        amount = last.map { FoodNutritionMath.displayQuantity(food, storedQuantity: $0) } ?? defaultAmount(for: food)
        quickAdding = false
        selectedFood = food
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
                    Text(FoodNutritionMath.localizedUnit(
                        language: currentUnitLanguage(), unit: FoodNutritionMath.displayUnitLabel(food)))
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 12) {
                    ForEach(quickAmounts(for: food), id: \.self) { q in
                        Button("\(FoodNutritionMath.roundedInt(q))") { amount = q }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                    }
                }
                // A weighed recipe is logged in grams; one tap fills one serving.
                if let grams = servingGrams(for: food) {
                    Button {
                        amount = grams.rounded()
                    } label: {
                        Text("recipeOneServing", bundle: .module)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .accessibilityIdentifier("recipeOneServing")
                }
            } header: {
                Text("amount", bundle: .module)
            }
            Section {
                LabeledContent(String(localized: "calories", bundle: .module), value: "\(FoodNutritionMath.roundedInt(macros.kcal)) \(String(localized: "kcal", bundle: .module))")
                LabeledContent(String(localized: "protein", bundle: .module), value: gramsValue(macros.protein.rounded()))
                LabeledContent(String(localized: "carbs", bundle: .module), value: gramsValue(macros.carbs.rounded()))
                LabeledContent(String(localized: "fat", bundle: .module), value: gramsValue(macros.fat.rounded()))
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
                // A 0 (or negative / non-finite) amount must not add an item (UI-11).
                .disabled(!(amount.isFinite && amount > 0))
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

    private var recentFoods: [(food: FoodItem, lastAmount: Double)] {
        recent.compactMap { r in mealStore.food(byId: r.foodId).map { ($0, r.lastAmount) } }
    }

    private var filteredFoods: [FoodItem] {
        var result = mealStore.foods
        if let excludedFoodId { result = result.filter { $0.id != excludedFoodId } }
        if let cat = selectedCategory {
            result = result.filter { $0.category == cat }
        }
        if !searchText.isEmpty {
            let query = searchText.lowercased()
            result = result.filter { $0.name.lowercased().contains(query) }
        }
        return result
    }

    /// Grams in one serving of a weighed recipe; nil for anything else.
    private func servingGrams(for food: FoodItem) -> Double? {
        guard Recipe.isRecipeId(food.id), let recipe = mealStore.recipe(byId: food.id) else { return nil }
        return FoodNutritionMath.recipeServingGrams(recipe)
    }

    private func defaultAmount(for food: FoodItem) -> Double {
        if let grams = servingGrams(for: food) { return grams.rounded() }
        return switch food.servingKind {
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
    @Environment(\.wellnessTheme) private var theme
    let food: FoodItem

    /// Nutrition shown for a sensible reference amount (100 g / 100 ml / 1 piece),
    /// not the raw per-unit numbers: per-ml foods store ~0.4 kcal/ml, which the old
    /// `Int()` truncation displayed as "0 kcal/ml" (UI-3).
    private var reference: (macros: NutritionMacros, label: String) {
        let stored: Double = switch food.servingKind {
        case .per100g: 1
        case .perGram, .perMl: 100
        case .perOz, .perCount: 1
        }
        return (
            FoodNutritionMath.computeMacros(food, storedQuantity: stored),
            FoodNutritionMath.formatAmountLine(food, storedQuantity: stored, language: currentUnitLanguage())
        )
    }

    var body: some View {
        let ref = reference
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(food.name)
                    .font(.body)
                Spacer()
                Text("\(FoodNutritionMath.roundedInt(ref.macros.kcal)) \(String(localized: "kcal", bundle: .module))/\(ref.label)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 12) {
                MacroLabel(value: ref.macros.protein, label: "macroP", color: theme.protein)
                MacroLabel(value: ref.macros.carbs, label: "macroC", color: theme.carbs)
                MacroLabel(value: ref.macros.fat, label: "macroF", color: theme.fat)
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
