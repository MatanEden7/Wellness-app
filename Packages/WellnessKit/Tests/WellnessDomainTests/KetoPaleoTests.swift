import Testing
import Foundation
import WellnessCatalog
@testable import WellnessDomain
@testable import WellnessModels

// DOM-1 remainder: keto / paleo food filtering, macro shaping and carb-slot swaps.

private func targets(diet: String, goal: String = "maintenance") -> NutritionTargets {
    SetupEngine.calculateTargets(
        sex: "male", weightKg: 80, heightCm: 180, ageYears: 30,
        goal: goal, activityLevel: "moderately_active", dietType: diet)
}

@Suite("Keto and paleo")
struct KetoPaleoTests {
    private let catalogFoods = Catalog.foods.map { $0.toFoodItem(language: .english) }
    private func food(_ name: String) -> FoodItem { catalogFoods.first { $0.name == name }! }
    private func profile(_ diet: String) -> UserProfile {
        var p = SetupEngine.createUserProfile(
            sex: "male", ageYears: 30, heightCm: 180, weightKg: 80, goal: "maintenance",
            activityLevel: "moderately_active", trainingDaysPerWeek: 3, dietType: diet)
        p.exclusions = []
        return p
    }

    @Test("keto caps carbs near 40 g and lets fat fill the calories")
    func ketoMacros() {
        for goal in ["fat_loss", "maintenance", "muscle_gain"] {
            let keto = targets(diet: "keto", goal: goal)
            let normal = targets(diet: "omnivore", goal: goal)
            #expect(keto.carbsG <= 50)
            #expect(keto.fatG > normal.fatG)
            #expect(keto.calorieTarget == normal.calorieTarget)
            let macroKcal = keto.proteinG * 4 + keto.carbsG * 4 + keto.fatG * 9
            #expect(abs(macroKcal - keto.calorieTarget) < 15, "macros add up to the calorie target")
        }
    }

    @Test("other diets keep the old target maths")
    func othersUnchanged() {
        let a = targets(diet: "omnivore"), b = targets(diet: "paleo"), c = targets(diet: "vegan")
        #expect(a.carbsG == b.carbsG && a.carbsG == c.carbsG && a.fatG == b.fatG)
    }

    @Test("keto drops carb-dense foods, keeps low-carb ones")
    func ketoFit() {
        let p = profile("keto")
        for name in ["Brown Rice", "Oats", "Banana", "Lentils", "Sweet Potato", "Pizza"] {
            #expect(!ProfileFit.foodFits(food(name), p), "\(name) should not fit keto")
        }
        for name in ["Chicken Breast", "Salmon", "Avocado", "Broccoli", "Olive Oil", "Almonds", "Cheddar Cheese", "Eggs"] {
            #expect(ProfileFit.foodFits(food(name), p), "\(name) should fit keto")
        }
    }

    @Test("paleo drops grains, legumes, dairy and processed foods but keeps sweet potato and fruit")
    func paleoFit() {
        let p = profile("paleo")
        for name in ["Brown Rice", "Lentils", "Tofu", "Milk", "Peanut Butter", "Oats", "Margarine", "Instant Noodles"] {
            #expect(!ProfileFit.foodFits(food(name), p), "\(name) should not fit paleo")
        }
        for name in ["Chicken Breast", "Sweet Potato", "Banana", "Avocado", "Olive Oil", "Eggs", "Almonds"] {
            #expect(ProfileFit.foodFits(food(name), p), "\(name) should fit paleo")
        }
    }

    @Test("both diets still get a full day of meals, using the swapped recipes")
    func recipesSubstituteTheCarbSlot() {
        let names = Dictionary(uniqueKeysWithValues: Catalog.foods.map { ($0.id, $0.name) })
        for diet in ["keto", "paleo"] {
            var p = profile(diet)
            p.mealCountPerDay = "4"
            var n = 0
            let out = MealTemplateGenerator(profile: p, language: .english)
                .generateTemplates(availableFoods: catalogFoods, catalogNameById: names) { n += 1; return "i\(n)" }
            #expect(out.count == 4, "\(diet) should not lose meals")
            for meal in out {
                for item in meal.items {
                    let f = catalogFoods.first { $0.id == item.foodId }!
                    if diet == "keto" { #expect(!f.tags.contains(.highCarb), "\(f.name)") }
                    else { #expect(f.tags.isDisjoint(with: [.grain, .legume, .dairy, .processed]), "\(f.name)") }
                }
            }
            // No recipe title still promises the grain that was swapped out.
            #expect(!out.contains { $0.template.name.contains("Toast") || $0.template.name.contains("Rice") || $0.template.name.contains("Pasta") })
        }
    }

    @Test("omnivore recipes are untouched by the swap machinery")
    func omnivoreUnchanged() {
        let names = Dictionary(uniqueKeysWithValues: Catalog.foods.map { ($0.id, $0.name) })
        var n = 0
        let out = MealTemplateGenerator(profile: profile("omnivore"), language: .english)
            .generateTemplates(availableFoods: catalogFoods, catalogNameById: names) { n += 1; return "i\(n)" }
        #expect(out.first?.template.name == "Breakfast: Eggs & Toast")
    }
}
