import Testing
import Foundation
import WellnessModels
@testable import WellnessDomain

private func food(unit: String, kcal: Double = 100) -> FoodItem {
    FoodItem(id: "f", name: "F", unit: unit, kcalPerUnit: kcal,
             proteinPerUnit: 1, carbsPerUnit: 1, fatPerUnit: 1)
}

@Test("formatAmountLine never traps on infinite, NaN or huge amounts (DOM-9)")
func formatAmountLineIsTotal() {
    let f = food(unit: "g")
    #expect(FoodNutritionMath.formatAmountLine(f, storedQuantity: .infinity) == "0 g")
    #expect(FoodNutritionMath.formatAmountLine(f, storedQuantity: -.infinity) == "0 g")
    #expect(FoodNutritionMath.formatAmountLine(f, storedQuantity: .nan) == "0 g")
    // "1e309" parses to +inf; 1e20 is finite but beyond Int.
    #expect(FoodNutritionMath.formatAmountLine(f, storedQuantity: Double("1e309") ?? 0) == "0 g")
    #expect(FoodNutritionMath.formatAmountLine(f, storedQuantity: 1e20).hasSuffix(" g"))
}

@Test("formatAmountLine keeps normal output")
func formatAmountLineNormal() {
    #expect(FoodNutritionMath.formatAmountLine(food(unit: "g"), storedQuantity: 150) == "150 g")
    #expect(FoodNutritionMath.formatAmountLine(food(unit: "g"), storedQuantity: 12.5) == "12.5 g")
    #expect(FoodNutritionMath.formatAmountLine(food(unit: "100g"), storedQuantity: 1.5) == "150 g")
    // From 20 g up a weighed amount is whole grams.
    #expect(FoodNutritionMath.formatAmountLine(food(unit: "g"), storedQuantity: 750.1) == "750 g")
    #expect(FoodNutritionMath.formatAmountLine(food(unit: "g"), storedQuantity: 138.8) == "139 g")
}

@Test("unit tokens are localized when a language is given (UI-4)")
func formatAmountLineLocalized() {
    #expect(FoodNutritionMath.formatAmountLine(food(unit: "g"), storedQuantity: 150, language: .hebrew) == "150 ג")
    #expect(FoodNutritionMath.formatAmountLine(food(unit: "ml"), storedQuantity: 250, language: .hebrew) == "250 מ״ל")
    #expect(FoodNutritionMath.formatAmountLine(food(unit: "ml"), storedQuantity: 250) == "250 ml")
}

@Test("roundedInt rounds instead of truncating and is total (UI-3, UI-9)")
func roundedIntBehaviour() {
    #expect(FoodNutritionMath.roundedInt(0.6) == 1)          // a per-ml food was shown as 0
    #expect(FoodNutritionMath.roundedInt(0.4) == 0)
    #expect(FoodNutritionMath.roundedInt(199.5) == 200)
    #expect(FoodNutritionMath.roundedInt(.nan) == 0)
    #expect(FoodNutritionMath.roundedInt(.infinity) == 0)
}

@Test("a per-ml food's reference amount shows real numbers")
func perMlReference() {
    let milk = food(unit: "ml", kcal: 0.42)
    let per100 = FoodNutritionMath.computeMacros(milk, storedQuantity: 100)
    #expect(FoodNutritionMath.roundedInt(per100.kcal) == 42)
}

// MARK: - UI-9: totals equal the sum of the displayed rows

@Suite("Displayed totals")
struct DisplayedTotalsTests {
    private func meal(_ id: String, _ kcals: [Double]) -> Meal {
        Meal(id: id, date: 20260930, name: id,
             items: kcals.enumerated().map {
                 MealItem(id: "\(id)\($0.offset)", mealId: id, foodId: "f", amount: 1,
                          kcal: $0.element, protein: $0.element / 10, carbs: $0.element / 5, fat: $0.element / 20)
             })
    }

    @Test("a meal total is the sum of its rounded item rows, not the rounded sum")
    func mealTotalIsSumOfRows() {
        let m = meal("m", [100.4, 100.4, 100.4])           // rows show 100 + 100 + 100
        let rows = m.items.map { DisplayedMacros($0).kcal }
        #expect(rows == [100, 100, 100])
        #expect(DisplayedMacros(m).kcal == 300)             // the naive rounding of 301.2 would show 301
        #expect(FoodNutritionMath.roundedInt(m.totalKcal) == 301)
    }

    @Test("a day total is the sum of its rounded meal rows, for every macro")
    func dayTotalIsSumOfMealRows() {
        let meals = [meal("a", [150.5, 149.5]), meal("b", [90.4, 90.4]), meal("c", [33.4, 33.4, 33.4])]
        let mealRows = meals.map { DisplayedMacros($0) }
        let day = DisplayedMacros(meals: meals)
        #expect(day.kcal == mealRows.map(\.kcal).reduce(0, +))
        #expect(day.protein == mealRows.map(\.protein).reduce(0, +))
        #expect(day.carbs == mealRows.map(\.carbs).reduce(0, +))
        #expect(day.fat == mealRows.map(\.fat).reduce(0, +))
        #expect(day.kcal != FoodNutritionMath.roundedInt(meals.reduce(0) { $0 + $1.totalKcal }))   // the old, mismatching way
    }

    @Test("non-finite input never traps and an empty day is zero")
    func edgeCases() {
        #expect(DisplayedMacros(meals: []) == .zero)
        #expect(DisplayedMacros(NutritionMacros(kcal: .nan, protein: .infinity, carbs: 0, fat: 0)) == .zero)
    }
}

@Test("a Hebrew unit with no translation is shown as it is, bare or after a number",
      arguments: ["bunch", "2 bunch", "30g shake", "", "ml2"])
func hebrewUnitWithoutTranslationIsUnchanged(unit: String) {
    #expect(FoodNutritionMath.localizedUnit(language: .hebrew, unit: unit) == unit)
}

@Test("English units are never rewritten", arguments: ["g", "slice", "100g", "bunch"])
func englishUnitsAreUnchanged(unit: String) {
    #expect(FoodNutritionMath.localizedUnit(language: .english, unit: unit) == unit)
}
