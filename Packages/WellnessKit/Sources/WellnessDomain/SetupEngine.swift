import Foundation
import WellnessModels

public enum SetupEngine: Sendable {

    // MARK: - BMR (Mifflin-St Jeor)

    public static func calculateBMR(
        sex: String,
        weightKg: Double,
        heightCm: Int,
        ageYears: Int
    ) -> Double {
        let base = 10 * weightKg + 6.25 * Double(heightCm) - 5 * Double(ageYears)
        return base + sexConstant(sex)
    }

    /// Mifflin-St Jeor sex constant. Anything that isn't male/female ("other",
    /// "prefer not to say") uses the midpoint of the two (PROD-4).
    public static func sexConstant(_ sex: String) -> Double {
        switch sex {
        case "male":   5
        case "female": -161
        default:       -78
        }
    }

    // MARK: - Activity factor

    public static func activityFactor(_ level: String) -> Double {
        ActivityLevel(legacy: level)?.multiplier ?? ActivityLevel.sedentary.multiplier
    }

    // MARK: - TDEE

    public static func calculateTDEE(_ bmr: Double, activityLevel: String) -> Double {
        bmr * activityFactor(activityLevel)
    }

    // MARK: - Calorie target

    public static func minimumSafeCalories(sex: String) -> Double {
        sex == "male" ? 1500 : 1200
    }

    public static let adultAge = 18
    public static let underweightBMI = 18.5

    public static func bmi(weightKg: Double, heightCm: Int) -> Double? {
        guard heightCm > 0, weightKg > 0 else { return nil }
        let m = Double(heightCm) / 100
        return weightKg / (m * m)
    }

    /// A calorie deficit is only offered to adults who aren't underweight
    /// (PROD-1/PROD-2). Unknown height/weight can't prove underweight, so it
    /// doesn't block.
    public static func isFatLossAllowed(ageYears: Int, weightKg: Double, heightCm: Int) -> Bool {
        if ageYears < adultAge { return false }
        if let bmi = bmi(weightKg: weightKg, heightCm: heightCm), bmi < underweightBMI {
            return false
        }
        return true
    }

    /// - Parameters:
    ///   - ageYears: When given and under 18, `fat_loss` behaves as maintenance.
    ///   - bmi: When given and under 18.5, `fat_loss` behaves as maintenance.
    public static func calculateCalorieTarget(
        tdee: Double,
        goal: String,
        sex: String = "male",
        ageYears: Int? = nil,
        bmi: Double? = nil
    ) -> Double {
        var goal = goal
        if goal == "fat_loss",
           (ageYears.map { $0 < adultAge } ?? false) || (bmi.map { $0 < underweightBMI } ?? false) {
            goal = "maintenance"
        }
        let raw: Double
        switch goal {
        case "fat_loss":
            raw = tdee - min(max(tdee * 0.20, 0), 750)
        case "muscle_gain":
            raw = tdee + min(max(tdee * 0.10, 150), 400)
        case "maintenance", "mobility_rehab":
            raw = tdee
        default:
            raw = tdee
        }
        let floor = minimumSafeCalories(sex: sex)
        let effectiveFloor = floor < tdee ? floor : tdee
        return raw < effectiveFloor ? effectiveFloor : raw
    }

    // MARK: - Protein

    public static func proteinPerKgForGoal(_ goal: String) -> Double {
        switch goal {
        case "fat_loss":       2.2
        case "muscle_gain":    2.0
        case "maintenance":    1.8
        case "mobility_rehab": 1.8
        default:               1.8
        }
    }

    public static func proteinReferenceWeight(weightKg: Double, heightCm: Int) -> Double {
        guard heightCm > 0 else { return weightKg }
        let heightM = Double(heightCm) / 100
        let upperHealthy = 27.5 * heightM * heightM
        if weightKg <= upperHealthy { return weightKg }
        return upperHealthy + 0.25 * (weightKg - upperHealthy)
    }

    public static func calculateProteinTarget(
        weightKg: Double,
        goal: String,
        heightCm: Int = 0,
        calorieTarget: Double? = nil
    ) -> Double {
        let grams = proteinReferenceWeight(weightKg: weightKg, heightCm: heightCm)
            * proteinPerKgForGoal(goal)
        guard let cal = calorieTarget else { return grams }
        let cap = cal * 0.40 / 4
        return grams > cap ? cap : grams
    }

    // MARK: - Fat

    public static func fatFractionForGoal(_ goal: String) -> Double {
        switch goal {
        case "fat_loss":       0.28
        case "muscle_gain":    0.25
        case "maintenance":    0.28
        case "mobility_rehab": 0.30
        default:               0.28
        }
    }

    /// 0.6 g per kg of a lean-ish reference weight (PROD-3): total body weight
    /// would over-floor heavy users. `heightCm == 0` falls back to body weight.
    public static func minimumFatGrams(weightKg: Double, heightCm: Int = 0) -> Double {
        proteinReferenceWeight(weightKg: weightKg, heightCm: heightCm) * 0.6
    }

    public static func calculateFatTarget(
        weightKg: Double,
        calorieTarget: Double,
        goal: String,
        heightCm: Int = 0
    ) -> Double {
        let fromCalories = calorieTarget * fatFractionForGoal(goal) / 9
        let floor = minimumFatGrams(weightKg: weightKg, heightCm: heightCm)
        return fromCalories < floor ? floor : fromCalories
    }

    // MARK: - Carbs (fills remaining)

