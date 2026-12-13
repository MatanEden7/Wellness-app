import Testing
import Foundation
import WellnessModels
@testable import WellnessDomain

// L11: recipe nutrition and the storage shape.

private let t = Date(timeIntervalSince1970: 1_780_000_000)

/// Per 100 g: eggs 143 kcal, tomatoes 18 kcal; oil per tbsp 119 kcal.
private let eggs = FoodItem(id: "egg", name: "Eggs", unit: "100g", kcalPerUnit: 143,
                            proteinPerUnit: 12.6, carbsPerUnit: 0.7, fatPerUnit: 9.5,
                            tags: [.eggs, .animalProduct])
private let tomatoes = FoodItem(id: "tom", name: "Tomatoes", unit: "100g", kcalPerUnit: 18,
                                proteinPerUnit: 0.9, carbsPerUnit: 3.9, fatPerUnit: 0.2)
private let oil = FoodItem(id: "oil", name: "Olive oil", unit: "tbsp", kcalPerUnit: 119,
                           proteinPerUnit: 0, carbsPerUnit: 0, fatPerUnit: 13.5)
private let foods = Dictionary(uniqueKeysWithValues: [eggs, tomatoes, oil].map { ($0.id, $0) })

/// Shakshuka: 300 g eggs, 400 g tomatoes, 2 tbsp oil.
private func shakshuka(servings: Double = 4, cooked: Double? = nil) -> Recipe {
    Recipe(id: "recipe-1", name: "Shakshuka", components: [
        RecipeComponent(id: "c1", foodId: "egg", amount: 3),
        RecipeComponent(id: "c2", foodId: "tom", amount: 4),
        RecipeComponent(id: "c3", foodId: "oil", amount: 2),
    ], servings: servings, cookedGrams: cooked, createdAt: t, updatedAt: t)
}

@Suite("Recipe builder — nutrition (L11)")
struct RecipeNutritionTests {
    @Test("totals sum every ingredient through computeMacros")
    func totals() {
        let total = FoodNutritionMath.recipeTotals(shakshuka(), foods: foods)
        #expect(abs(total.kcal - (429 + 72 + 238)) < 1e-9)
        #expect(abs(total.fat - (28.5 + 0.8 + 27)) < 1e-9)
    }

    @Test("per serving divides by the servings")
    func perServing() {
        let one = FoodNutritionMath.recipePerServing(shakshuka(servings: 4), foods: foods)
        #expect(abs(one.kcal - 739.0 / 4) < 1e-9)
    }

    @Test("per 100 g needs the cooked weight")
    func per100g() {
        #expect(FoodNutritionMath.recipePer100g(shakshuka(), foods: foods) == nil)
        let per = FoodNutritionMath.recipePer100g(shakshuka(cooked: 739), foods: foods)
        #expect(abs((per?.kcal ?? 0) - 100) < 1e-9)
        #expect(FoodNutritionMath.recipeServingGrams(shakshuka(servings: 4, cooked: 800)) == 200)
    }

    @Test("a missing ingredient food counts as nothing")
    func missingFood() {
        var r = shakshuka()
        r.components.append(RecipeComponent(id: "c4", foodId: "gone", amount: 5))
        #expect(FoodNutritionMath.recipeTotals(r, foods: foods) == FoodNutritionMath.recipeTotals(shakshuka(), foods: foods))
    }

    @Test("servings and weight are guarded", arguments: [
        (0.0, 1.0), (-3.0, 1.0), (Double.nan, 1.0), (Double.infinity, 1.0), (6.0, 6.0), (1000.0, 100.0),
    ])
    func validServings(_ pair: (Double, Double)) {
        #expect(FoodNutritionMath.validServings(pair.0) == pair.1)
    }

    @Test("cooked weight outside 0…20 kg is dropped")
    func validWeight() {
        #expect(FoodNutritionMath.validCookedGrams(nil) == nil)
        #expect(FoodNutritionMath.validCookedGrams(0) == nil)
        #expect(FoodNutritionMath.validCookedGrams(.nan) == nil)
        #expect(FoodNutritionMath.validCookedGrams(25_000) == nil)
        #expect(FoodNutritionMath.validCookedGrams(850) == 850)
    }

