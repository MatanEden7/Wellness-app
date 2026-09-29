import Foundation

public struct UserProfile: Codable, Hashable, Sendable {
    public var sex: String
    public var ageYears: Int
    public var heightCm: Int
    public var weightKg: Double
    public var goal: String
    public var activityLevel: String
    public var trainingDaysPerWeek: Int
    public var trainingExperience: String
    public var equipment: [String]
    public var dietType: String
    public var mealCountPerDay: String
    public var exclusions: [String]
    public var injuries: [String]
    public var energyUnit: String
    public var weightUnit: String
    public var bmr: Double
    public var tdee: Double
    public var calorieTarget: Double
    public var proteinTargetG: Double
    public var fatTargetG: Double
    public var carbsTargetG: Double

    public init(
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
        weightUnit: String = "g",
        bmr: Double = 0,
        tdee: Double = 0,
        calorieTarget: Double = 0,
        proteinTargetG: Double = 0,
        fatTargetG: Double = 0,
        carbsTargetG: Double = 0
    ) {
        self.sex = sex
        self.ageYears = ageYears
        self.heightCm = heightCm
        self.weightKg = weightKg
        self.goal = goal
        self.activityLevel = activityLevel
        self.trainingDaysPerWeek = trainingDaysPerWeek
        self.trainingExperience = trainingExperience
        self.equipment = equipment
        self.dietType = dietType
        self.mealCountPerDay = mealCountPerDay
        self.exclusions = exclusions
        self.injuries = injuries
        self.energyUnit = energyUnit
        self.weightUnit = weightUnit
        self.bmr = bmr
        self.tdee = tdee
        self.calorieTarget = calorieTarget
        self.proteinTargetG = proteinTargetG
        self.fatTargetG = fatTargetG
        self.carbsTargetG = carbsTargetG
    }

    /// Tolerant decode (DOM-8): a backup written by an older or newer app may lack
    /// fields, and one missing key must not fail the whole restore. Defaults match
    /// the memberwise initializer.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sex = try c.decodeIfPresent(String.self, forKey: .sex) ?? "male"
        ageYears = try c.decodeIfPresent(Int.self, forKey: .ageYears) ?? 30
        heightCm = try c.decodeIfPresent(Int.self, forKey: .heightCm) ?? 170
        weightKg = try c.decodeIfPresent(Double.self, forKey: .weightKg) ?? 70
        goal = try c.decodeIfPresent(String.self, forKey: .goal) ?? "maintenance"
        activityLevel = try c.decodeIfPresent(String.self, forKey: .activityLevel) ?? "moderate"
        trainingDaysPerWeek = try c.decodeIfPresent(Int.self, forKey: .trainingDaysPerWeek) ?? 3
        trainingExperience = try c.decodeIfPresent(String.self, forKey: .trainingExperience) ?? "beginner"
        equipment = try c.decodeIfPresent([String].self, forKey: .equipment) ?? []
        dietType = try c.decodeIfPresent(String.self, forKey: .dietType) ?? "omnivore"
        mealCountPerDay = try c.decodeIfPresent(String.self, forKey: .mealCountPerDay) ?? "3"
        exclusions = try c.decodeIfPresent([String].self, forKey: .exclusions) ?? []
        injuries = try c.decodeIfPresent([String].self, forKey: .injuries) ?? []
        energyUnit = try c.decodeIfPresent(String.self, forKey: .energyUnit) ?? "kcal"
        weightUnit = try c.decodeIfPresent(String.self, forKey: .weightUnit) ?? "g"
        bmr = try c.decodeIfPresent(Double.self, forKey: .bmr) ?? 0
        tdee = try c.decodeIfPresent(Double.self, forKey: .tdee) ?? 0
        calorieTarget = try c.decodeIfPresent(Double.self, forKey: .calorieTarget) ?? 0
        proteinTargetG = try c.decodeIfPresent(Double.self, forKey: .proteinTargetG) ?? 0
        fatTargetG = try c.decodeIfPresent(Double.self, forKey: .fatTargetG) ?? 0
        carbsTargetG = try c.decodeIfPresent(Double.self, forKey: .carbsTargetG) ?? 0
    }
}
