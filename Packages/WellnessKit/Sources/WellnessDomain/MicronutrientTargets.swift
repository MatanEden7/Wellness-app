import Foundation
import WellnessModels

/// Daily vitamin and mineral goals from the profile's age and sex.
///
/// Values are the US/Canada Dietary Reference Intakes: the RDA where one exists,
/// otherwise the Adequate Intake (vitamin K, potassium). Upper limits are the
/// Tolerable Upper Intake Level, listed only where it applies to intake from food
/// (vitamin E, folate and magnesium limits apply to supplements only). Sodium's
/// goal is a ceiling: the Chronic Disease Risk Reduction intake.
///
/// These are population reference values, not a prescription: pregnancy,
/// breastfeeding and medical conditions change them.
public enum MicronutrientTargets {
    private enum Age { case child, teen, youngAdult, adult, older, senior }

    private static func group(_ ageYears: Int) -> Age {
        switch ageYears {
        case ..<14: .child        // 9–13 (the app's minimum age is 13)
        case 14...18: .teen
        case 19...30: .youngAdult
        case 31...50: .adult
        case 51...70: .older
        default: .senior
        }
    }

    public static func targets(ageYears: Int, sex: String) -> [Micronutrient: MicronutrientTarget] {
        let male = targets(group(ageYears), male: true)
        let female = targets(group(ageYears), male: false)
        switch sex {
        case "male": return male
        case "female": return female
        default:
            // Unknown or "other": the higher recommendation covers both, and the
            // lower upper limit is the safer one.
            return male.merging(female) { m, f in
                MicronutrientTarget(
                    daily: m.isCeiling ? min(m.daily, f.daily) : max(m.daily, f.daily),
                    upperLimit: [m.upperLimit, f.upperLimit].compactMap { $0 }.min(),
                    isCeiling: m.isCeiling,
                    idealCeiling: [m.idealCeiling, f.idealCeiling].compactMap { $0 }.min()
                )
            }
        }
    }

    private static func targets(_ age: Age, male: Bool) -> [Micronutrient: MicronutrientTarget] {
        func pick(_ m: Double, _ f: Double) -> Double { male ? m : f }
        let child = age == .child, teen = age == .teen
        let over50 = age == .older || age == .senior

        var t: [Micronutrient: MicronutrientTarget] = [:]
        t[.vitaminA] = .init(daily: child ? 600 : pick(900, 700), upperLimit: child ? 1700 : teen ? 2800 : 3000)
        t[.vitaminC] = .init(daily: child ? 45 : teen ? pick(75, 65) : pick(90, 75),
                             upperLimit: child ? 1200 : teen ? 1800 : 2000)
        t[.vitaminD] = .init(daily: age == .senior ? 20 : 15, upperLimit: 100)
        t[.vitaminE] = .init(daily: child ? 11 : 15)
        t[.vitaminK] = .init(daily: child ? 60 : teen ? 75 : pick(120, 90))
        t[.vitaminB6] = .init(daily: child ? 1.0 : teen ? pick(1.3, 1.2) : over50 ? pick(1.7, 1.5) : 1.3,
                              upperLimit: child ? 60 : teen ? 80 : 100)
        t[.vitaminB12] = .init(daily: child ? 1.8 : 2.4)
        t[.folate] = .init(daily: child ? 300 : 400)
        t[.calcium] = .init(
            daily: (child || teen) ? 1300 : age == .older ? pick(1000, 1200) : age == .senior ? 1200 : 1000,
            upperLimit: (child || teen) ? 3000 : over50 ? 2000 : 2500
        )
        t[.iron] = .init(daily: child ? 8 : teen ? pick(11, 15) : over50 ? 8 : pick(8, 18),
                         upperLimit: child ? 40 : 45)
        t[.magnesium] = .init(daily: child ? 240 : teen ? pick(410, 360)
                              : age == .youngAdult ? pick(400, 310) : pick(420, 320))
        t[.zinc] = .init(daily: child ? 8 : teen ? pick(11, 9) : pick(11, 8),
                         upperLimit: child ? 23 : teen ? 34 : 40)
        t[.potassium] = .init(daily: child ? pick(2500, 2300) : teen ? pick(3000, 2300) : pick(3400, 2600))
        t[.sodium] = .init(daily: child ? 1800 : 2300, isCeiling: true, idealCeiling: child ? 1200 : 1500)
        return t
    }
}

// MARK: - Intake report

public enum MicronutrientStatus: Sendable {
    /// Under 80% of the daily goal.
    case low
    /// 80% up to the goal: close, not quite there. (Sodium: under the ceiling.)
    case onTrack
    /// The tight band: the full goal met without a large excess — 100% to 150%.
    /// (Sodium: at or under the ideal level.)
    case perfect
    /// More than 150% of the goal but under any upper limit: more than needed, and
    /// harmless from food.
    case aboveNeed
    /// Above the safe upper limit (or above the ceiling, for sodium).
    case overLimit
}

public struct MicronutrientRow: Equatable, Sendable, Identifiable {
    public var id: Micronutrient { nutrient }
    public let nutrient: Micronutrient
    /// Average per day over the period.
    public let amount: Double
    public let target: MicronutrientTarget
    /// The part of `amount` that counts toward the upper limit. Equal to `amount`
    /// except for vitamin A, where only preformed retinol counts.
    public let amountTowardLimit: Double
    public let status: MicronutrientStatus

