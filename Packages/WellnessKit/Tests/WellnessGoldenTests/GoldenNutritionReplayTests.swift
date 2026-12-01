import Testing
import Foundation
import WellnessCatalog
import WellnessDomain
import WellnessModels

// Replays of the corpus files that exercise the food/nutrition maths and the workout
// prescription tables: nutrition_math, portion_solver, serving_kind_parsing and
// rest_prescription. Each `…Entry(from:)` recomputes one entry from its input fields
// and keeps those fields untouched, so replay and regeneration share one definition.

private let catalogFoodsById: [String: FoodItem] = Dictionary(
    uniqueKeysWithValues: Catalog.foods.map { ($0.id, $0.toFoodItem(language: .english)) })

// Some names occur twice in the catalog; the first entry is the one the corpus used.
private let catalogFoodsByName: [String: FoodItem] = Dictionary(
    Catalog.foods.map { ($0.name, $0.toFoodItem(language: .english)) },
    uniquingKeysWith: { first, _ in first })

private func number(_ value: Any?) -> Double { (value as! NSNumber).doubleValue }

private func macrosObject(_ m: NutritionMacros) -> [String: Any] {
    ["kcal": m.kcal, "protein": m.protein, "carbs": m.carbs, "fat": m.fat]
}

private func round2(_ x: Double) -> Double { (x * 100).rounded() / 100 }

// MARK: - nutrition_math

func nutritionEntry(from input: [String: Any]) -> [String: Any] {
    let food = catalogFoodsById[input["foodId"] as! String]!
    let amount = number(input["inputAmount"])
    var out = input
    out["foodName"] = food.name
    out["unit"] = food.unit
    out["servingKind"] = food.servingKind.rawValue
    out["macroMultiplier"] = FoodNutritionMath.macroMultiplier(food.servingKind, storedQuantity: amount)
    out["displayQuantity"] = FoodNutritionMath.displayQuantity(food, storedQuantity: amount)
    out["storedQuantity"] = FoodNutritionMath.storedQuantity(food, displayQuantity: amount)
    out["displayUnitLabel"] = FoodNutritionMath.displayUnitLabel(food)
    out["macros"] = macrosObject(FoodNutritionMath.computeMacros(food, storedQuantity: amount))
    out["macrosFromDisplay"] = macrosObject(
        FoodNutritionMath.computeMacrosFromDisplay(food, displayQuantity: amount))
    out["localizedUnit_en"] = FoodNutritionMath.localizedUnit(language: .english, unit: food.unit)
    out["localizedUnit_he"] = FoodNutritionMath.localizedUnit(language: .hebrew, unit: food.unit)
    return out
}

// MARK: - portion_solver

func portionEntry(from input: [String: Any]) -> [String: Any] {
    let targets = input["targets"] as! [String: Any]
    let portions = MealPortionSolver.solve(
        protein: catalogFoodsByName[input["protein"] as! String]!,
        carb: catalogFoodsByName[input["carb"] as! String]!,
        fat: catalogFoodsByName[input["fat"] as! String]!,
        veg: catalogFoodsByName[input["veg"] as! String]!,
        kcalTarget: number(targets["kcal"]), proteinTarget: number(targets["protein"]),
        carbsTarget: number(targets["carbs"]), fatTarget: number(targets["fat"]))
    let totals = MacroTotals(of: portions)
    var out = input
    out["portions"] = portions.map { p -> [String: Any] in
        [
            "foodId": p.food.id, "foodName": p.food.name, "amount": p.amount,
            "role": p.role == .carb ? "carb" : "other",
            "kcal": round2(p.kcal), "protein": round2(p.protein),
            "carbs": round2(p.carbs), "fat": round2(p.fat),
        ]
    }
    out["totals"] = [
        "kcal": round2(totals.kcal), "protein": round2(totals.protein),
        "carbs": round2(totals.carbs), "fat": round2(totals.fat),
    ]
    return out
}

// MARK: - serving_kind_parsing

