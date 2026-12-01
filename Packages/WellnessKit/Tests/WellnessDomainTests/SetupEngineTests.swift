import Testing
import Foundation
import WellnessModels
@testable import WellnessDomain


@Suite("SetupEngine")
struct SetupEngineTests {
    /// Targets for a fixed 30-year-old man, shaped by `diet` (keto and paleo tests).
    private func targets(diet: String, goal: String = "maintenance") -> NutritionTargets {
        SetupEngine.calculateTargets(
            sex: "male", weightKg: 80, heightCm: 180, ageYears: 30,
            goal: goal, activityLevel: "moderately_active", dietType: diet)
    }

    @Test func bmrMale() {
        let bmr = SetupEngine.calculateBMR(sex: "male", weightKg: 80, heightCm: 180, ageYears: 30)
        #expect(abs(bmr - 1780) < 0.1)
    }

    @Test func bmrFemale() {
        let bmr = SetupEngine.calculateBMR(sex: "female", weightKg: 60, heightCm: 165, ageYears: 25)
        #expect(abs(bmr - (600 + 1031.25 - 125 - 161)) < 0.1)
    }

    @Test func tdeeModerate() {
        let tdee = SetupEngine.calculateTDEE(1780, activityLevel: "moderate")
        #expect(abs(tdee - 1780 * 1.55) < 0.1)
    }

    @Test func calorieTargetFatLoss() {
        let target = SetupEngine.calculateCalorieTarget(tdee: 2500, goal: "fat_loss", sex: "male")
        #expect(target == 2500 - 500) // 20% of 2500 = 500, under 750 cap
    }

    @Test func calorieTargetMuscleGain() {
        let target = SetupEngine.calculateCalorieTarget(tdee: 2500, goal: "muscle_gain", sex: "male")
        #expect(target == 2500 + 250) // 10% of 2500 = 250, within [150, 400]
    }

    @Test func calorieTargetFloorApplied() {
        let target = SetupEngine.calculateCalorieTarget(tdee: 1600, goal: "fat_loss", sex: "female")
        // 20% of 1600 = 320 → raw = 1280. Floor = 1200. 1280 > 1200 so no floor.
        #expect(target == 1280)
    }

    @Test func calorieTargetFloorKicksIn() {
        let target = SetupEngine.calculateCalorieTarget(tdee: 1400, goal: "fat_loss", sex: "female")
        // 20% of 1400 = 280 → raw = 1120. Floor = 1200. 1200 < 1400 so floor = 1200.
        #expect(target == 1200)
    }

    @Test func proteinReferenceWeightNormal() {
        let ref = SetupEngine.proteinReferenceWeight(weightKg: 75, heightCm: 175)
        #expect(ref == 75) // BMI ~24.5, under 27.5 threshold
    }

    @Test func proteinReferenceWeightHigh() {
        let ref = SetupEngine.proteinReferenceWeight(weightKg: 120, heightCm: 175)
        let heightM = 1.75
        let upper = 27.5 * heightM * heightM
        let expected = upper + 0.25 * (120 - upper)
        #expect(abs(ref - expected) < 0.01)
    }

    @Test func proteinTargetCapped() {
        let grams = SetupEngine.calculateProteinTarget(
            weightKg: 80, goal: "fat_loss", heightCm: 180, calorieTarget: 1500
        )
        let cap = 1500 * 0.40 / 4 // 150g
        #expect(grams <= cap)
    }

    @Test func fatTargetUsesFloor() {
        let fat = SetupEngine.calculateFatTarget(weightKg: 80, calorieTarget: 1200, goal: "fat_loss")
        let fromCal = 1200 * 0.28 / 9
        let floor = 80 * 0.6
        #expect(fat == max(fromCal, floor))
    }

    @Test func calculateTargetsReconciled() {
        let t = SetupEngine.calculateTargets(
            sex: "male", weightKg: 80, heightCm: 180,
            ageYears: 30, goal: "maintenance", activityLevel: "moderate"
        )
        let macroKcal = t.proteinG * 4 + t.carbsG * 4 + t.fatG * 9
        #expect(abs(macroKcal - t.calorieTarget) < 10)
        #expect(t.carbsG > 0)
    }

