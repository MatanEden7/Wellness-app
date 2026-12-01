import Testing
import Foundation
import WellnessModels
@testable import WellnessDomain

@Suite("ProfileFit")
struct ProfileFitTests {
    @Test func veganExcludesEveryAnimalProduct() {
        let p = generatorProfile(diet: "vegan")
        #expect(!ProfileFit.foodFits(food("1", "Chicken", tags: [.meat]), p))
        #expect(!ProfileFit.foodFits(food("2", "Salmon", tags: [.fish]), p))
        #expect(!ProfileFit.foodFits(food("3", "Yogurt", tags: [.dairy, .animalProduct]), p))
        #expect(!ProfileFit.foodFits(food("4", "Honey", tags: [.animalProduct]), p))
        #expect(ProfileFit.foodFits(food("5", "Rice"), p))
        #expect(ProfileFit.foodFits(food("6", "Tofu", tags: [.soy]), p))
    }

    @Test func herbivoreIsALegacyAliasForVegan() {
        let legacy = generatorProfile(diet: "herbivore")
        #expect(!ProfileFit.foodFits(food("1", "Chicken", tags: [.meat]), legacy))
        #expect(!ProfileFit.foodFits(food("3", "Yogurt", tags: [.animalProduct]), legacy))
        #expect(DietType(legacy: "herbivore") == .vegan)
    }

    @Test func vegetarianAllowsDairyAndEggsButNotMeatOrFish() {
        let p = generatorProfile(diet: "vegetarian")
        #expect(!ProfileFit.foodFits(food("1", "Chicken", tags: [.meat]), p))
        #expect(!ProfileFit.foodFits(food("2", "Salmon", tags: [.fish]), p))
        #expect(ProfileFit.foodFits(food("3", "Yogurt", tags: [.dairy, .animalProduct]), p))
        #expect(ProfileFit.foodFits(food("4", "Eggs", tags: [.eggs, .animalProduct]), p))
    }

    @Test func pescatarianAllowsFishButNotMeat() {
        let p = generatorProfile(diet: "pescatarian")
        #expect(!ProfileFit.foodFits(food("1", "Chicken", tags: [.meat]), p))
        #expect(ProfileFit.foodFits(food("2", "Salmon", tags: [.fish]), p))
        #expect(ProfileFit.foodFits(food("3", "Yogurt", tags: [.dairy, .animalProduct]), p))
    }

    @Test func ketoAndPaleoDropJunkFoodAndTheirExcludedStaples() {
        for diet in ["keto", "paleo"] {
            let p = generatorProfile(diet: diet)
            #expect(!ProfileFit.foodFits(food("1", "Candy", category: .snacksAndSweets), p))
            #expect(!ProfileFit.foodFits(food("2", "Burger", category: .fastFood), p))
        }
        // Recipes cover the missing carb slot (MealRecipe.carbSwap), so grains can go (DOM-1).
        #expect(!ProfileFit.foodFits(food("3", "Rice", category: .grains), generatorProfile(diet: "keto")), "keto: grains category is carb-dense")
        #expect(!ProfileFit.foodFits(food("3", "Rice", tags: [.grain, .highCarb], category: .grains), generatorProfile(diet: "paleo")))
        #expect(ProfileFit.foodFits(food("4", "Sweet potato", tags: [.highCarb], category: .grains), generatorProfile(diet: "paleo")), "paleo keeps starchy tubers")
    }

    @Test(arguments: ["omnivore", "something_else"])
    func omnivoreAndUnknownDietsFilterNothing(diet: String) {
        let p = generatorProfile(diet: diet)
        #expect(ProfileFit.foodFits(food("1", "Chicken", tags: [.meat, .animalProduct]), p))
    }

    @Test func untaggedFoodsAreCheckedAgainstCategoryDiets() {
        // A fast-food row with no tags must still be caught for keto.
        let p = generatorProfile(diet: "keto")
        #expect(ProfileFit.foodFit(food("1", "Fries", tags: [], category: .fastFood), p).failure == .diet)
    }

    @Test func exclusionsIncludingSesameStillApply() {
        let p = generatorProfile(exclusions: ["sesame", "nuts"])
        let r = ProfileFit.foodFit(food("1", "Tahini", tags: [.sesame]), p)
        #expect(r.failure == .exclusion)
        #expect(!ProfileFit.foodFits(food("2", "Almonds", tags: [.nuts]), p))
        #expect(ProfileFit.foodFits(food("3", "Rice"), p))
    }

    @Test func bodyweightOnlyUserOwnsNoLoadEquipmentForSquats() throws {
        let squats = try #require(catalogExercisesEn.first { $0.name == "Squats" })
        #expect(ProfileFit.exerciseFits(squats, generatorProfile(equipment: ["bodyweight"])))
        #expect(!ProfileFit.ownsLoadEquipment(for: squats, generatorProfile(equipment: ["bodyweight"])))
        #expect(ProfileFit.ownsLoadEquipment(for: squats, generatorProfile(equipment: ["barbell_rack"])))
        // Dumbbells don't load a barbell squat.
        #expect(!ProfileFit.ownsLoadEquipment(for: squats, generatorProfile(equipment: ["dumbbells"])))
    }

    @Test func equipmentFailureDetailIsDeterministic() {
        let ex = Exercise(id: "x", name: "X", equipment: [.machines, .cable, .barbellRack, .kettlebells])
        let p = generatorProfile(equipment: ["bodyweight"])
        for _ in 0..<50 {
            let r = ProfileFit.exerciseFit(ex, p)
            #expect(r.failure == .equipment)
            #expect((r.detail as? Equipment) == .barbellRack) // first in CaseIterable order
        }
    }

    @Test("keto drops carb-dense foods, keeps low-carb ones")
    func ketoFit() {
        let p = dietProfile("keto")
        for name in ["Brown Rice", "Oats", "Banana", "Lentils", "Sweet Potato", "Pizza"] {
            #expect(!ProfileFit.foodFits(catalogFood(name), p), "\(name) should not fit keto")
        }
        for name in ["Chicken Breast", "Salmon", "Avocado", "Broccoli", "Olive Oil", "Almonds", "Cheddar Cheese", "Eggs"] {
            #expect(ProfileFit.foodFits(catalogFood(name), p), "\(name) should fit keto")
        }
    }

    @Test("paleo drops grains, legumes, dairy and processed foods but keeps sweet potato and fruit")
    func paleoFit() {
        let p = dietProfile("paleo")
        for name in ["Brown Rice", "Lentils", "Tofu", "Milk", "Peanut Butter", "Oats", "Margarine", "Instant Noodles"] {
            #expect(!ProfileFit.foodFits(catalogFood(name), p), "\(name) should not fit paleo")
        }
        for name in ["Chicken Breast", "Sweet Potato", "Banana", "Avocado", "Olive Oil", "Eggs", "Almonds"] {
            #expect(ProfileFit.foodFits(catalogFood(name), p), "\(name) should fit paleo")
        }
    }
}
