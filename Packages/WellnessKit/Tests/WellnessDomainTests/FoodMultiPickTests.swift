import Foundation
import Testing
import WellnessModels
import WellnessTestSupport
@testable import WellnessDomain

@Suite("Quick multi-add — selection")
struct FoodMultiPickTests {
    private let rice = Fixture.food(id: "rice", name: "אורז", unit: "100g", kcal: 130, protein: 3, carbs: 28, fat: 0.5)
    private let egg = Fixture.food(id: "egg", name: "Egg", unit: "piece", kcal: 70, protein: 6, carbs: 0.5, fat: 5)
    private let milk = Fixture.food(id: "milk", name: "חלב", unit: "ml", kcal: 0.6, protein: 0.033, carbs: 0.048, fat: 0.03)

    @Test("toggling picks in order and un-picks; amounts stay per food")
    func toggle() {
        var picks = FoodMultiPick()
        picks.toggle(rice, amount: 150)
        picks.toggle(egg, amount: 2)
        picks.toggle(milk, amount: 200)
        #expect(picks.entries.map(\.id) == ["rice", "egg", "milk"])
        picks.toggle(egg, amount: 9)                    // un-pick: the amount is ignored
        #expect(picks.entries.map(\.id) == ["rice", "milk"])
        #expect(picks.contains("rice") && !picks.contains("egg"))
        picks.setAmount(180, for: "rice")
        picks.setAmount(5, for: "nope")                 // not picked: nothing changes
        #expect(picks.entries.first?.amount == 180)
        picks.remove("milk")
        #expect(picks.count == 1)
    }

    @Test("adding needs a pick and every portion above zero")
    func canAdd() {
        var picks = FoodMultiPick()
        #expect(!picks.canAdd)
        picks.toggle(rice, amount: 100)
        #expect(picks.canAdd)
        for bad in [0, -5, .nan, .infinity] as [Double] {
            picks.setAmount(bad, for: "rice")
            #expect(!picks.canAdd, "\(bad)")
        }
    }

    @Test("meal items: stored quantities and macros through FoodNutritionMath, in pick order")
    func mealItems() {
        var picks = FoodMultiPick()
        picks.toggle(rice, amount: 150)                 // 150 g of a per-100 g food → 1.5
        picks.toggle(egg, amount: 2)
        var n = 0
        let items = picks.mealItems(mealId: "m1") { n += 1; return "i\(n)" }
        #expect(items.map(\.id) == ["i1", "i2"])
        #expect(items.map(\.foodId) == ["rice", "egg"])
        #expect(items.allSatisfy { $0.mealId == "m1" })
        #expect(items[0].amount == FoodNutritionMath.storedQuantity(rice, displayQuantity: 150))
        #expect(items[0].kcal == FoodNutritionMath.computeMacros(rice, storedQuantity: items[0].amount).kcal)
        #expect(abs(items[0].kcal - 195) < 1e-9)
        #expect(abs(items[1].kcal - 140) < 1e-9)
        let t = picks.totals
        #expect(abs(t.kcal - 335) < 1e-9)
        #expect(abs(t.protein - 16.5) < 1e-9)
    }

    @Test("the starting portion: last used, else the picker's default, else the unit's default")
    func startingAmount() {
        // Last stored quantity 1.8 of a per-100 g food = 180 g.
        #expect(FoodMultiPick.startingAmount(for: rice, lastStored: 1.8, fallback: 120) == 180)
        #expect(FoodMultiPick.startingAmount(for: rice, lastStored: nil, fallback: 120) == 120)
        #expect(FoodMultiPick.startingAmount(for: rice, lastStored: 0, fallback: nil) == 100)
        #expect(FoodMultiPick.startingAmount(for: milk, lastStored: nil) == 250)
        #expect(FoodMultiPick.startingAmount(for: egg, lastStored: 3) == 3)
    }
}