    /// Share of the daily goal, uncapped.
    public var fraction: Double { target.daily > 0 ? amount / target.daily : 0 }
}

public struct MicronutrientReport: Equatable, Sendable {
    public let rows: [MicronutrientRow]
    /// Calories from foods that have vitamin data vs. all logged calories. Custom
    /// foods have none, so a low coverage means the totals under-count.
    public let coveredKcal: Double
    public let totalKcal: Double
    /// Calories from foods whose values are USDA reference data (the rest of the
    /// covered calories rest on estimates).
    public let referenceKcal: Double
    public let days: Int
    /// Logged items with no vitamin data behind them: quick adds and foods you
    /// added yourself. The report can say "N items have no vitamin data".
    public var itemsWithoutData = 0
    /// How many of `itemsWithoutData` are quick adds.
    public var quickAddItems = 0

    /// Share of the covered calories backed by USDA reference data.
    public var referenceShare: Double { coveredKcal > 0 ? referenceKcal / coveredKcal : 0 }

    public var coverage: Double { totalKcal > 0 ? coveredKcal / totalKcal : 1 }
    public var low: [MicronutrientRow] { rows.filter { $0.status == .low } }
    public var over: [MicronutrientRow] { rows.filter { $0.status == .overLimit } }
    public var perfect: [MicronutrientRow] { rows.filter { $0.status == .perfect } }
    public var aboveNeed: [MicronutrientRow] { rows.filter { $0.status == .aboveNeed } }
    public var isEmpty: Bool { totalKcal <= 0 }
    /// Meals were logged, but none of the foods has vitamin data (all custom foods,
    /// or the data file is unavailable). The rows would all read "low" and mean nothing.
    public var hasNoData: Bool { totalKcal > 0 && coveredKcal <= 0 }
}

public enum MicronutrientIntake {
    public static let lowThreshold = 0.8
    /// Upper edge of the "perfect" band, as a share of the daily goal.
    public static let perfectUpperBound = 1.5

    /// `amountTowardLimit` defaults to `amount`; pass the preformed part for vitamin A.
    public static func status(
        amount: Double, target: MicronutrientTarget, amountTowardLimit: Double? = nil
    ) -> MicronutrientStatus {
        if target.isCeiling {
            if amount > target.daily { return .overLimit }
            if let ideal = target.idealCeiling, amount <= ideal { return .perfect }
            return .onTrack
        }
        if let limit = target.upperLimit, (amountTowardLimit ?? amount) > limit { return .overLimit }
        let share = target.daily > 0 ? amount / target.daily : 0
        if share < lowThreshold { return .low }
        if share < 1 { return .onTrack }
        return share <= perfectUpperBound ? .perfect : .aboveNeed
    }

    /// `items` are the logged meal items of the period; `days` is how many days they
    /// span (the report is a per-day average).
    public static func report(
        items: [MealItem],
        days: Int,
        targets: [Micronutrient: MicronutrientTarget],
        data: (String) -> FoodMicronutrients?
    ) -> MicronutrientReport {
        let dayCount = max(days, 1)
        var totals: [Micronutrient: Double] = [:]
        var retinol = 0.0
        var covered = 0.0, total = 0.0, reference = 0.0
        var withoutData = 0, quickAdds = 0
        for item in items {
            total += item.kcal
            if item.isQuickAdd { quickAdds += 1 }
            guard !item.isQuickAdd, let food = data(item.foodId) else { withoutData += 1; continue }
            covered += item.kcal
            if food.isReferenceData { reference += item.kcal }
            retinol += food.retinol(forKcal: item.kcal)
            for nutrient in Micronutrient.allCases {
                totals[nutrient, default: 0] += food.amount(of: nutrient, forKcal: item.kcal)
            }
        }
        let rows = Micronutrient.allCases.compactMap { nutrient -> MicronutrientRow? in
            guard let target = targets[nutrient] else { return nil }
            let amount = (totals[nutrient] ?? 0) / Double(dayCount)
            let towardLimit = nutrient == .vitaminA ? retinol / Double(dayCount) : amount
            return MicronutrientRow(
                nutrient: nutrient, amount: amount, target: target, amountTowardLimit: towardLimit,
                status: status(amount: amount, target: target, amountTowardLimit: towardLimit))
        }
        return MicronutrientReport(rows: rows, coveredKcal: covered, totalKcal: total,
                                   referenceKcal: reference, days: dayCount,
                                   itemsWithoutData: withoutData, quickAddItems: quickAdds)
    }

    /// Foods richest in `nutrient` per calorie — the practical "eat more of this"
    /// answer. Drinks, oils, sweets, fast food, supplements and condiments are left
    /// out: nobody fixes a potassium gap with black coffee or an iron gap with zhug.
    public static func topSources(
        of nutrient: Micronutrient,
        among foods: [FoodItem],
        limit: Int = 3,
        data: (String) -> FoodMicronutrients?
    ) -> [FoodItem] {
        let excluded: Set<FoodCategory> = [.beverages, .fatsAndOils, .snacksAndSweets, .fastFood, .supplements, .condiments]
        let scored = foods.compactMap { food -> (FoodItem, Double)? in
            guard !excluded.contains(food.category), let micro = data(food.id),
                  micro.kcalPer100 >= 10, let per100 = micro.per100[nutrient], per100 > 0 else { return nil }
            return (food, per100 / micro.kcalPer100)
        }
        return scored.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0.id < $1.0.id }.prefix(limit).map(\.0)
    }
}
