import Foundation
import WellnessModels

public struct MealTemplateGenerator: Sendable {
    public let profile: UserProfile
    public let language: AppLanguage

    public init(profile: UserProfile, language: AppLanguage) {
        self.profile = profile
        self.language = language
    }

    public struct GeneratedMealTemplate: Sendable {
        public let template: MealTemplate
        public let items: [MealTemplateItem]
    }

    /// - Parameter catalogNameById: Maps food id -> English catalog name (from StarterFood).
    ///   Recipes reference foods by English name; this mapping lets resolution work
    ///   regardless of what language the seeded row is stored in.
    public func generateTemplates(
        availableFoods: [FoodItem],
        catalogNameById: [String: String],
        makeId: () -> String
    ) -> [GeneratedMealTemplate] {
        let fitting = availableFoods.filter { ProfileFit.foodFits($0, profile) }
        if fitting.isEmpty { return [] }

        let byRecipeKey = Self.buildRecipeKeyMap(fitting, catalogNameById: catalogNameById)
        let meals = MealSlotPlan.entries(forMealCount: profile.mealCountPerDay)
        var created: [GeneratedMealTemplate] = []
        var usedRecipes = Set<String>()

        for meal in meals {
            guard let recipe = pickRecipe(meal.kind, byName: byRecipeKey, used: usedRecipes) else {
                continue
            }
            usedRecipes.insert(recipe.name)

            let resolved = resolve(recipe, byName: byRecipeKey)
            let portions = MealPortionSolver.solve(
                protein: resolved[.protein],
                carb: resolved[.carb],
                fat: resolved[.fat],
                veg: resolved[.produce],
                extras: [resolved[.leanProtein], resolved[.extraProduce], resolved[.extraFat]].compactMap { $0 },
                kcalTarget: profile.calorieTarget * meal.fraction,
                proteinTarget: profile.proteinTargetG * meal.fraction,
                carbsTarget: profile.carbsTargetG * meal.fraction,
                fatTarget: profile.fatTargetG * meal.fraction
            )
            if portions.isEmpty { continue }

            let templateId = makeId()
            let name: String
            if language == .hebrew, let hebrewName = recipe.nameHe {
                name = "\(meal.slot.label(.hebrew)): \(hebrewName)"
            } else {
                name = "\(meal.slot.label(language)): \(recipe.name)"
            }

            let template = MealTemplate(
                id: templateId,
                name: name,
                description: language == .hebrew
                    ? (recipe.descriptionHe ?? recipe.description)
                    : recipe.description,
                origin: .generated,
                slot: meal.slot
            )

            let items = portions.map { portion in
                MealTemplateItem(
                    id: makeId(),
                    templateId: templateId,
                    foodId: portion.food.id,
                    amount: portion.amount
                )
            }

            created.append(GeneratedMealTemplate(template: template, items: items))
        }
        return created
    }

    // MARK: - Recipe key map

    static func buildRecipeKeyMap(
        _ available: [FoodItem],
        catalogNameById: [String: String]
    ) -> [String: FoodItem] {
        let byId = Dictionary(available.map { ($0.id, $0) }, uniquingKeysWith: { _, b in b })
        var out: [String: FoodItem] = [:]
        // Several English names are shared by distinct catalog rows (e.g. two "Pasta"
        // products). Walk ids in a fixed order and keep the first, so regeneration
        // is deterministic instead of depending on Dictionary iteration order (DOM-6).
        let ordered = catalogNameById.sorted { a, b in
            if let x = Int(a.key), let y = Int(b.key) { return x < y }
            return a.key < b.key
        }
        for (id, englishName) in ordered where out[englishName] == nil {
            if let food = byId[id] { out[englishName] = food }
        }
        return out
    }

    // MARK: - Recipe picking

    private func pickRecipe(
        _ kind: MealSlotKind,
        byName: [String: FoodItem],
        used: Set<String>
    ) -> MealRecipe? {
        let candidates = MealRecipes.forKind(kind).compactMap { adapted($0, byName: byName) }
        var fallback: MealRecipe?
        for recipe in candidates {
            guard canMake(recipe, byName: byName) else { continue }
            if fallback == nil { fallback = recipe }
            if !used.contains(recipe.name) { return recipe }
        }
        return fallback
    }

    private var isLowCarbDiet: Bool {
        switch DietType(legacy: profile.dietType) {
        case .keto, .paleo: true
        default: false
        }
    }

    /// Keto and paleo take the recipe's low-carb swap when its carb slot can't be
    /// met (paleo keeps e.g. sweet potato), or always for keto. Other diets use the
    /// recipe unchanged. nil = the recipe can't be adapted, so it is skipped.
    private func adapted(_ recipe: MealRecipe, byName: [String: FoodItem]) -> MealRecipe? {
        guard isLowCarbDiet, recipe.hasCarbSlot else { return recipe }
        if DietType(legacy: profile.dietType) == .paleo, canMake(recipe, byName: byName) { return recipe }
        return recipe.swappedForLowCarb()
    }

    private func canMake(_ recipe: MealRecipe, byName: [String: FoodItem]) -> Bool {
        recipe.slots.allSatisfy { slot in
            !slot.required || slot.candidates.contains(where: { byName[$0] != nil })
        }
    }

    private func resolve(
        _ recipe: MealRecipe,
        byName: [String: FoodItem]
    ) -> [RecipeRole: FoodItem] {
        var resolved: [RecipeRole: FoodItem] = [:]
        for slot in recipe.slots {
            if resolved[slot.role] != nil { continue }
            let extra = slot.role == .extraProduce || slot.role == .extraFat
            for name in slot.candidates {
                // An extra slot adds something new rather than repeating a food
                // already chosen for another role.
                if let food = byName[name],
                   !extra || !resolved.values.contains(where: { $0.id == food.id }) {
                    resolved[slot.role] = food
                    break
                }
            }
        }
        return resolved
    }
}
