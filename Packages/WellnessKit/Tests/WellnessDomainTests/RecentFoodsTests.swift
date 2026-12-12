import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessDomain

@Suite("Recent foods ranking")
struct RecentFoodsTests {
    private func meal(_ id: String, day: Int, hour: Int = 12, _ items: [(String, Double)]) -> Meal {
        Fixture.meal(
            id: id, date: dateInt(2026, 3, day), loggedAt: at(2026, 3, day, hour),
            items: items.enumerated().map {
                Fixture.mealItem(id: "\(id)\($0.offset)", mealId: id, foodId: $0.element.0, amount: $0.element.1)
            })
    }

    @Test("most frequent first; the amount is the one used most recently")
    func frequencyThenRecency() {
        let meals = [
            meal("a", day: 1, [("egg", 2), ("rice", 1.5)]),
            meal("b", day: 3, [("egg", 3)]),
            meal("c", day: 2, [("egg", 1), ("oats", 0.5)]),
        ]
        let ranked = RecentFoods.rank(meals)
        #expect(ranked.map(\.foodId) == ["egg", "oats", "rice"])
        #expect(ranked[0].count == 3)
        #expect(ranked[0].lastAmount == 3)
    }

    @Test("ties on count go to the latest log, and the limit applies")
    func tiesAndLimit() {
        let meals = [
            meal("a", day: 5, hour: 8, [("tea", 1)]),
            meal("b", day: 5, hour: 20, [("milk", 1)]),
            meal("c", day: 4, [("bread", 1)]),
        ]
        #expect(RecentFoods.rank(meals, limit: 2).map(\.foodId) == ["milk", "tea"])
        #expect(RecentFoods.rank([]).isEmpty)
    }

    @Test("quick adds are never ranked: there is no food to reopen")
    func quickAddsSkipped() {
        var m = meal("a", day: 1, [("egg", 2)])
        m.items.append(FoodNutritionMath.quickAddItem(id: "q1", mealId: "a", name: "Pizza", kcal: 600)!)
        m.items.append(FoodNutritionMath.quickAddItem(id: "q2", mealId: "a", name: nil, kcal: 100)!)
        #expect(RecentFoods.rank([m]).map(\.foodId) == ["egg"])
    }
}
