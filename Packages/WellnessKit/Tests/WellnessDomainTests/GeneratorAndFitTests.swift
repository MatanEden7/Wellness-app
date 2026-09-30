import Testing
import Foundation
import WellnessCatalog
@testable import WellnessDomain
import WellnessModels

// MARK: - Fixtures

private func profile(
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

private func food(_ id: String, _ name: String, tags: Set<FoodTag> = [], category: FoodCategory = .other,
                  unit: String = "100g", kcal: Double = 100, p: Double = 10, c: Double = 10, f: Double = 5) -> FoodItem {
    FoodItem(
        id: id, name: name, unit: unit, kcalPerUnit: kcal, proteinPerUnit: p, carbsPerUnit: c, fatPerUnit: f,
        isStarter: true, tags: tags, category: category, createdAt: Date(timeIntervalSince1970: 0),
        updatedAt: Date(timeIntervalSince1970: 0)
    )
}

private let catalogExercisesEn = Catalog.exercises.map { $0.toExercise(language: .english) }
private let catalogExercisesHe = Catalog.exercises.map { $0.toExercise(language: .hebrew) }
private let catalogFoodNames = Dictionary(uniqueKeysWithValues: Catalog.foods.map { ($0.id, $0.name) })

private func generate(
    _ p: UserProfile, _ lang: AppLanguage,
    exercises: [Exercise]? = nil, muscleMap: [String: String] = [:]
) -> [(template: WorkoutTemplate, exercises: [TemplateExercise])] {
    var n = 0
    return WorkoutTemplateGenerator(profile: p, language: lang).generateTemplates(
        allExercises: exercises ?? (lang == .hebrew ? catalogExercisesHe : catalogExercisesEn),
        catalogMuscleById: muscleMap
    ) { n += 1; return "id\(n)" }
}

// MARK: - ProfileFit diets (DOM-1)

@Test func veganExcludesEveryAnimalProduct() {
    let p = profile(diet: "vegan")
    #expect(!ProfileFit.foodFits(food("1", "Chicken", tags: [.meat]), p))
    #expect(!ProfileFit.foodFits(food("2", "Salmon", tags: [.fish]), p))
    #expect(!ProfileFit.foodFits(food("3", "Yogurt", tags: [.dairy, .animalProduct]), p))
    #expect(!ProfileFit.foodFits(food("4", "Honey", tags: [.animalProduct]), p))
    #expect(ProfileFit.foodFits(food("5", "Rice"), p))
    #expect(ProfileFit.foodFits(food("6", "Tofu", tags: [.soy]), p))
}

@Test func herbivoreIsALegacyAliasForVegan() {
    let legacy = profile(diet: "herbivore")
    #expect(!ProfileFit.foodFits(food("1", "Chicken", tags: [.meat]), legacy))
    #expect(!ProfileFit.foodFits(food("3", "Yogurt", tags: [.animalProduct]), legacy))
    #expect(DietType(legacy: "herbivore") == .vegan)
}

@Test func vegetarianAllowsDairyAndEggsButNotMeatOrFish() {
    let p = profile(diet: "vegetarian")
    #expect(!ProfileFit.foodFits(food("1", "Chicken", tags: [.meat]), p))
    #expect(!ProfileFit.foodFits(food("2", "Salmon", tags: [.fish]), p))
    #expect(ProfileFit.foodFits(food("3", "Yogurt", tags: [.dairy, .animalProduct]), p))
    #expect(ProfileFit.foodFits(food("4", "Eggs", tags: [.eggs, .animalProduct]), p))
}

@Test func pescatarianAllowsFishButNotMeat() {
    let p = profile(diet: "pescatarian")
    #expect(!ProfileFit.foodFits(food("1", "Chicken", tags: [.meat]), p))
    #expect(ProfileFit.foodFits(food("2", "Salmon", tags: [.fish]), p))
    #expect(ProfileFit.foodFits(food("3", "Yogurt", tags: [.dairy, .animalProduct]), p))
}

@Test func ketoAndPaleoDropJunkFoodAndTheirExcludedStaples() {
    for diet in ["keto", "paleo"] {
        let p = profile(diet: diet)
        #expect(!ProfileFit.foodFits(food("1", "Candy", category: .snacksAndSweets), p))
        #expect(!ProfileFit.foodFits(food("2", "Burger", category: .fastFood), p))
    }
    // Recipes cover the missing carb slot (MealRecipe.carbSwap), so grains can go (DOM-1).
    #expect(!ProfileFit.foodFits(food("3", "Rice", category: .grains), profile(diet: "keto")), "keto: grains category is carb-dense")
    #expect(!ProfileFit.foodFits(food("3", "Rice", tags: [.grain, .highCarb], category: .grains), profile(diet: "paleo")))
    #expect(ProfileFit.foodFits(food("4", "Sweet potato", tags: [.highCarb], category: .grains), profile(diet: "paleo")), "paleo keeps starchy tubers")
}

@Test func omnivoreAndUnknownDietsFilterNothing() {
    for diet in ["omnivore", "something_else"] {
        let p = profile(diet: diet)
        #expect(ProfileFit.foodFits(food("1", "Chicken", tags: [.meat, .animalProduct]), p))
    }
}

@Test func untaggedFoodsAreCheckedAgainstCategoryDiets() {
    // A fast-food row with no tags must still be caught for keto.
    let p = profile(diet: "keto")
    #expect(ProfileFit.foodFit(food("1", "Fries", tags: [], category: .fastFood), p).failure == .diet)
}

@Test func exclusionsIncludingSesameStillApply() {
    let p = profile(exclusions: ["sesame", "nuts"])
    let r = ProfileFit.foodFit(food("1", "Tahini", tags: [.sesame]), p)
    #expect(r.failure == .exclusion)
    #expect(!ProfileFit.foodFits(food("2", "Almonds", tags: [.nuts]), p))
    #expect(ProfileFit.foodFits(food("3", "Rice"), p))
}

// MARK: - Exercise equipment fit (DOM-3, DOM-10)

@Test func bodyweightOnlyUserOwnsNoLoadEquipmentForSquats() throws {
    let squats = try #require(catalogExercisesEn.first { $0.name == "Squats" })
    #expect(ProfileFit.exerciseFits(squats, profile(equipment: ["bodyweight"])))
    #expect(!ProfileFit.ownsLoadEquipment(for: squats, profile(equipment: ["bodyweight"])))
    #expect(ProfileFit.ownsLoadEquipment(for: squats, profile(equipment: ["barbell_rack"])))
    // Dumbbells don't load a barbell squat.
    #expect(!ProfileFit.ownsLoadEquipment(for: squats, profile(equipment: ["dumbbells"])))
}

@Test func equipmentFailureDetailIsDeterministic() {
    let ex = Exercise(id: "x", name: "X", equipment: [.machines, .cable, .barbellRack, .kettlebells])
    let p = profile(equipment: ["bodyweight"])
    for _ in 0..<50 {
        let r = ProfileFit.exerciseFit(ex, p)
        #expect(r.failure == .equipment)
        #expect((r.detail as? Equipment) == .barbellRack) // first in CaseIterable order
    }
}

// MARK: - Workout generator (DOM-2, DOM-3)

@Test func bodyweightOnlyUsersGetNoLoadedPrescriptions() {
    let results = generate(profile(equipment: ["bodyweight"]), .english)
    #expect(!results.isEmpty)
    let byId = Dictionary(uniqueKeysWithValues: catalogExercisesEn.map { ($0.id, $0) })
    for r in results {
        for te in r.exercises {
            let ex = byId[te.exerciseId]!
            let needsLoad = !ex.equipment.subtracting([.bodyweight]).isEmpty
            if needsLoad { #expect(te.defaultWeight == nil, "\(ex.name) prescribed \(te.defaultWeight ?? 0) kg without equipment") }
        }
    }
}

@Test func equippedUsersStillGetLoadedSquats() throws {
    let squats = try #require(catalogExercisesEn.first { $0.name == "Squats" })
    let p = profile(equipment: ["bodyweight", "barbell_rack"])
    let w = WorkoutProgramming.startingWeightKg(
        loadClass: squats.loadClassOrDefault, unit: squats.unit, bodyweightKg: p.weightKg,
        sex: p.sex, experience: p.trainingExperience, ageYears: p.ageYears, reps: 8,
        ownsLoadEquipment: ProfileFit.ownsLoadEquipment(for: squats, p)
    )
    #expect((w ?? 0) > 0)
}

private func isolationCount(_ results: [(template: WorkoutTemplate, exercises: [TemplateExercise])], _ exercises: [Exercise]) -> Int {
    let byId = Dictionary(uniqueKeysWithValues: exercises.map { ($0.id, $0) })
    return results.flatMap(\.exercises).filter { byId[$0.exerciseId]?.mechanicOrDefault == .isolation }.count
}

@Test func hebrewSeededCatalogGetsTheSameSessionsAsEnglish() {
    let p = profile(equipment: ["bodyweight", "dumbbells", "barbell_rack", "cable", "machines"], days: 5)
    let en = generate(p, .english)
    let he = generate(p, .hebrew)
    #expect(en.count == he.count)
    // Same exercises in the same order, whatever language the rows are stored in.
    #expect(en.map { $0.exercises.map(\.exerciseId) } == he.map { $0.exercises.map(\.exerciseId) })
    #expect(isolationCount(he, catalogExercisesHe) > 0)
}

@Test func hebrewMuscleTextAloneMatchesIsolationSlots() {
    // Rows stored with Hebrew muscle text and no catalog map: still resolved (DOM-2).
    let exercises = [
        Exercise(id: "c", name: "Bench", primaryMuscle: "חזה", unit: "kg", equipment: [.bodyweight],
                 movementPattern: .horizontalPush, mechanic: .compound, loadClass: .benchPattern),
        Exercise(id: "f", name: "Fly", primaryMuscle: "חזה", unit: "kg", equipment: [.bodyweight],
                 movementPattern: .isolation, mechanic: .isolation, loadClass: .accessory),
        Exercise(id: "k", name: "Curl", primaryMuscle: "דו-ראשי", unit: "kg", equipment: [.bodyweight],
                 movementPattern: .isolation, mechanic: .isolation, loadClass: .accessory),
        Exercise(id: "r", name: "Rehab thing", primaryMuscle: "שיקום", unit: "kg", equipment: [.bodyweight],
                 movementPattern: .isolation, mechanic: .isolation, loadClass: .accessory),
    ]
    let picks = WorkoutTemplateGenerator.pick(
        available: exercises, patterns: [.horizontalPush], muscles: [.chest, .biceps], count: 3, variant: 0
    )
    #expect(picks.map(\.id).contains("f"))
    #expect(picks.map(\.id).contains("k"))
}

@Test func catalogMuscleMapTakesPrecedenceOverStoredText() {
    // A user-edited row whose stored muscle is free text still resolves via its catalog id.
    let ex = [
        Exercise(id: "9", name: "Custom fly", primaryMuscle: "???", unit: "kg", equipment: [.bodyweight],
                 movementPattern: .isolation, mechanic: .isolation, loadClass: .accessory),
    ]
    let p = profile(days: 1)
    let none = generate(p, .english, exercises: ex)
    let mapped = generate(p, .english, exercises: ex, muscleMap: ["9": "Chest"])
    #expect(!none.isEmpty && !mapped.isEmpty) // only exercise available either way
    let viaMap = WorkoutTemplateGenerator.pick(
        available: ex, patterns: [], muscles: [.chest], count: 3, variant: 0,
        canonicalMuscle: { _ in "Chest" }
    )
    #expect(viaMap.map(\.id) == ["9"])
}

@Test func generationIsDeterministicAndFixedShape() {
    let p = profile(equipment: ["bodyweight", "dumbbells"], days: 4)
    let a = generate(p, .english).map { $0.exercises.map(\.exerciseId) }
    let b = generate(p, .english).map { $0.exercises.map(\.exerciseId) }
    #expect(a == b)
    #expect(a.count == 4)
    for t in generate(p, .english) {
        #expect(t.template.origin == .generated)
        #expect(t.exercises.map(\.orderIndex) == Array(0..<t.exercises.count))
    }
}

@Test func injuriesExcludeContraindicatedExercisesAndAddRehabSession() {
    let p = profile(equipment: ["bodyweight", "bands"], injuries: ["knee"], days: 3)
    let results = generate(p, .english)
    let byId = Dictionary(uniqueKeysWithValues: catalogExercisesEn.map { ($0.id, $0) })
    for r in results { for te in r.exercises { #expect(!byId[te.exerciseId]!.contraindicatedFor.contains(.knee)) } }
    #expect(results.contains { $0.template.name.hasPrefix("Physiotherapy") })
    let he = generate(p, .hebrew)
    #expect(he.contains { $0.template.name.hasPrefix("פיזיותרפיה") })
}

@Test func sessionCountFollowsTrainingDays() {
    for days in 1...7 {
        let p = profile(equipment: ["bodyweight", "dumbbells", "barbell_rack", "machines", "cable"], days: days)
        #expect(generate(p, .english).count == days, "\(days) days")
    }
}

// MARK: - Meal generator (DOM-1, DOM-6)

private func meals(_ p: UserProfile, _ lang: AppLanguage = .english) -> [MealTemplateGenerator.GeneratedMealTemplate] {
    var n = 0
    return MealTemplateGenerator(profile: p, language: lang).generateTemplates(
        availableFoods: Catalog.foods.map { $0.toFoodItem(language: lang) },
        catalogNameById: catalogFoodNames
    ) { n += 1; return "m\(n)" }
}

@Test func veganMealPlanContainsNoAnimalFoods() {
    let foodsById = Dictionary(uniqueKeysWithValues: Catalog.foods.map { ($0.id, $0) })
    let generated = meals(profile(diet: "vegan"))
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
    for g in meals(profile(diet: "vegetarian")) {
        for item in g.items {
            let tags = Set(foodsById[item.foodId]?.tags ?? [])
            #expect(tags.isDisjoint(with: [.meat, .fish]))
        }
    }
}

@Test func mealCountAndHebrewNames() {
    #expect(meals(profile(mealCount: "2")).count == 2)
    #expect(meals(profile(mealCount: "4")).count == 4)
    #expect(meals(profile(mealCount: "intermittent_fasting_16_8")).count == 3)
    let he = meals(profile(), .hebrew)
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
    let p = profile(diet: "vegetarian")
    let x = meals(p).map { $0.items.map { "\($0.foodId):\($0.amount)" } }
    let y = meals(p).map { $0.items.map { "\($0.foodId):\($0.amount)" } }
    #expect(x == y)
}

// MARK: - MealPortionSolver (DOM-4, DOM-7)

@Test func producePortionIsCountedAgainstTheTarget() {
    let chicken = food("1", "Chicken", unit: "100g", kcal: 165, p: 31, c: 0, f: 3.6)
    let rice = food("2", "Rice", unit: "100g", kcal: 130, p: 2.7, c: 28, f: 0.3)
    let banana = food("3", "Banana", unit: "piece", kcal: 105, p: 1.3, c: 27, f: 0.4)
    let target = 600.0
    let without = MealPortionSolver.solve(
        protein: chicken, carb: rice, kcalTarget: target, proteinTarget: 40, carbsTarget: 70, fatTarget: 15
    )
    let with = MealPortionSolver.solve(
        protein: chicken, carb: rice, veg: banana, kcalTarget: target, proteinTarget: 40, carbsTarget: 70, fatTarget: 15
    )
    let kcalWithout = MacroTotals(of: without).kcal
    let kcalWith = MacroTotals(of: with).kcal
    #expect(with.contains { $0.food.id == "3" })
    // The banana shrinks the solved portions rather than stacking on top of them.
    #expect(kcalWith < kcalWithout + banana.kcalPerUnit * 0.75)
    #expect(abs(kcalWith - target) <= abs(kcalWithout + 105 - target))
}

@Test func zeroTargetsNeverProduceNaN() {
    let chicken = food("1", "Chicken", unit: "100g", kcal: 165, p: 31, c: 0, f: 3.6)
    let rice = food("2", "Rice", unit: "100g", kcal: 130, p: 2.7, c: 28, f: 0.3)
    let out = MealPortionSolver.solve(
        protein: chicken, carb: rice, kcalTarget: 0, proteinTarget: 0, carbsTarget: 0, fatTarget: 0
    )
    #expect(!out.isEmpty)
    for p in out { #expect(p.amount.isFinite && p.amount > 0) }
}

@Test func portionsStayWithinUnitBounds() {
    let egg = food("1", "Eggs", unit: "piece", kcal: 70, p: 6, c: 0.5, f: 5)
    let out = MealPortionSolver.solve(protein: egg, kcalTarget: 5000, proteinTarget: 400, carbsTarget: 10, fatTarget: 10)
    #expect(out.first!.amount <= 4)
    #expect(out.first!.amount >= 1)
}
