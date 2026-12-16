import Foundation
import Testing
import WellnessModels
import WellnessTestSupport
@testable import WellnessDomain

@Suite("Custom food entry — kcal check and per-serving values")
struct FoodEntryMathTests {
    @Test("macro calories are 4·P + 4·C + 9·F")
    func macroKcal() {
        #expect(FoodNutritionMath.macroKcal(protein: 10, carbs: 20, fat: 5) == 165)
    }

    @Test("within 15 % no warning; past it, the macros' calories")
    func mismatch() {
        // 4·10 + 4·20 + 9·5 = 165
        #expect(FoodNutritionMath.kcalMismatch(kcal: 165, protein: 10, carbs: 20, fat: 5) == nil)
        #expect(FoodNutritionMath.kcalMismatch(kcal: 189, protein: 10, carbs: 20, fat: 5) == nil)     // +14.5 %
        #expect(FoodNutritionMath.kcalMismatch(kcal: 141, protein: 10, carbs: 20, fat: 5) == nil)     // −14.5 %
        #expect(FoodNutritionMath.kcalMismatch(kcal: 190, protein: 10, carbs: 20, fat: 5) == 165)     // +15.2 %
        #expect(FoodNutritionMath.kcalMismatch(kcal: 140, protein: 10, carbs: 20, fat: 5) == 165)     // −15.2 %
        #expect(FoodNutritionMath.kcalMismatch(kcal: 1650, protein: 10, carbs: 20, fat: 5) == 165)    // a typo
    }

    @Test("nothing to compare yet: no macros, or bad numbers")
    func nothingToCompare() {
        #expect(FoodNutritionMath.kcalMismatch(kcal: 250, protein: 0, carbs: 0, fat: 0) == nil)
        #expect(FoodNutritionMath.kcalMismatch(kcal: 0, protein: 0, carbs: 0, fat: 0) == nil)
        #expect(FoodNutritionMath.kcalMismatch(kcal: .nan, protein: 1, carbs: 1, fat: 1) == nil)
        #expect(FoodNutritionMath.kcalMismatch(kcal: 0, protein: 10, carbs: 0, fat: 0) == 40)        // macros, no kcal
    }

    @Test("the check is the same per 100 g, per gram and per serving (scale-free)")
    func scaleFree() {
        #expect(FoodNutritionMath.kcalMismatch(kcal: 0.6, protein: 0.033, carbs: 0.048, fat: 0.03) == nil)
        #expect(FoodNutritionMath.kcalMismatch(kcal: 60, protein: 3.3, carbs: 4.8, fat: 3) == nil)
    }

    @Test("per-serving label values convert to per 100 g and back")
    func perServing() {
        #expect(FoodNutritionMath.per100g(fromServing: 150, servingGrams: 30) == 500)
        #expect(FoodNutritionMath.perServing(fromPer100g: 500, servingGrams: 30) == 150)
        #expect(FoodNutritionMath.per100g(fromServing: 150, servingGrams: 0) == nil)
        #expect(FoodNutritionMath.per100g(fromServing: 150, servingGrams: -5) == nil)
        #expect(FoodNutritionMath.perServing(fromPer100g: 500, servingGrams: .infinity) == nil)
    }
}

@Suite("Custom food entry — similar foods already saved")
struct FoodDuplicatesTests {
    private func food(_ id: String, _ name: String, brand: String? = nil, starter: Bool = false) -> FoodItem {
        var f = Fixture.food(id: id, name: name, brand: brand)
        f.isStarter = starter
        return f
    }

    @Test("the same name, spelling and spacing aside, is a duplicate")
    func sameName() {
        let foods = [food("a", "חלב סויה"), food("b", "Greek Yogurt"), food("c", "עגבנייה")]
        #expect(FoodDuplicates.similar(toName: "חלבסויה", brand: nil, in: foods).map(\.id) == ["a"])
        #expect(FoodDuplicates.similar(toName: "  greek  yogurt ", brand: nil, in: foods).map(\.id) == ["b"])
        #expect(FoodDuplicates.similar(toName: "עגבניה", brand: nil, in: foods).map(\.id) == ["c"])
    }

    @Test("one letter off counts from 4 letters; shorter names must match exactly")
    func oneTypo() {
        let foods = [food("a", "חומוס"), food("b", "תה"), food("c", "Banana")]
        #expect(FoodDuplicates.similar(toName: "חומס", brand: nil, in: foods).map(\.id) == ["a"])      // a letter missing
        #expect(FoodDuplicates.similar(toName: "Bananas", brand: nil, in: foods).map(\.id) == ["c"])   // one extra
        #expect(FoodDuplicates.similar(toName: "Banena", brand: nil, in: foods).map(\.id) == ["c"])    // one swapped
        #expect(FoodDuplicates.similar(toName: "תו", brand: nil, in: foods).isEmpty)
        #expect(FoodDuplicates.similar(toName: "Bonono", brand: nil, in: foods).isEmpty)                // two off
        #expect(FoodDuplicates.similar(toName: "", brand: nil, in: foods).isEmpty)
    }

    @Test("two different brands are two products; no brand on either side still matches")
    func brands() {
        let foods = [food("a", "חומוס", brand: "צבר"), food("b", "חומוס", brand: "אחלה"), food("c", "חומוס")]
        #expect(Set(FoodDuplicates.similar(toName: "חומוס", brand: "צבר", in: foods).map(\.id)) == ["a", "c"])
        #expect(Set(FoodDuplicates.similar(toName: "חומוס", brand: nil, in: foods).map(\.id)) == ["a", "b", "c"])
    }

    @Test("same name first, then the user's own foods, at most three; the food itself left out")
    func ordering() {
        let foods = [food("s", "Bread", starter: true), food("u1", "Breaf"), food("u2", "Bread"),
                     food("s2", "Bread", starter: true), food("u3", "Breads")]
        let found = FoodDuplicates.similar(toName: "Bread", brand: nil, in: foods, excluding: "s2")
        #expect(found.map(\.id) == ["u2", "s", "u3"])               // then user foods by name
    }
}
