import Foundation
import WellnessModels

// MARK: - Recipe nutrition (L11)

extension FoodNutritionMath {
    /// Most servings one recipe may make: a typo guard (an extra zero).
    public static let recipeMaxServings: Double = 100
    /// Heaviest cooked dish, in grams (a 20 kg pot).
    public static let recipeMaxCookedGrams: Double = 20_000

    /// Whole-pot nutrition: the sum of every ingredient's macros, unrounded.
    /// An ingredient whose food is missing (deleted) counts as nothing.
    public static func recipeTotals(_ recipe: Recipe, foods: [String: FoodItem]) -> NutritionMacros {
        recipe.components.reduce(into: NutritionMacros.zero) { total, c in
            guard let food = foods[c.foodId] else { return }
            let m = computeMacros(food, storedQuantity: c.amount)
            total.kcal += m.kcal
            total.protein += m.protein
            total.carbs += m.carbs
            total.fat += m.fat
        }
    }

    /// One serving: the totals divided by the servings (at least 1).
    public static func recipePerServing(_ recipe: Recipe, foods: [String: FoodItem]) -> NutritionMacros {
        scaled(recipeTotals(recipe, foods: foods), by: 1 / validServings(recipe.servings))
    }

    /// 100 g of the cooked dish; nil when the cooked weight is unknown.
    public static func recipePer100g(_ recipe: Recipe, foods: [String: FoodItem]) -> NutritionMacros? {
        guard let grams = validCookedGrams(recipe.cookedGrams) else { return nil }
        return scaled(recipeTotals(recipe, foods: foods), by: 100 / grams)
    }

    /// Grams in one serving; nil when the cooked weight is unknown.
    public static func recipeServingGrams(_ recipe: Recipe) -> Double? {
        validCookedGrams(recipe.cookedGrams).map { $0 / validServings(recipe.servings) }
    }

    /// Servings as saved: a non-finite or below-1 value is 1, capped at the maximum.
    public static func validServings(_ servings: Double) -> Double {
        guard servings.isFinite, servings >= 1 else { return 1 }
        return min(servings, recipeMaxServings)
    }

    /// Cooked weight as saved: nil unless finite, above 0 and at most the maximum.
    public static func validCookedGrams(_ grams: Double?) -> Double? {
        guard let grams, grams.isFinite, grams > 0, grams <= recipeMaxCookedGrams else { return nil }
        return grams
    }

    /// The food a recipe is logged through (same id). Weighed → per 100 g, so
    /// the user logs grams; otherwise per serving. Allergen and diet tags of the
    /// ingredients carry over, so diet filters still see them. The values are a
    /// snapshot: logged meal items keep theirs when the recipe changes later.
    public static func recipeFood(_ recipe: Recipe, foods: [String: FoodItem]) -> FoodItem {
        let tags = recipe.components.reduce(into: Set<FoodTag>()) { tags, c in
            if let food = foods[c.foodId] { tags.formUnion(food.tags) }
        }
        let unit: FoodServingUnit
        let values: NutritionMacros
        if let per100 = recipePer100g(recipe, foods: foods) {
            unit = .per100g
            values = per100
        } else {
            unit = .serving
            values = recipePerServing(recipe, foods: foods)
        }
        return FoodItem(
            id: recipe.id, name: recipe.name, unit: unit.rawValue,
            kcalPerUnit: values.kcal, proteinPerUnit: values.protein,
            carbsPerUnit: values.carbs, fatPerUnit: values.fat,
            isStarter: false, tags: tags, category: recipe.category,
            createdAt: recipe.createdAt, updatedAt: recipe.updatedAt)
    }

    /// A logged amount of a recipe's food, restated after the recipe switched
    /// between per-serving and per-100 g (a cooked weight added or removed), so a
    /// past "1 serving" still reads as one serving. Nil when nothing changes or no
    /// weight is known to convert with. Only the amount moves: the item keeps its
    /// logged calories and macros.
    public static func recipeAmountAfterUnitChange(_ amount: Double, from old: Recipe, to new: Recipe) -> Double? {
        let oldGrams = recipeServingGrams(old), newGrams = recipeServingGrams(new)
        switch (oldGrams, newGrams) {
        case (nil, let grams?): return amount * grams / 100        // servings → 100 g units
        case (let grams?, nil): return amount * 100 / grams        // 100 g units → servings
        default: return nil
        }
    }

