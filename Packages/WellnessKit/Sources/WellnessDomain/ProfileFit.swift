import Foundation
import WellnessModels

public enum FitFailure: Sendable {
    case diet, exclusion, equipment, injury
}

public struct FitResult: Sendable {
    public let failure: FitFailure?
    public let detail: (any Sendable)?

    public var fits: Bool { failure == nil }

    public static let ok = FitResult(failure: nil, detail: nil)

    public static func fails(_ failure: FitFailure, _ detail: (any Sendable)? = nil) -> FitResult {
        FitResult(failure: failure, detail: detail)
    }
}

public enum ProfileFit: Sendable {

    // MARK: - Food

    public static func foodFit(_ food: FoodItem, _ profile: UserProfile) -> FitResult {
        if let detail = dietFailure(food.tags, food.category, profile.dietType) {
            return .fails(.diet, detail)
        }
        if food.tags.isEmpty { return .ok }
        for exclusion in profile.exclusions {
            if let tag = FoodTag.forExclusion(exclusion), food.tags.contains(tag) {
                return .fails(.exclusion, tag)
            }
        }
        return .ok
    }

    public static func foodFits(_ food: FoodItem, _ profile: UserProfile) -> Bool {
        foodFit(food, profile).fits
    }

    /// Keto excludes carb-dense foods (`highCarb`, or a whole grains/legumes
    /// category as a fallback for foods stored before the tag existed) plus junk
    /// food. Paleo excludes grains, legumes, dairy and processed foods. Recipes
    /// cover the missing carb slot with vegetables / fat (`MealRecipe.carbSwap`).
    private static func dietFailure(
        _ tags: Set<FoodTag>, _ category: FoodCategory, _ dietType: String
    ) -> (any Sendable)? {
        switch DietType(legacy: dietType) {
        case .vegan:
            for tag in [FoodTag.meat, .fish, .animalProduct] where tags.contains(tag) {
                return tag
            }
        case .vegetarian:
            for tag in [FoodTag.meat, .fish] where tags.contains(tag) {
                return tag
            }
        case .pescatarian:
            if tags.contains(.meat) { return FoodTag.meat }
        case .keto:
            if category == .snacksAndSweets || category == .fastFood { return category }
            if tags.contains(.highCarb) { return FoodTag.highCarb }
            if category == .grains || category == .legumes { return category }
        case .paleo:
            if category == .snacksAndSweets || category == .fastFood { return category }
            for tag in [FoodTag.grain, .legume, .dairy, .processed] where tags.contains(tag) {
                return tag
            }
            if category == .legumes || category == .dairy { return category }
        case .omnivore, nil:
            break
        }
        return nil
    }

    // MARK: - Exercise

    public static func exerciseFit(_ exercise: Exercise, _ profile: UserProfile) -> FitResult {
        for injury in profile.injuries {
            if let part = BodyPart.forProfileId(injury),
               exercise.contraindicatedFor.contains(part) {
                return .fails(.injury, part)
            }
        }
        if exercise.equipment.isEmpty { return .ok }
        if exercise.equipment.contains(.bodyweight) { return .ok }

        let owned = ownedEquipment(profile)
        if !exercise.equipment.contains(where: { owned.contains($0) }) {
            // `exercise.equipment` is a Set, so pick the failing item in a fixed,
            // deterministic order instead of `.first!` (DOM-10).
            let missing = Equipment.allCases.first { exercise.equipment.contains($0) }
                ?? exercise.equipment.first!
            return .fails(.equipment, missing)
        }
        return .ok
    }

    public static func exerciseFits(_ exercise: Exercise, _ profile: UserProfile) -> Bool {
        exerciseFit(exercise, profile).fits
    }

    private static func ownedEquipment(_ profile: UserProfile) -> Set<Equipment> {
        var owned: Set<Equipment> = [.bodyweight]
        for id in profile.equipment {
            if let eq = Equipment.forProfileId(id) { owned.insert(eq) }
        }
        return owned
    }

    /// Whether the profile owns loading equipment for this exercise (DOM-3).
    /// An exercise that lists `.bodyweight` alongside loaded equipment (e.g. a
    /// barbell squat that can also be done as an air squat) still needs its own
    /// weight prescription zeroed out when the user only has bodyweight — otherwise
    /// `WorkoutProgramming.startingWeightKg` prescribes a barbell/dumbbell load to
    /// someone with no bar or dumbbells.
    public static func ownsLoadEquipment(for exercise: Exercise, _ profile: UserProfile) -> Bool {
        let loadEquipment = exercise.equipment.subtracting([.bodyweight])
        if loadEquipment.isEmpty { return true }
        let owned = ownedEquipment(profile).subtracting([.bodyweight])
        return !loadEquipment.isDisjoint(with: owned)
    }

    // MARK: - Regeneration

    public static func isReplaceable(_ origin: TemplateOrigin) -> Bool {
        origin == .generated
    }
}