    @Test("a logged amount is restated when the recipe changes unit")
    func amountAfterUnitChange() {
        let bySering = shakshuka(servings: 4), weighed = shakshuka(servings: 4, cooked: 800)
        #expect(FoodNutritionMath.recipeAmountAfterUnitChange(1, from: bySering, to: weighed) == 2)
        #expect(FoodNutritionMath.recipeAmountAfterUnitChange(2, from: weighed, to: bySering) == 1)
        #expect(FoodNutritionMath.recipeAmountAfterUnitChange(1, from: weighed, to: shakshuka(servings: 2, cooked: 800)) == nil)
        #expect(FoodNutritionMath.recipeAmountAfterUnitChange(1, from: bySering, to: bySering) == nil)
    }

    @Test("unweighed recipe food is per serving; weighed is per 100 g")
    func recipeFood() {
        let bySering = FoodNutritionMath.recipeFood(shakshuka(), foods: foods)
        #expect(bySering.id == "recipe-1")
        #expect(bySering.unit == FoodServingUnit.serving.rawValue)
        #expect(bySering.servingKind == .perCount)
        #expect(abs(bySering.kcalPerUnit - 739.0 / 4) < 1e-9)
        #expect(bySering.category == .preparedDishes)
        #expect(bySering.tags == [.eggs, .animalProduct])

        let byGrams = FoodNutritionMath.recipeFood(shakshuka(cooked: 739), foods: foods)
        #expect(byGrams.servingKind == .per100g)
        #expect(abs(byGrams.kcalPerUnit - 100) < 1e-9)
        // Logging 200 g of the weighed dish = 200 kcal.
        #expect(abs(FoodNutritionMath.computeMacrosFromDisplay(byGrams, displayQuantity: 200).kcal - 200) < 1e-9)
    }
}

@Suite("Recipe builder — storage shape (L11)")
struct RecipeCodecTests {
    @Test("a recipe round-trips through its template row")
    func roundTrip() {
        let r = shakshuka(servings: 6, cooked: 900)
        let template = RecipeCodec.template(for: r)
        #expect(template.origin == .recipe)
        #expect(template.id == r.id)
        #expect(template.items.count == 5)
        #expect(template.items.allSatisfy { $0.templateId == r.id })
        let food = FoodNutritionMath.recipeFood(r, foods: foods)
        #expect(RecipeCodec.recipe(from: template, food: food) == RecipeCodec.canonical(r))
    }

    @Test("ingredients read back in order, whatever order the rows come in")
    func order() {
        var template = RecipeCodec.template(for: shakshuka())
        template.items.reverse()
        let r = RecipeCodec.recipe(from: template, food: nil)
        #expect(r?.components.map(\.foodId) == ["egg", "tom", "oil"])
        #expect(r?.components.first?.id == "recipe-1#c000")
    }

    @Test("no cooked weight → no weight row; servings row always")
    func yieldRows() {
        let template = RecipeCodec.template(for: shakshuka())
        #expect(template.items.filter { RecipeCodec.isYieldRow($0.foodId) }.map(\.foodId) == [RecipeCodec.servingsFoodId])
        #expect(RecipeCodec.recipe(from: template, food: nil)?.cookedGrams == nil)
    }

    @Test("an ordinary template is not a recipe")
    func notARecipe() {
        let t = MealTemplate(id: "x", name: "Breakfast", origin: .user)
        #expect(RecipeCodec.recipe(from: t, food: nil) == nil)
    }

    @Test("the food's name and category win over the template's copy")
    func foodNameWins() {
        let template = RecipeCodec.template(for: shakshuka())
        var food = FoodNutritionMath.recipeFood(shakshuka(), foods: foods)
        food.name = "Green shakshuka"
        food.category = .vegetables
        let r = RecipeCodec.recipe(from: template, food: food)
        #expect(r?.name == "Green shakshuka")
        #expect(r?.category == .vegetables)
    }

    @Test("duplicate gets new ids, keeps ingredients and yield")
    func duplicate() {
        var n = 0
        let copy = RecipeCodec.duplicate(shakshuka(cooked: 800), name: "Copy", id: "recipe-2", now: t,
                                         makeId: { n += 1; return "n\(n)" })
        #expect(copy.id == "recipe-2")
        #expect(copy.name == "Copy")
        #expect(copy.components.map(\.id) == ["n1", "n2", "n3"])
        #expect(copy.components.map(\.foodId) == ["egg", "tom", "oil"])
        #expect(copy.cookedGrams == 800)
    }

    @Test("recipe ids are recognised by prefix")
    func ids() {
        #expect(Recipe.isRecipeId(Recipe.makeId()))
        #expect(!Recipe.isRecipeId("render-food-1"))
    }
}
