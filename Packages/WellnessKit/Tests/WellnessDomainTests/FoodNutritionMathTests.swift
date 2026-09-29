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