    @Test func createUserProfileFillsTargets() {
        let p = SetupEngine.createUserProfile(
            sex: "male", ageYears: 25, heightCm: 175, weightKg: 75,
            goal: "muscle_gain", activityLevel: "active",
            trainingDaysPerWeek: 4
        )
        #expect(p.bmr > 0)
        #expect(p.tdee > p.bmr)
        #expect(p.calorieTarget > p.tdee) // muscle gain → surplus
        #expect(p.proteinTargetG > 0)
        #expect(p.fatTargetG > 0)
        #expect(p.carbsTargetG > 0)
    }

    @Test func legacyActivityKeysMapToTheirTiers() {
        #expect(SetupEngine.activityFactor("lightly_active") == SetupEngine.activityFactor("light"))
        #expect(SetupEngine.activityFactor("moderately_active") == SetupEngine.activityFactor("moderate"))
        #expect(SetupEngine.activityFactor("extra_active") > SetupEngine.activityFactor("very_active"))
        #expect(SetupEngine.activityFactor("moderately_active") == 1.55)
        #expect(SetupEngine.activityFactor("unknown") == 1.2)
        #expect(ActivityLevel(legacy: "moderately_active") == .moderate)
        #expect(ActivityLevel(legacy: "nope") == nil)
    }

    @Test func legacyKeyNoLongerUnderestimatesTdee() {
        let legacy = SetupEngine.calculateTDEE(1700, activityLevel: "moderately_active")
        let current = SetupEngine.calculateTDEE(1700, activityLevel: "moderate")
        #expect(legacy == current)
    }

    @Test func minorsGetNoFatLossDeficit() {
        let maintenance = SetupEngine.calculateCalorieTarget(tdee: 2500, goal: "maintenance", sex: "male")
        let minor = SetupEngine.calculateCalorieTarget(tdee: 2500, goal: "fat_loss", sex: "male", ageYears: 16)
        let adult = SetupEngine.calculateCalorieTarget(tdee: 2500, goal: "fat_loss", sex: "male", ageYears: 18)
        #expect(minor == maintenance)
        #expect(adult < maintenance)
        // Default (no age) keeps the old behaviour for existing callers.
        #expect(SetupEngine.calculateCalorieTarget(tdee: 2500, goal: "fat_loss", sex: "male") == adult)
    }

    @Test func underweightUsersGetNoDeficit() {
        let bmi = SetupEngine.bmi(weightKg: 50, heightCm: 180)!
        #expect(bmi < 18.5)
        let t = SetupEngine.calculateCalorieTarget(tdee: 2200, goal: "fat_loss", sex: "female", ageYears: 30, bmi: bmi)
        #expect(t == 2200)
    }

    @Test func fatLossAllowedHelper() {
        #expect(SetupEngine.isFatLossAllowed(ageYears: 30, weightKg: 80, heightCm: 178))
        #expect(!SetupEngine.isFatLossAllowed(ageYears: 17, weightKg: 80, heightCm: 178))
        #expect(SetupEngine.isFatLossAllowed(ageYears: 18, weightKg: 80, heightCm: 178))
        #expect(!SetupEngine.isFatLossAllowed(ageYears: 30, weightKg: 55, heightCm: 180)) // BMI 17.0
        #expect(SetupEngine.isFatLossAllowed(ageYears: 30, weightKg: 60, heightCm: 180))  // BMI 18.5 boundary
        #expect(SetupEngine.isFatLossAllowed(ageYears: 30, weightKg: 80, heightCm: 0))    // unknown height doesn't block
    }

