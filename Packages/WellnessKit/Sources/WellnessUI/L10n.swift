import Foundation
import WellnessModels

func muscleLabel(_ muscle: String) -> String {
    // Resolve through the language-independent enum so a muscle stored in Hebrew,
    // English, or as a lowercase key all get the localized label (WO-8 / DOM-2).
    guard let group = MuscleGroup(legacy: muscle) else { return muscle.capitalized }
    return String(localized: String.LocalizationValue(group.labelKey), bundle: .module)
}

func weightUnitLabel(_ unit: String) -> String {
    switch ExerciseUnit(legacy: unit) {
    case .kg:
        // `lbs` rows are stored as kg values (GAP-12); show the unit they really are.
        unit.lowercased().hasPrefix("lb")
            ? String(localized: "lbs", bundle: .module)
            : String(localized: "kg", bundle: .module)
    case .bodyweight: String(localized: "bodyweight", bundle: .module)
    case .band:       String(localized: "unitBand", bundle: .module)
    case .minutes:    String(localized: "minutesShort", bundle: .module)
    case nil:         unit
    }
}

/// "22.5", "60", never "22" for 22.5 (WO-12).
func formatWeight(_ value: Double) -> String {
    value.formatted(.number.precision(.fractionLength(0...1)))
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

/// A number and its short unit. English sticks a one-letter unit on ("165g",
/// "8.2h", "90s"); anything longer ("kcal") and every Hebrew unit gets a space
/// ("165 ג׳"), or the unit glues onto the number and bidi moves it.
func withUnit(_ value: String, _ unit: String) -> String {
    guard let first = unit.first else { return value }
    return first.isASCII && unit.count == 1 ? value + unit : value + " " + unit
}

/// `withUnit` for a localized unit key.
func withUnit(_ value: CustomStringConvertible, key: String) -> String {
    withUnit(value.description, String(localized: String.LocalizationValue(key), bundle: .module))
}

func gramsValue(_ n: Int) -> String {
    withUnit(n, key: "grams")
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
