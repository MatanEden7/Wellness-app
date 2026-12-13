import Testing
import WellnessCatalog
import WellnessModels

@Test func foodCatalogLoads() {
    let foods = Catalog.foods
    #expect(foods.count == 235)
    #expect(foods.first?.id == "1")
    #expect(foods.first?.name == "Chicken Breast")
}

@Test func exerciseCatalogLoads() {
    let exercises = Catalog.exercises
    #expect(exercises.count == 145)
    #expect(exercises.first?.id == "1")
    #expect(exercises.first?.name == "Push-ups")
}

@Test func foodToFoodItemEnglish() {
    let food = Catalog.foods.first!
    let item = food.toFoodItem(language: .english)
    #expect(item.name == "Chicken Breast")
    #expect(item.isStarter == true)
    #expect(item.category == .protein)
}

@Test func exerciseToExerciseHebrew() {
    let exercise = Catalog.exercises.first!
    let ex = exercise.toExercise(language: .hebrew)
    #expect(ex.name == "שכיבות סמיכה")
    #expect(ex.primaryMuscle == "חזה")
}

// MARK: - Catalog integrity (TST-11)

@Test func catalogIdsAreUnique() {
    let foodIds = Catalog.foods.map(\.id)
    let exerciseIds = Catalog.exercises.map(\.id)
    #expect(Set(foodIds).count == foodIds.count)
    #expect(Set(exerciseIds).count == exerciseIds.count)
}

@Test func exerciseEnglishNamesAreUnique() {
    let names = Catalog.exercises.map(\.name)
    #expect(Set(names).count == names.count)
    #expect(Set(Catalog.exercises.map(\.nameHe)).count == Catalog.exercises.count)
}

@Test func duplicateFoodEnglishNamesAreOnlyTheKnownDistinctProducts() {
    // Recipes resolve foods by English name (MealTemplateGenerator), so a duplicated
    // name is ambiguous. These four pairs are distinct real products (different
    // brand/Hebrew name) and are resolved deterministically by lowest id (DOM-6).
    // A new duplicate must be a deliberate decision, so it fails here.
    var groups: [String: [String]] = [:]
    for f in Catalog.foods { groups[f.name, default: []].append(f.id) }
    let dupes = groups.filter { $0.value.count > 1 }.mapValues { $0.sorted() }
    #expect(dupes == [
        "Pasta": ["134", "17"],
        "Pita Bread": ["58", "59"],
        "Hamburger": ["103", "227"],
        "Chicken McNuggets": ["104", "234"],
    ])
    for id in dupes.values.flatMap({ $0 }) {
        let f = Catalog.foods.first { $0.id == id }!
        #expect(f.brand != nil || f.nameHe != Catalog.foods.first { $0.name == f.name && $0.id != id }!.nameHe)
    }
}

@Test func exerciseUnitEquipmentAndLoadClassAreConsistent() {
    for e in Catalog.exercises {
        // Every unit is a known one; `lbs` is not shipped (GAP-12).
        #expect(ExerciseUnit(legacy: e.unit) != nil, "\(e.name): unknown unit \(e.unit)")
        #expect(e.unit != "lbs", "\(e.name) ships in lbs")
        #expect((e.equipment ?? []).isEmpty == false, "\(e.name) has no equipment")

        // Only loaded (kg) exercises carry a load class.
        if e.unit != "kg" {
            #expect(e.loadClass == .none, "\(e.name): \(e.unit) exercise with loadClass \(e.loadClass)")
        }
        // A loaded exercise that also lists bodyweight must have a real loading
        // alternative, otherwise it isn't loadable at all.
        if e.unit == "kg", (e.equipment ?? []).contains(.bodyweight) {
            #expect((e.equipment ?? []).count > 1, "\(e.name): kg but bodyweight-only")
        }
        // An isolation movement pattern can't be a compound mechanic (Jump Rope, DOM-11).
        if e.pattern == .isolation {
            #expect(e.mechanic == .isolation, "\(e.name): isolation pattern with compound mechanic")
        }
    }
}

@Test func everyExerciseMuscleResolvesInBothLanguages() {
    for e in Catalog.exercises {
        let en = MuscleGroup(legacy: e.primaryMuscle)
        let he = MuscleGroup(legacy: e.primaryMuscleHe)
        #expect(en != nil, "\(e.name): \(e.primaryMuscle)")
        #expect(en == he, "\(e.name): en \(e.primaryMuscle) vs he \(e.primaryMuscleHe)")
    }
}

@Test func sesameFoodsAreTagged() {
    let sesameNames = ["Sesame Seeds", "Hummus", "Tahini, Raw", "Tahini Sauce", "Halva", "Sabich in Pita"]
    for name in sesameNames {
        let f = Catalog.foods.first { $0.name == name }
        #expect(f?.tags?.contains(.sesame) == true, "\(name) is missing the sesame tag")
    }
    #expect(FoodTag.forExclusion("sesame") == .sesame)
    #expect(FoodTag.allergens.contains(.sesame))
}

@Test func foodTagsAndCategoriesDecode() {
    for f in Catalog.foods {
        #expect(!f.name.isEmpty && !f.nameHe.isEmpty)
        #expect(f.kcal >= 0 && f.protein >= 0 && f.carbs >= 0 && f.fat >= 0)
    }
}