func servingKindEntry(from input: [String: Any]) -> [String: Any] {
    let unit = input["unit"] as! String
    let kind = FoodServingKindParser.fromLegacyUnit(unit)
    let catalogUnit = FoodServingUnit.forKind(kind, legacy: unit).rawValue
    var out = input
    out["servingKind"] = kind.rawValue
    out["catalogUnitForKind"] = catalogUnit
    out["normalized"] = catalogUnit
    return out
}

// MARK: - rest_prescription

func restEntry(from input: [String: Any]) -> [String: Any] {
    var out = input
    switch input["type"] as! String {
    case "restSecondsForReps":
        let seconds = restSecondsForReps((input["reps"] as! NSNumber).intValue)
        out["seconds"] = seconds
        out["formatted"] = formatRest(seconds)
    case "resolveRestSeconds":
        out["resolved"] = resolveRestSeconds(
            explicitSeconds: (input["explicitSeconds"] as? NSNumber)?.intValue,
            reps: (input["reps"] as? NSNumber)?.intValue,
            globalDefaultSeconds: (input["globalDefaultSeconds"] as! NSNumber).intValue)
    case "schemeFor":
        let scheme = WorkoutProgramming.schemeFor(input["goal"] as! String)
        out["sets"] = scheme.sets
        out["reps"] = scheme.reps
        out["compoundRestMs"] = scheme.compoundRestSeconds * 1000
        out["isolationRestMs"] = scheme.isolationRestSeconds * 1000
        out["repsInReserve"] = scheme.repsInReserve
        out["exerciseBudget"] = WorkoutProgramming.exerciseBudget(scheme)
    case "startingWeight":
        let kg = WorkoutProgramming.startingWeightKg(
            loadClass: LoadClass(rawValue: input["loadClass"] as! String)!,
            unit: input["unit"] as! String, bodyweightKg: number(input["bodyweightKg"]),
            sex: input["sex"] as! String, experience: input["experience"] as! String,
            ageYears: (input["ageYears"] as! NSNumber).intValue,
            reps: (input["reps"] as! NSNumber).intValue)
        out["weightKg"] = kg.map { $0 as Any } ?? NSNull()
    case let other:
        preconditionFailure("unknown rest_prescription type \(other)")
    }
    return out
}

// MARK: - Replays

@Suite("Golden corpus — nutrition and prescription tables")
struct GoldenNutritionReplayTests {

    @Test func goldenNutritionMathReplays() throws {
        // One test over all 3,525 entries: parameterizing would print 3,525 cases.
        let golden = try loadGolden("nutrition_math")
        #expect(golden.count == 3525)
        let bad = try divergences(golden, label: { "food \($0["foodId"]!) x \($0["inputAmount"]!)" }) {
            nutritionEntry(from: $0)
        }
        #expect(bad.isEmpty, "nutrition_math: \(bad.count) of \(golden.count) diverged, e.g. \(bad.prefix(3))")
    }

    @Test func goldenPortionSolverReplays() throws {
        let golden = try loadGolden("portion_solver")
        #expect(golden.count == 64)
        let bad = try divergences(golden, label: {
            "\($0["protein"]!)/\($0["carb"]!) \($0["targets"]!)"
        }) { portionEntry(from: $0) }
        #expect(bad.isEmpty, "portion_solver: \(bad.count) of \(golden.count) diverged, e.g. \(bad.prefix(3))")
    }

    @Test func goldenServingKindParsingReplays() throws {
        let golden = try loadGolden("serving_kind_parsing")
        #expect(golden.count == 15)
        let bad = try divergences(golden, label: { "unit \($0["unit"]!)" }) { servingKindEntry(from: $0) }
        #expect(bad.isEmpty, "serving_kind_parsing: \(bad.count) of \(golden.count) diverged, e.g. \(bad.prefix(3))")
    }

    @Test func goldenRestPrescriptionReplays() throws {
        let golden = try loadGolden("rest_prescription")
        #expect(golden.count == 110)
        let bad = try divergences(golden, label: { "\($0["type"]!) \($0)" }) { restEntry(from: $0) }
        #expect(bad.isEmpty, "rest_prescription: \(bad.count) of \(golden.count) diverged, e.g. \(bad.prefix(3))")
    }
}
