import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessDomain

@Suite("MealPortionSolver")
struct MealPortionSolverTests {
    @Test func producePortionIsCountedAgainstTheTarget() {
        let chicken = food("1", "Chicken", unit: "100g", kcal: 165, p: 31, c: 0, f: 3.6)
        let rice = food("2", "Rice", unit: "100g", kcal: 130, p: 2.7, c: 28, f: 0.3)
        let banana = food("3", "Banana", unit: "piece", kcal: 105, p: 1.3, c: 27, f: 0.4)
        let target = 600.0
        let without = MealPortionSolver.solve(
            protein: chicken, carb: rice, kcalTarget: target, proteinTarget: 40, carbsTarget: 70, fatTarget: 15
        )
        let with = MealPortionSolver.solve(
            protein: chicken, carb: rice, veg: banana, kcalTarget: target, proteinTarget: 40, carbsTarget: 70, fatTarget: 15
        )
        let kcalWithout = MacroTotals(of: without).kcal
        let kcalWith = MacroTotals(of: with).kcal
        #expect(with.contains { $0.food.id == "3" })
        // The banana shrinks the solved portions rather than stacking on top of them.
        #expect(kcalWith < kcalWithout + banana.kcalPerUnit * 0.75)
        #expect(abs(kcalWith - target) <= abs(kcalWithout + 105 - target))
    }

    @Test func zeroTargetsNeverProduceNaN() {
        let chicken = food("1", "Chicken", unit: "100g", kcal: 165, p: 31, c: 0, f: 3.6)
        let rice = food("2", "Rice", unit: "100g", kcal: 130, p: 2.7, c: 28, f: 0.3)
        let out = MealPortionSolver.solve(
            protein: chicken, carb: rice, kcalTarget: 0, proteinTarget: 0, carbsTarget: 0, fatTarget: 0
        )
        #expect(!out.isEmpty)
        for p in out { #expect(p.amount.isFinite && p.amount > 0) }
    }

    @Test func portionsStayWithinUnitBounds() {
        let egg = food("1", "Eggs", unit: "piece", kcal: 70, p: 6, c: 0.5, f: 5)
        let out = MealPortionSolver.solve(protein: egg, kcalTarget: 5000, proteinTarget: 400, carbsTarget: 10, fatTarget: 10)
        #expect(out.first!.amount <= 4)
        #expect(out.first!.amount >= 1)
    }
}
