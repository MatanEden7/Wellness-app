import Testing
import Foundation
import WellnessCatalog
import WellnessModels
@testable import WellnessDomain

@Suite("MealTemplateGenerator")
struct MealTemplateGeneratorTests {
    private func meals(_ p: UserProfile, _ lang: AppLanguage = .english) -> [MealTemplateGenerator.GeneratedMealTemplate] {
        var n = 0
        return MealTemplateGenerator(profile: p, language: lang).generateTemplates(
            availableFoods: Catalog.foods.map { $0.toFoodItem(language: lang) },
            catalogNameById: catalogFoodNames
        ) { n += 1; return "m\(n)" }
    }

    @Test func veganMealPlanContainsNoAnimalFoods() {
        let foodsById = Dictionary(uniqueKeysWithValues: Catalog.foods.map { ($0.id, $0) })
        let generated = meals(generatorProfile(diet: "vegan"))
        #expect(!generated.isEmpty)
        for g in generated {
            for item in g.items {
                let tags = Set(foodsById[item.foodId]?.tags ?? [])
                #expect(tags.isDisjoint(with: [.meat, .fish, .animalProduct]), "\(g.template.name): \(foodsById[item.foodId]!.name)")
            }
        }
        #expect(!generated.map(\.template.name).contains { $0.contains("Chicken") || $0.contains("Salmon") })
    }

    @Test func vegetarianMealPlanHasNoMeatOrFish() {
        let foodsById = Dictionary(uniqueKeysWithValues: Catalog.foods.map { ($0.id, $0) })
        for g in meals(generatorProfile(diet: "vegetarian")) {
            for item in g.items {
                let tags = Set(foodsById[item.foodId]?.tags ?? [])
                #expect(tags.isDisjoint(with: [.meat, .fish]))
            }
        }
    }

    @Test func mealCountAndHebrewNames() {
        #expect(meals(generatorProfile(mealCount: "2")).count == 2)
        #expect(meals(generatorProfile(mealCount: "4")).count == 4)
        #expect(meals(generatorProfile(mealCount: "intermittent_fasting_16_8")).count == 3)
        let he = meals(generatorProfile(), .hebrew)
        #expect(he.count == 3)
        #expect(he.first?.template.name.hasPrefix("ארוחת בוקר") == true)
    }

    @Test func recipeKeyMapResolvesDuplicateNamesByLowestId() {
        let a = food("134", "Pasta")
        let b = food("17", "Pasta")
        let names = ["134": "Pasta", "17": "Pasta"]
        for _ in 0..<50 {
            let map = MealTemplateGenerator.buildRecipeKeyMap([a, b], catalogNameById: names)
            #expect(map["Pasta"]?.id == "17")
        }
    }

    @Test func mealGenerationIsDeterministic() {
        let p = generatorProfile(diet: "vegetarian")
        let x = meals(p).map { $0.items.map { "\($0.foodId):\($0.amount)" } }
        let y = meals(p).map { $0.items.map { "\($0.foodId):\($0.amount)" } }
        #expect(x == y)
    }

    @Test("both diets still get a full day of meals, using the swapped recipes", arguments: ["keto", "paleo"])
    func recipesSubstituteTheCarbSlot(diet: String) {
        let names = Dictionary(uniqueKeysWithValues: Catalog.foods.map { ($0.id, $0.name) })
        var p = dietProfile(diet)
        p.mealCountPerDay = "4"
        var n = 0
        let out = MealTemplateGenerator(profile: p, language: .english)
            .generateTemplates(availableFoods: catalogFoodsEnglish, catalogNameById: names) { n += 1; return "i\(n)" }
        #expect(out.count == 4, "\(diet) should not lose meals")
        for meal in out {
            for item in meal.items {
                let f = catalogFoodsEnglish.first { $0.id == item.foodId }!
                if diet == "keto" { #expect(!f.tags.contains(.highCarb), "\(f.name)") }
                else { #expect(f.tags.isDisjoint(with: [.grain, .legume, .dairy, .processed]), "\(f.name)") }
            }
        }
        // No recipe title still promises the grain that was swapped out.
        #expect(!out.contains { $0.template.name.contains("Toast") || $0.template.name.contains("Rice") || $0.template.name.contains("Pasta") })
    }

    @Test("omnivore recipes are untouched by the swap machinery")
    func omnivoreUnchanged() {
        let names = Dictionary(uniqueKeysWithValues: Catalog.foods.map { ($0.id, $0.name) })
        var n = 0
        let out = MealTemplateGenerator(profile: dietProfile("omnivore"), language: .english)
            .generateTemplates(availableFoods: catalogFoodsEnglish, catalogNameById: names) { n += 1; return "i\(n)" }
        #expect(out.first?.template.name == "Breakfast: Eggs & Toast")
    }
}