    @Test func calculateTargetsAppliesTheGuards() {
        let minor = SetupEngine.calculateTargets(
            sex: "male", weightKg: 60, heightCm: 170, ageYears: 15, goal: "fat_loss", activityLevel: "moderate"
        )
        #expect(minor.calorieTarget == (minor.tdee / 10).rounded() * 10)
        let adult = SetupEngine.calculateTargets(
            sex: "male", weightKg: 60, heightCm: 170, ageYears: 25, goal: "fat_loss", activityLevel: "moderate"
        )
        #expect(adult.calorieTarget < minor.calorieTarget)
    }

    @Test func otherSexUsesTheMidpointConstant() {
        let male = SetupEngine.calculateBMR(sex: "male", weightKg: 70, heightCm: 170, ageYears: 30)
        let female = SetupEngine.calculateBMR(sex: "female", weightKg: 70, heightCm: 170, ageYears: 30)
        let other = SetupEngine.calculateBMR(sex: "other", weightKg: 70, heightCm: 170, ageYears: 30)
        #expect(abs(other - (male + female) / 2) < 0.001)
        #expect(SetupEngine.sexConstant("male") == 5)
        #expect(SetupEngine.sexConstant("female") == -161)
        #expect(SetupEngine.sexConstant("prefer_not_to_say") == -78)
    }

    @Test(arguments: [
        ("female", 150.0, 160, 60, "fat_loss", "sedentary"),   // heavy, low target
        ("female", 40.0, 150, 70, "fat_loss", "sedentary"),
        ("male", 200.0, 170, 50, "maintenance", "sedentary"),
        ("female", 120.0, 155, 45, "fat_loss", "light"),
        ("other", 90.0, 165, 35, "muscle_gain", "very_active"),
        ("male", 55.0, 190, 20, "muscle_gain", "extra_active"),
        ("female", 130.0, 150, 80, "mobility_rehab", "sedentary"),
    ])
    func macroCaloriesNeverExceedTheTargetForExtremeProfiles(
        sex: String, w: Double, h: Int, age: Int, goal: String, act: String
    ) {
        let t = SetupEngine.calculateTargets(
            sex: sex, weightKg: w, heightCm: h, ageYears: age, goal: goal, activityLevel: act
        )
        let macroKcal = t.proteinG * 4 + t.fatG * 9 + t.carbsG * 4
        // Rounding of the three macros can add at most ~ (0.5*4 + 0.5*9 + 0.5*4) kcal.
        #expect(macroKcal <= t.calorieTarget + 9, "\(sex) \(w)kg \(goal): macros \(macroKcal) > target \(t.calorieTarget)")
        #expect(t.proteinG >= 0 && t.fatG >= 0 && t.carbsG >= 0)
    }

    @Test func fatFloorUsesReferenceWeightNotBodyWeight() {
        let heavy = SetupEngine.minimumFatGrams(weightKg: 150, heightCm: 165)
        #expect(heavy < 150 * 0.6)
        #expect(SetupEngine.minimumFatGrams(weightKg: 70, heightCm: 180) == 70 * 0.6)
        #expect(SetupEngine.minimumFatGrams(weightKg: 70) == 70 * 0.6) // no height: body weight
    }

    @Test("keto caps carbs near 40 g and lets fat fill the calories", arguments: ["fat_loss", "maintenance", "muscle_gain"])
    func ketoMacros(goal: String) {
        let keto = targets(diet: "keto", goal: goal)
        let normal = targets(diet: "omnivore", goal: goal)
        #expect(keto.carbsG <= 50)
        #expect(keto.fatG > normal.fatG)
        #expect(keto.calorieTarget == normal.calorieTarget)
        let macroKcal = keto.proteinG * 4 + keto.carbsG * 4 + keto.fatG * 9
        #expect(abs(macroKcal - keto.calorieTarget) < 15, "macros add up to the calorie target")
    }

    @Test("other diets keep the old target maths")
    func othersUnchanged() {
        let a = targets(diet: "omnivore"), b = targets(diet: "paleo"), c = targets(diet: "vegan")
        #expect(a.carbsG == b.carbsG && a.carbsG == c.carbsG && a.fatG == b.fatG)
    }
}