    private static func scaled(_ m: NutritionMacros, by factor: Double) -> NutritionMacros {
        NutritionMacros(kcal: m.kcal * factor, protein: m.protein * factor,
                        carbs: m.carbs * factor, fat: m.fat * factor)
    }
}

// MARK: - Storage shape

/// How a `Recipe` is kept without a schema change: a meal-template row with
/// `origin == .recipe` (same id as the recipe) whose items are the ingredients,
/// plus up to two yield rows under sentinel food ids (like `MealItem.quickAddFoodId`)
/// carrying the servings and the cooked weight. The recipe's name and category
/// live on its food row; the template keeps a copy of the name.
public enum RecipeCodec: Sendable {
    /// Yield row: `amount` = servings.
    public static let servingsFoodId = "recipe-yield:servings"
    /// Yield row: `amount` = cooked total grams.
    public static let cookedGramsFoodId = "recipe-yield:cookedGrams"

    public static func isYieldRow(_ foodId: String) -> Bool {
        foodId == servingsFoodId || foodId == cookedGramsFoodId
    }

    /// Template item rows carry no order, so an ingredient's row id holds its
    /// position: `<recipe id>#c<index>`. Loading sorts by it.
    public static func componentId(recipeId: String, index: Int) -> String {
        recipeId + "#c" + String(format: "%03d", index)
    }

    private static func position(_ itemId: String) -> Int {
        guard let r = itemId.range(of: "#c", options: .backwards) else { return Int.max }
        return Int(itemId[r.upperBound...]) ?? Int.max
    }

    /// The recipe with its ingredients keyed by position, as it reads back after saving.
    public static func canonical(_ recipe: Recipe) -> Recipe {
        var r = recipe
        r.components = recipe.components.enumerated().map { index, c in
            RecipeComponent(id: componentId(recipeId: recipe.id, index: index), foodId: c.foodId, amount: c.amount)
        }
        return r
    }

    /// The template row that stores a recipe.
    public static func template(for recipe: Recipe) -> MealTemplate {
        var items = canonical(recipe).components.map {
            MealTemplateItem(id: $0.id, templateId: recipe.id, foodId: $0.foodId, amount: $0.amount)
        }
        items.append(MealTemplateItem(
            id: recipe.id + "#servings", templateId: recipe.id, foodId: servingsFoodId,
            amount: FoodNutritionMath.validServings(recipe.servings)))
        if let grams = FoodNutritionMath.validCookedGrams(recipe.cookedGrams) {
            items.append(MealTemplateItem(
                id: recipe.id + "#cookedGrams", templateId: recipe.id, foodId: cookedGramsFoodId,
                amount: grams))
        }
        return MealTemplate(
            id: recipe.id, name: recipe.name, origin: .recipe, isFavorite: recipe.isFavorite,
            createdAt: recipe.createdAt, updatedAt: recipe.updatedAt, items: items)
    }

    /// The recipe a template row stores; nil when the row is not a recipe.
    /// `food` (the recipe's food, if present) supplies the current name and category.
    public static func recipe(from template: MealTemplate, food: FoodItem?) -> Recipe? {
        guard template.origin == .recipe else { return nil }
        let servings = template.items.first { $0.foodId == servingsFoodId }?.amount ?? 1
        let grams = template.items.first { $0.foodId == cookedGramsFoodId }?.amount
        let components = template.items
            .filter { !isYieldRow($0.foodId) }
            .sorted { (position($0.id), $0.id) < (position($1.id), $1.id) }
            .map { RecipeComponent(id: $0.id, foodId: $0.foodId, amount: $0.amount) }
        return Recipe(
            id: template.id, name: food?.name ?? template.name, components: components,
            servings: FoodNutritionMath.validServings(servings),
            cookedGrams: FoodNutritionMath.validCookedGrams(grams),
            category: food?.category ?? .preparedDishes,
            isFavorite: template.isFavorite,
            createdAt: template.createdAt, updatedAt: template.updatedAt)
    }

    /// A copy under a new id, its ingredients re-keyed, named `name`.
    public static func duplicate(_ recipe: Recipe, name: String, id: String, now: Date,
                                 makeId: () -> String = { UUID().uuidString }) -> Recipe {
        var copy = recipe
        copy.id = id
        copy.name = name
        copy.isFavorite = false
        copy.createdAt = now
        copy.updatedAt = now
        copy.components = recipe.components.map {
            RecipeComponent(id: makeId(), foodId: $0.foodId, amount: $0.amount)
        }
        return copy
    }
}
