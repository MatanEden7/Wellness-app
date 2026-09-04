import Foundation
import WellnessModels

public enum L10n {
    public static func tr(_ key: String, _ args: any CVarArg...) -> String {
        let format = Bundle.module.localizedString(forKey: key, value: nil, table: nil)
        if args.isEmpty { return format }
        return String(format: format, arguments: args)
    }
}

func muscleLabel(_ muscle: String) -> String {
    switch muscle {
    case "chest":       String(localized: "muscleChest", bundle: .module)
    case "back":        String(localized: "muscleBack", bundle: .module)
    case "shoulders":   String(localized: "muscleShoulders", bundle: .module)
    case "biceps":      String(localized: "muscleBiceps", bundle: .module)
    case "triceps":     String(localized: "muscleTriceps", bundle: .module)
    case "quadriceps":  String(localized: "muscleQuadriceps", bundle: .module)
    case "hamstrings":  String(localized: "muscleHamstrings", bundle: .module)
    case "glutes":      String(localized: "muscleGlutes", bundle: .module)
    case "calves":      String(localized: "muscleCalves", bundle: .module)
    case "abs":         String(localized: "muscleAbs", bundle: .module)
    case "forearms":    String(localized: "muscleForearms", bundle: .module)
    case "traps":       String(localized: "muscleTraps", bundle: .module)
    default:            muscle.capitalized
    }
}

func weightUnitLabel(_ unit: String) -> String {
    switch unit {
    case "kg":  String(localized: "kg", bundle: .module)
    case "lbs": String(localized: "lbs", bundle: .module)
    case "bw":  String(localized: "bodyweight", bundle: .module)
    default:    unit
    }
}

func servingUnitLabel(_ u: FoodServingUnit) -> String {
    switch u {
    case .per100g:  String(localized: "servingUnit100g", bundle: .module)
    case .perGram:  String(localized: "servingUnitGram", bundle: .module)
    case .perMl:    String(localized: "servingUnitMl", bundle: .module)
    case .perOz:    String(localized: "servingUnitOz", bundle: .module)
    case .piece:    String(localized: "servingUnitPiece", bundle: .module)
    case .slice:    String(localized: "servingUnitSlice", bundle: .module)
    case .tbsp:     String(localized: "servingUnitTbsp", bundle: .module)
    case .scoop:    String(localized: "servingUnitScoop", bundle: .module)
    case .serving:  String(localized: "servingUnitServing", bundle: .module)
    }
}

func foodCategoryLabel(_ cat: FoodCategory) -> String {
    switch cat {
    case .protein:        String(localized: "protein", bundle: .module)
    case .dairy:          String(localized: "categoryDairy", bundle: .module)
    case .grains:         String(localized: "categoryGrains", bundle: .module)
    case .legumes:        String(localized: "categoryLegumes", bundle: .module)
    case .vegetables:     String(localized: "categoryVegetables", bundle: .module)
    case .fruit:          String(localized: "categoryFruit", bundle: .module)
    case .nutsAndSeeds:   String(localized: "categoryNutsAndSeeds", bundle: .module)
    case .fatsAndOils:    String(localized: "categoryFatsAndOils", bundle: .module)
    case .beverages:      String(localized: "categoryBeverages", bundle: .module)
    case .condiments:     String(localized: "categoryCondiments", bundle: .module)
    case .snacksAndSweets: String(localized: "categorySweets", bundle: .module)
    case .preparedDishes: String(localized: "categoryPrepared", bundle: .module)
    case .supplements:    String(localized: "categorySupplements", bundle: .module)
    case .fastFood:       String(localized: "categoryFastFood", bundle: .module)
    case .other:          String(localized: "categoryOther", bundle: .module)
    }
}

func gramsValue(_ n: Int) -> String {
    let unit = String(localized: "grams", bundle: .module)
    return "\(n)\(unit)"
}

func gramsValue(_ n: Double) -> String {
    gramsValue(Int(n))
}

func equipmentDisplayLabel(_ e: Equipment) -> String {
    switch e {
    case .bodyweight:  String(localized: "onboardingEquipmentBodyweight", bundle: .module)
    case .dumbbells:   String(localized: "onboardingEquipmentDumbbells", bundle: .module)
    case .barbellRack: String(localized: "onboardingEquipmentBarbell", bundle: .module)
    case .machines:    String(localized: "onboardingEquipmentMachines", bundle: .module)
    case .bands:       String(localized: "onboardingEquipmentBands", bundle: .module)
    case .kettlebells: String(localized: "onboardingEquipmentKettlebells", bundle: .module)
    case .cable:       String(localized: "onboardingEquipmentCable", bundle: .module)
    case .pullupBar:   String(localized: "onboardingEquipmentPullup", bundle: .module)
    }
}
