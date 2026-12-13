import Testing
import Foundation
import WellnessModels
@testable import WellnessDomain

@Suite("Nutrition label parser (Q5)")
struct NutritionLabelParserTests {
    @Test("a typical Israeli table: per-100 g column first, serving column ignored")
    func israeliTable() {
        let lines = [
            "ערכים תזונתיים ל-100 גרם",
            "ל-100 גרם  למנה (30 גרם)",
            "אנרגיה (קלוריות) 389 117",
            "חלבונים (גרם) 12.5 3.8",
            "פחמימות (גרם) 66 19.8",
            "מתוכן סוכרים (גרם) 21 6.3",
            "שומנים (גרם) 8,2 2.5",
            "מתוכם חומצות שומן רוויות (גרם) 1.4 0.4",
            "חומצות שומן טרנס (גרם) 0 0",
            "כולסטרול (מ\"ג) 0 0",
            "נתרן (מ\"ג) 230 69",
        ]
        let r = NutritionLabelParser.parse(lines: lines)
        #expect(r == NutritionLabelReading(kcal: 389, protein: 12.5, carbs: 66, fat: 8.2))
        #expect(r.foundCount == 4)
    }

    @Test("energy with both kJ and kcal takes the kcal figure")
    func kjAndKcal() {
        #expect(NutritionLabelParser.parse(lines: ["ערך אנרגטי 1046 קילוג׳ול / 250 קק״ל"]).kcal == 250)
        #expect(NutritionLabelParser.parse(lines: ["Energy 1046 kJ / 250 kcal"]).kcal == 250)
        #expect(NutritionLabelParser.parse(lines: ["Energy 250 kcal (1046 kJ)"]).kcal == 250)
    }

    @Test("a lone kJ figure is converted to kcal")
    func kjOnly() throws {
        let kcal = try #require(NutritionLabelParser.parse(lines: ["Energy (kJ) 1046"]).kcal)
        #expect(abs(kcal - 250) < 0.1)
    }

    @Test("an English label, with daily-value percentages skipped")
    func englishLabel() {
        let lines = [
            "Nutrition facts per 100g",
            "Energy 1569 kJ / 375 kcal",
            "Fat 17 g 24%",
            "of which saturates 4.1 g",
            "Carbohydrate 46 g 18%",
            "of which sugars 31 g",
            "Protein 6.4 g",
            "Salt 0.3 g",
        ]
        #expect(NutritionLabelParser.parse(lines: lines)
                == NutritionLabelReading(kcal: 375, protein: 6.4, carbs: 46, fat: 17))
    }

    @Test("a number column read as its own line under the label")
    func splitColumns() {
        let lines = ["חלבונים (גרם)", "3.4", "פחמימות (גרם)", "4.7", "שומנים (גרם)", "3"]
        let r = NutritionLabelParser.parse(lines: lines)
        #expect(r.protein == 3.4 && r.carbs == 4.7 && r.fat == 3)
        #expect(r.kcal == nil)
    }

    @Test("per 100 ml is noticed (a drink)")
    func per100ml() {
        let r = NutritionLabelParser.parse(lines: ["ערכים תזונתיים ל-100 מ״ל", "אנרגיה (קלוריות) 42"])
        #expect(r.isPer100ml)
        #expect(r.kcal == 42)
    }

    @Test("implausible values are dropped for the user to fill in")
    func implausible() {
        let r = NutritionLabelParser.parse(lines: ["אנרגיה (קלוריות) 4500", "חלבונים (גרם) 250", "שומנים (גרם) 12"])
        #expect(r.kcal == nil && r.protein == nil && r.fat == 12)
    }

    @Test("text with no table reads nothing")
    func nothing() {
        #expect(NutritionLabelParser.parse(lines: ["במבה", "אסם", "משקל נטו 80 גרם"]).isEmpty)
        #expect(NutritionLabelParser.parse(lines: []).isEmpty)
    }

    @Test("the label food is per 100 g with 0 for what wasn't read")
    func labelFood() {
        let food = FoodNutritionMath.labelFood(
            NutritionLabelReading(kcal: 120, protein: 5), id: "x", name: "", brand: nil,
            barcode: "7290000000001", now: Date(timeIntervalSince1970: 0))
        #expect(food.unit == FoodServingUnit.per100g.rawValue)
        #expect(food.kcalPerUnit == 120 && food.proteinPerUnit == 5 && food.carbsPerUnit == 0 && food.fatPerUnit == 0)
        #expect(food.barcode == "7290000000001")
    }
}
