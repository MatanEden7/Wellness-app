import SwiftUI
import WellnessModels
import WellnessStores
import WellnessDomain

/// Builds or edits a recipe (L11): ingredients with amounts, how many servings the
/// pot makes and, optionally, its cooked weight; shows per-serving and per-100 g
/// nutrition. Saving writes the recipe's food (what food search logs) and its
/// ingredient rows; meals already logged keep their numbers.
public struct RecipeEditorScreen: View {
    @Environment(MealFeatureStore.self) private var mealStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.wellnessTheme) private var theme

    let editingRecipeId: String?
    /// Called with the saved recipe's food (food search then opens its amount).
    private let onSaved: ((FoodItem) -> Void)?

    @State private var recipeId: String
    @State private var name = ""
    @State private var components: [RecipeComponent] = []
    @State private var servings: Double = 4
    @State private var cookedGrams: Double?
    @State private var showFoodSelector = false
    @State private var isSaving = false
    @State private var saveFailed = false
    @State private var loaded: Recipe?
    @State private var didLoad = false

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isNew: Bool { editingRecipeId == nil }

    public init(recipeId: String? = nil) {
        self.editingRecipeId = recipeId
        self.onSaved = nil
        _recipeId = State(initialValue: recipeId ?? Recipe.makeId())
    }

    init(recipeId: String?, onSaved: ((FoodItem) -> Void)?) {
        self.editingRecipeId = recipeId
        self.onSaved = onSaved
        _recipeId = State(initialValue: recipeId ?? Recipe.makeId())
    }

    /// The recipe as currently edited.
    private var draft: Recipe {
        var r = loaded ?? Recipe(id: recipeId, name: trimmedName)
        r.name = trimmedName
        r.components = components
        r.servings = servings
        r.cookedGrams = cookedGrams
        return r
    }

    private var canSave: Bool {
        !trimmedName.isEmpty && !components.isEmpty && !isSaving
            && servings.isFinite && servings >= 1 && servings <= FoodNutritionMath.recipeMaxServings
            && (cookedGrams == nil || FoodNutritionMath.validCookedGrams(cookedGrams) != nil)
    }

    public var body: some View {
        let foods = mealStore.foodsById
        Form {
            Section {
                TextField(String(localized: "recipeName", bundle: .module), text: $name)
                    .accessibilityIdentifier("recipeNameField")
            }

            Section {
                if components.isEmpty {
                    Text("recipeNoIngredients", bundle: .module)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(components) { component in
                        ingredientRow(component, food: foods[component.foodId])
                    }
                    .onDelete { components.remove(atOffsets: $0) }
                }
                Button {
                    showFoodSelector = true
                } label: {
                    Label(String(localized: "recipeAddIngredient", bundle: .module), systemImage: "plus.circle")
                }
                .accessibilityIdentifier("recipeAddIngredient")
            } header: {
                Text("recipeIngredients", bundle: .module)
            }

            Section {
                Stepper(value: $servings, in: 1...FoodNutritionMath.recipeMaxServings, step: 1) {
                    LabeledContent(String(localized: "recipeServings", bundle: .module),
                                   value: "\(FoodNutritionMath.roundedInt(servings))")
                }
                HStack {
                    Text("recipeCookedWeight", bundle: .module)
                    Spacer()
                    TextField(String(localized: "recipeOptional", bundle: .module),
                              value: $cookedGrams, format: .number)
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 100)
                        .accessibilityIdentifier("recipeCookedWeightField")
                    Text(gramsUnit).foregroundStyle(.secondary)
                }
            } header: {
                Text("recipeYield", bundle: .module)
            } footer: {
                Text("recipeCookedWeightFooter", bundle: .module)
            }

            Section {
                nutritionCard(
                    title: String(localized: "recipePerServing", bundle: .module),
                    macros: FoodNutritionMath.recipePerServing(draft, foods: foods),
                    subtitle: FoodNutritionMath.recipeServingGrams(draft).map {
                        withUnit("\(FoodNutritionMath.roundedInt($0))", gramsUnit)
                    })
                if let per100 = FoodNutritionMath.recipePer100g(draft, foods: foods) {
                    nutritionCard(title: String(localized: "recipePer100g", bundle: .module),
                                  macros: per100, subtitle: nil)
                }
            } header: {
                Text("nutrition", bundle: .module)
            }
        }
        .navigationTitle(Text(isNew
            ? String(localized: "newRecipe", bundle: .module)
            : String(localized: "editRecipe", bundle: .module)))
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button { Task { await save() } } label: { Text("save", bundle: .module) }
                    .disabled(!canSave)
                    .accessibilityIdentifier("recipeSave")
            }
            if onSaved != nil {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Text("cancel", bundle: .module) }
                }
            }
        }
        .alert(Text("somethingWentWrong", bundle: .module), isPresented: $saveFailed) {
            Button { } label: { Text("ok", bundle: .module) }
        } message: {
            Text("saveFailed", bundle: .module)
        }
        .sheet(isPresented: $showFoodSelector) {
            NavigationStack {
                FoodSelectorSheet(onSelect: { item in
                    components.append(RecipeComponent(
                        id: UUID().uuidString, foodId: item.foodId, amount: item.amount))
                }, excludedFoodId: recipeId)
            }
        }
        .task {
            if mealStore.foods.isEmpty { await mealStore.loadFoods() }
            guard !didLoad else { return }
            if mealStore.recipes.isEmpty { await mealStore.loadTemplates() }
            didLoad = true
            if let id = editingRecipeId, let recipe = mealStore.recipe(byId: id) {
                loaded = recipe
                name = recipe.name
                components = recipe.components
                servings = recipe.servings
                cookedGrams = recipe.cookedGrams
            }
        }
    }

    private var gramsUnit: String {
        FoodNutritionMath.localizedUnit(language: currentUnitLanguage(), unit: "g")
    }

    @ViewBuilder
    private func ingredientRow(_ component: RecipeComponent, food: FoodItem?) -> some View {
        HStack {
            Text(food?.name ?? String(localized: "unknownFood", bundle: .module))
            Spacer()
            if let food {
                Text(FoodNutritionMath.formatAmountLine(
                    food, storedQuantity: component.amount, language: currentUnitLanguage()))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// A centered summary: calories, then the three macros (each rounded once).
    private func nutritionCard(title: String, macros: NutritionMacros, subtitle: String?) -> some View {
        let shown = DisplayedMacros(macros)
        return VStack(spacing: 6) {
            Text(title).font(.subheadline.weight(.semibold))
            if let subtitle {
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
            Text("\(shown.kcal) \(String(localized: "kcal", bundle: .module))")
                .font(.title3.weight(.bold))
                .monospacedDigit()
            HStack(spacing: 16) {
                MacroLabel(rounded: shown.protein, label: "macroP", color: theme.protein)
                MacroLabel(rounded: shown.carbs, label: "macroC", color: theme.carbs)
                MacroLabel(rounded: shown.fat, label: "macroF", color: theme.fat)
            }
            .font(.caption)
        }
        .frame(maxWidth: .infinity)
        .multilineTextAlignment(.center)
        .padding(.vertical, 4)
    }

    private func save() async {
        guard canSave else { return }          // double-tap guard (DATA-12)
        isSaving = true
        defer { isSaving = false }
        let recipe = draft
        do {
            try await mealStore.saveRecipe(recipe)
            if let onSaved, let food = mealStore.food(byId: recipe.id) { onSaved(food) }
            dismiss()
        } catch {
            saveFailed = true
        }
    }
}

/// The user's recipes: tap to edit; swipe to duplicate or delete (L11).
public struct RecipesScreen: View {
    @Environment(MealFeatureStore.self) private var mealStore

    public init() {}

    public var body: some View {
        List {
            if mealStore.recipes.isEmpty {
                ContentUnavailableView(
                    String(localized: "noRecipes", bundle: .module),
                    systemImage: "frying.pan",
                    description: Text("recipesEmpty", bundle: .module))
            } else {
                ForEach(mealStore.recipes) { recipe in
                    NavigationLink(value: AppRoute.recipeEdit(id: recipe.id)) {
                        RecipeListRow(recipe: recipe, foods: mealStore.foodsById)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) { delete(recipe) } label: {
                            Label(String(localized: "delete", bundle: .module), systemImage: "trash")
                        }
                    }
                    .swipeActions(edge: .leading, allowsFullSwipe: false) {
                        Button { duplicate(recipe) } label: {
                            Label(String(localized: "duplicate", bundle: .module), systemImage: "plus.square.on.square")
                        }
                        .tint(.blue)
                    }
                    .contextMenu {
                        Button { duplicate(recipe) } label: {
                            Label(String(localized: "duplicate", bundle: .module), systemImage: "plus.square.on.square")
                        }
                        Button(role: .destructive) { delete(recipe) } label: {
                            Label(String(localized: "delete", bundle: .module), systemImage: "trash")
                        }
                    }
                }
            }
        }
        .navigationTitle(Text("recipes", bundle: .module))
        .toolbar {
            ToolbarItem(placement: .automatic) {
                NavigationLink(value: AppRoute.recipeEdit(id: nil)) {
                    Image(systemName: "plus")
                }
                .accessibilityLabel(Text("newRecipe", bundle: .module))
            }
        }
        .task {
            await mealStore.loadFoods()
            await mealStore.loadTemplates()
        }
        .alert(Text("somethingWentWrong", bundle: .module),
               isPresented: Binding(get: { mealStore.didFail },
                                    set: { if !$0 { mealStore.didFail = false } })) {
            Button { } label: { Text("ok", bundle: .module) }
        } message: {
            Text("saveFailed", bundle: .module)
        }
    }

    private func delete(_ recipe: Recipe) {
        Task { await mealStore.attempt("delete recipe") { try await mealStore.deleteRecipe(id: recipe.id) } }
    }

    private func duplicate(_ recipe: Recipe) {
        let name = String(format: String(localized: "recipeCopyName", bundle: .module), recipe.name)
        Task { await mealStore.attempt("duplicate recipe") { try await mealStore.duplicateRecipe(recipe, name: name) } }
    }
}

private struct RecipeListRow: View {
    let recipe: Recipe
    let foods: [String: FoodItem]

    var body: some View {
        let perServing = DisplayedMacros(FoodNutritionMath.recipePerServing(recipe, foods: foods))
        VStack(alignment: .leading, spacing: 4) {
            Text(recipe.name).font(.headline)
            Text(String(format: String(localized: "recipeRowSummary", bundle: .module),
                        perServing.kcal, FoodNutritionMath.roundedInt(recipe.servings)))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}