    public static func calculateCarbsTarget(
        calorieTarget: Double,
        proteinG: Double,
        fatG: Double
    ) -> Double {
        let remaining = calorieTarget - proteinG * 4 - fatG * 9
        return max(remaining / 4, 0)
    }

    // MARK: - Full target set

    public static func calculateTargets(
        sex: String,
        weightKg: Double,
        heightCm: Int,
        ageYears: Int,
        goal: String,
        activityLevel: String,
        dietType: String = "omnivore"
    ) -> NutritionTargets {
        let bmr = calculateBMR(sex: sex, weightKg: weightKg, heightCm: heightCm, ageYears: ageYears)
        let tdee = calculateTDEE(bmr, activityLevel: activityLevel)
        let calories = calculateCalorieTarget(
            tdee: tdee, goal: goal, sex: sex,
            ageYears: ageYears, bmi: bmi(weightKg: weightKg, heightCm: heightCm)
        )

        var protein = calculateProteinTarget(
            weightKg: weightKg, goal: goal,
            heightCm: heightCm, calorieTarget: calories
        )
        var fat = calculateFatTarget(
            weightKg: weightKg, calorieTarget: calories, goal: goal, heightCm: heightCm
        )

        if DietType(legacy: dietType) == .keto {
            return ketoTargets(
                bmr: bmr, tdee: tdee, calories: calories, protein: protein,
                weightKg: weightKg, heightCm: heightCm
            )
        }

        let minCarbsG = 50.0
        let fatFloor = minimumFatGrams(weightKg: weightKg, heightCm: heightCm)
        let proteinFloor = proteinReferenceWeight(weightKg: weightKg, heightCm: heightCm) * 1.6
        let budget = calories - minCarbsG * 4

        if protein * 4 + fat * 9 > budget {
            fat = min(max((budget - protein * 4) / 9, fatFloor), fat)
        }
        if protein * 4 + fat * 9 > budget {
            protein = min(max((budget - fat * 9) / 4, proteinFloor), protein)
        }
        // PROD-3: when even the floors don't fit, scale both down together so the
        // macros never add up to more than the calorie target.
        let macroKcal = protein * 4 + fat * 9
        if macroKcal > budget, macroKcal > 0 {
            let scale = max(budget, 0) / macroKcal
            protein *= scale
            fat *= scale
        }

        let roundedCalories = (calories / 10).rounded() * 10
        let roundedProtein = protein.rounded()
        let roundedFat = fat.rounded()
        let carbs = calculateCarbsTarget(
            calorieTarget: roundedCalories,
            proteinG: roundedProtein,
            fatG: roundedFat
        ).rounded()

        return NutritionTargets(
            bmr: bmr,
            tdee: tdee,
            calorieTarget: roundedCalories,
            proteinG: roundedProtein,
            fatG: roundedFat,
            carbsG: carbs
        )
    }

    // MARK: - Keto

    /// Daily carbs on keto: well under the ~50 g ceiling, and fixed rather than
    /// "whatever is left" — fat fills the remaining calories instead (DOM-1).
    public static let ketoCarbsG = 40.0

    private static func ketoTargets(
        bmr: Double, tdee: Double, calories: Double, protein proteinIn: Double,
        weightKg: Double, heightCm: Int
    ) -> NutritionTargets {
        let roundedCalories = (calories / 10).rounded() * 10
        let carbs = ketoCarbsG
        let fatFloor = minimumFatGrams(weightKg: weightKg, heightCm: heightCm)
        var protein = proteinIn
        var fat = (roundedCalories - protein * 4 - carbs * 4) / 9
        if fat < fatFloor {
            // Protein gives way before fat drops under its floor.
            fat = fatFloor
            let proteinFloor = proteinReferenceWeight(weightKg: weightKg, heightCm: heightCm) * 1.6
            protein = min(max((roundedCalories - carbs * 4 - fat * 9) / 4, proteinFloor), protein)
        }
        return NutritionTargets(
            bmr: bmr, tdee: tdee, calorieTarget: roundedCalories,
            proteinG: protein.rounded(), fatG: fat.rounded(), carbsG: carbs
        )
    }

    // MARK: - Profile factory

    public static func createUserProfile(
        sex: String,
        ageYears: Int,
        heightCm: Int,
        weightKg: Double,
        goal: String,
        activityLevel: String,
        trainingDaysPerWeek: Int,
        trainingExperience: String = "beginner",
        equipment: [String] = [],
        dietType: String = "omnivore",
        mealCountPerDay: String = "3",
        exclusions: [String] = [],
        injuries: [String] = [],
        energyUnit: String = "kcal",
        weightUnit: String = "g"
    ) -> UserProfile {
        let targets = calculateTargets(
            sex: sex, weightKg: weightKg, heightCm: heightCm,
            ageYears: ageYears, goal: goal, activityLevel: activityLevel,
            dietType: dietType
        )
        return UserProfile(
            sex: sex,
            ageYears: ageYears,
            heightCm: heightCm,
            weightKg: weightKg,
            goal: goal,
            activityLevel: activityLevel,
            trainingDaysPerWeek: trainingDaysPerWeek,
            trainingExperience: trainingExperience,
            equipment: equipment,
            dietType: dietType,
            mealCountPerDay: mealCountPerDay,
            exclusions: exclusions,
            injuries: injuries,
            energyUnit: energyUnit,
            weightUnit: weightUnit,
            bmr: targets.bmr,
            tdee: targets.tdee,
            calorieTarget: targets.calorieTarget,
            proteinTargetG: targets.proteinG,
            fatTargetG: targets.fatG,
            carbsTargetG: targets.carbsG
        )
    }
}
