import Foundation

/// The vitamins and minerals the app tracks: the ones most often short in a normal
/// diet, plus sodium, the one most often over.
public enum Micronutrient: String, CaseIterable, Codable, Sendable {
    case vitaminA, vitaminC, vitaminD, vitaminE, vitaminK, vitaminB6, vitaminB12, folate
    case calcium, iron, magnesium, zinc, potassium, sodium

    public enum Kind: String, CaseIterable, Sendable { case vitamin, mineral }
    public enum Unit: String, Sendable { case mg, mcg }

    public var kind: Kind {
        switch self {
        case .vitaminA, .vitaminC, .vitaminD, .vitaminE, .vitaminK, .vitaminB6, .vitaminB12, .folate: .vitamin
        case .calcium, .iron, .magnesium, .zinc, .potassium, .sodium: .mineral
        }
    }

    public var unit: Unit {
        switch self {
        case .vitaminA, .vitaminD, .vitaminK, .vitaminB12, .folate: .mcg
        default: .mg
        }
    }
}

/// A daily goal for one nutrient.
public struct MicronutrientTarget: Equatable, Sendable {
    /// Recommended daily amount (RDA, or AI where no RDA exists). For a `isCeiling`
    /// nutrient this is the amount to stay *under*.
    public var daily: Double
    /// Tolerable upper intake level, where one is defined for intake from food.
    public var upperLimit: Double?
    /// True for sodium: the goal is a ceiling, and being under it is good.
    public var isCeiling: Bool
    /// For a ceiling nutrient, the tighter "ideal" level (sodium's Adequate Intake).
    public var idealCeiling: Double?

    public init(daily: Double, upperLimit: Double? = nil, isCeiling: Bool = false, idealCeiling: Double? = nil) {
        self.daily = daily
        self.upperLimit = upperLimit
        self.isCeiling = isCeiling
        self.idealCeiling = idealCeiling
    }
}

/// Approximate vitamin and mineral content of one catalog food.
public struct FoodMicronutrients: Sendable {
    /// Amount per 100 g (per 100 ml for drinks), in each nutrient's own unit.
    public let per100: [Micronutrient: Double]
    /// Energy per 100 g / 100 ml. Zero for water-like items.
    public let kcalPer100: Double

    /// Preformed vitamin A (retinol) per 100 g, in µg. Vitamin A's upper limit applies
    /// only to this part: the provitamin A in carrots or spinach is safe at any
    /// amount from food, so counting it would raise false alarms.
    public let retinolPer100: Double

    /// Where the values come from: "usda:<FDC id>" (USDA FoodData Central lab data,
    /// optionally "~scaled" for a derived product), "tzameret:<code>" (the Israeli
    /// national nutrition database) or "estimate".
    public let source: String

    /// True when the values are reference data (USDA or Tzameret) rather than an approximation.
    public var isReferenceData: Bool { source.hasPrefix("usda:") || source.hasPrefix("tzameret:") }

    public init(per100: [Micronutrient: Double], kcalPer100: Double, retinolPer100: Double = 0,
                source: String = "estimate") {
        self.per100 = per100
        self.kcalPer100 = kcalPer100
        self.retinolPer100 = retinolPer100
        self.source = source
    }

    public func retinol(forKcal kcal: Double) -> Double {
        kcalPer100 > 0 ? retinolPer100 / kcalPer100 * kcal : 0
    }

    /// Amount per kcal. Logged items store their kcal, so `amount = perKcal × item.kcal`
    /// works for every serving unit (piece, tbsp, ml, 100 g) without unit conversion.
    public func amount(of nutrient: Micronutrient, forKcal kcal: Double) -> Double {
        guard kcalPer100 > 0, let per100 = per100[nutrient] else { return 0 }
        return per100 / kcalPer100 * kcal
    }
}
