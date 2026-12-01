import Foundation
import WellnessCatalog
import WellnessModels
import WellnessTestSupport
@testable import WellnessDomain

// Fixtures shared by more than one file of this target. Anything one file alone uses
// stays private to that file.

/// Sunday 2026-09-27 08:00 UTC: the fixed instant of the analytics, history and timer tests.
let sundayMorning = at(2026, 9, 27, 8, 0, zone: TestZones.utc)

/// `DateHelpers` and the analytics views work in the process time zone, so their fixtures
/// do too; Sunday-first like production.
var localCalendar: Calendar { .wellnessGregorian }

var utcCalendar: Calendar {
    var calendar = Calendar.wellnessGregorian
    calendar.timeZone = TestZones.utc
    return calendar
}

/// A profile as onboarding would build it: targets come from `SetupEngine`, so the
/// generators see realistic calorie and macro goals.
func generatorProfile(
    diet: String = "omnivore",
    equipment: [String] = ["bodyweight"],
    exclusions: [String] = [],
    injuries: [String] = [],
    goal: String = "muscle_gain",
    days: Int = 3,
    mealCount: String = "3"
) -> UserProfile {
    SetupEngine.createUserProfile(
        sex: "male", ageYears: 30, heightCm: 178, weightKg: 78,
        goal: goal, activityLevel: "moderate", trainingDaysPerWeek: days,
        equipment: equipment, dietType: diet, mealCountPerDay: mealCount,
        exclusions: exclusions, injuries: injuries
    )
}

/// Positional shorthand over `Fixture.food` for tests that care about tags, category
/// and macros only.
func food(
    _ id: String, _ name: String, tags: Set<FoodTag> = [], category: FoodCategory = .other,
    unit: String = "100g", kcal: Double = 100, p: Double = 10, c: Double = 10, f: Double = 5
) -> FoodItem {
    Fixture.food(
        id: id, name: name, unit: unit, kcal: kcal, protein: p, carbs: c, fat: f,
        isStarter: true, tags: tags, category: category)
}

let catalogExercisesEn = Catalog.exercises.map { $0.toExercise(language: .english) }
let catalogExercisesHe = Catalog.exercises.map { $0.toExercise(language: .hebrew) }

/// A fourteen-day analytics view ending the day after `sundayMorning`.
func snapshotView(
    _ snapshot: AnalyticsSnapshot, targets: GoalTargets = GoalTargets(), days: Int = 14,
    bucket: AnalyticsBucket = .day
) -> AnalyticsView {
    let local = localCalendar
    let end = local.date(byAdding: .day, value: 1, to: local.startOfDay(for: sundayMorning))!
    let start = local.date(byAdding: .day, value: -days, to: end)!
    return AnalyticsView.compute(
        range: DateRange(start, end), bucket: bucket, targets: targets, snapshot: snapshot)
}

/// The English catalog as food rows, and the profile the diet-filter tests use.
let catalogFoodsEnglish = Catalog.foods.map { $0.toFoodItem(language: .english) }

func catalogFood(_ name: String) -> FoodItem { catalogFoodsEnglish.first { $0.name == name }! }

/// A 30-year-old, 80 kg, 180 cm man on `diet` with no exclusions.
func dietProfile(_ diet: String) -> UserProfile {
    var p = SetupEngine.createUserProfile(
        sex: "male", ageYears: 30, heightCm: 180, weightKg: 80, goal: "maintenance",
        activityLevel: "moderately_active", trainingDaysPerWeek: 3, dietType: diet)
    p.exclusions = []
    return p
}

let catalogFoodNames = Dictionary(uniqueKeysWithValues: Catalog.foods.map { ($0.id, $0.name) })
