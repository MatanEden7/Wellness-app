import Foundation
import Testing
import WellnessModels
import WellnessTestSupport
@testable import WellnessDomain

@Suite("Food usage — personal ranking")
struct FoodUsageTests {
    private let now = at(2026, 3, 10, 12)

    /// One meal on `daysAgo` (noon) holding `foods`, logged at that time.
    private func meal(_ id: String, daysAgo: Double, _ foods: [String], amount: Double = 1) -> Meal {
        let when = now.addingTimeInterval(-daysAgo * 86_400)
        return Fixture.meal(id: id, date: dateInt(2026, 3, 10), loggedAt: when,
                            items: foods.enumerated().map {
                                Fixture.mealItem(id: "\(id)-\($0.offset)", mealId: id, foodId: $0.element, amount: amount)
                            })
    }

    @Test("every log weighs 1 today and halves every 14 days")
    func decay() {
        let usage = FoodUsage.from([meal("a", daysAgo: 0, ["egg"]), meal("b", daysAgo: 14, ["rice"]),
                                    meal("c", daysAgo: 28, ["oats"])], now: now)
        #expect(abs(usage.score("egg") - 1) < 1e-9)
        #expect(abs(usage.score("rice") - 0.5) < 1e-9)
        #expect(abs(usage.score("oats") - 0.25) < 1e-9)
        #expect(usage.score("never") == 0)
    }

    @Test("frequency and recency both count: many old logs can beat one new, a few can't")
    func frequencyVersusRecency() {
        let usage = FoodUsage.from(
            [meal("t", daysAgo: 0, ["today"])]
                + (0..<3).map { meal("o\($0)", daysAgo: 28, ["fewOld"]) }      // 0.75
                + (0..<4).map { meal("m\($0)", daysAgo: 14, ["manyOld"]) },    // 2.0
            now: now)
        #expect(usage.top(3).map(\.foodId) == ["manyOld", "today", "fewOld"])
    }

    @Test("the meal's day ages a log without a logged time; a future log counts as now; quick adds are skipped")
    func agingSources() {
        let quick = Fixture.mealItem(id: "q", mealId: "q", foodId: MealItem.quickAddFoodId)
        let usage = FoodUsage.from([
            Fixture.meal(id: "d", date: dateInt(2026, 2, 24), loggedAt: nil,
                         items: [Fixture.mealItem(id: "d0", mealId: "d", foodId: "dayOnly")]),
            meal("f", daysAgo: -1, ["future"]),
            Fixture.meal(id: "q", items: [quick]),
        ], now: now)
        #expect(abs(usage.score("dayOnly") - 0.5) < 1e-9)    // 24 Feb noon = 14 days before
        #expect(usage.score("future") == 1)
        #expect(usage.scores[MealItem.quickAddFoodId] == nil)
    }

    @Test("the last amount comes from the latest log; ties in score break by id")
    func lastAmountAndTies() {
        let usage = FoodUsage.from([meal("old", daysAgo: 3, ["b"], amount: 2), meal("new", daysAgo: 1, ["b"], amount: 3),
                                    meal("x", daysAgo: 0, ["d", "c"])], now: now)
        #expect(usage.lastAmounts["b"] == 3)
        #expect(usage.top(3).map(\.foodId) == ["b", "c", "d"])
        #expect(usage.top(5, among: ["c", "b"]).map(\.foodId) == ["b", "c"])
    }
}
