import Testing
import Foundation
import WellnessCatalog
@testable import WellnessDomain
@testable import WellnessModels

// The golden corpus (Corpus/*.json) is a frozen snapshot of domain output. These tests
// replay it against the live Swift code, so an unintended change to a target, a portion
// or a prescription fails here.
//
// Deliberate change? Regenerate in place, then review the JSON diff:
//   WELLNESS_REGEN_GOLDEN=1 swift test --filter regenerateGoldenCorpus
//   git diff --stat Tests/WellnessGoldenTests/Corpus


// MARK: - Computation shared by replay and regeneration

private func setupEntry(from input: [String: Any]) -> [String: Any] {
    let sex = input["sex"] as! String
    let goal = input["goal"] as! String
    let level = input["activityLevel"] as! String
    let weight = (input["weightKg"] as! NSNumber).doubleValue
    let height = (input["heightCm"] as! NSNumber).intValue
    let age = (input["ageYears"] as! NSNumber).intValue

    let t = SetupEngine.calculateTargets(
        sex: sex, weightKg: weight, heightCm: height,
        ageYears: age, goal: goal, activityLevel: level
    )
    return [
        "sex": sex, "goal": goal, "activityLevel": level,
        "weightKg": weight, "heightCm": height, "ageYears": age,
        "activityFactor": SetupEngine.activityFactor(level),
        "bmr": t.bmr,
        "tdee": t.tdee,
        "calorieTarget": t.calorieTarget,
        "proteinG": t.proteinG,
        "fatG": t.fatG,
        "carbsG": t.carbsG,
        "kcalFromMacros": t.proteinG * 4 + t.carbsG * 4 + t.fatG * 9,
        "fatFraction": SetupEngine.fatFractionForGoal(goal),
        "minimumFatG": SetupEngine.minimumFatGrams(weightKg: weight, heightCm: height),
        "minimumSafeCalories": SetupEngine.minimumSafeCalories(sex: sex),
        "proteinPerKg": SetupEngine.proteinPerKgForGoal(goal),
        "proteinRefWeight": SetupEngine.proteinReferenceWeight(weightKg: weight, heightCm: height),
    ]
}

private func withTargets(_ p: UserProfile) -> UserProfile {
    var out = p
    let t = SetupEngine.calculateTargets(
        sex: p.sex, weightKg: p.weightKg, heightCm: p.heightCm,
        ageYears: p.ageYears, goal: p.goal, activityLevel: p.activityLevel,
        dietType: p.dietType
    )
    out.bmr = t.bmr; out.tdee = t.tdee; out.calorieTarget = t.calorieTarget
    out.proteinTargetG = t.proteinG; out.fatTargetG = t.fatG; out.carbsTargetG = t.carbsG
    return out
}

private func workoutSnapshot(_ profile: UserProfile) -> [[String: Any]] {
    let exercises = Catalog.exercises.map { $0.toExercise(language: .english) }
    var n = 0
    let results = WorkoutTemplateGenerator(profile: profile, language: .english)
        .generateTemplates(allExercises: exercises) { n += 1; return "id\(n)" }
    return results.map { r in
        [
            "name": r.template.name,
            "notes": r.template.notes ?? "",
            "origin": r.template.origin.rawValue,
            "exercises": r.exercises.map { e -> [String: Any] in
                [
                    "exerciseId": e.exerciseId,
                    "orderIndex": e.orderIndex,
                    "defaultSets": e.defaultSets,
                    "defaultReps": e.defaultReps.map { $0 as Any } ?? NSNull(),
                    "defaultWeight": e.defaultWeight.map { $0 as Any } ?? NSNull(),
                    "defaultRestSeconds": e.defaultRestSeconds.map { $0 as Any } ?? NSNull(),
                    "isRest": e.isRest,
                ]
            },
        ]
    }
}

private func mealSnapshot(_ profile: UserProfile, _ language: AppLanguage) -> [[String: Any]] {
    let foods = Catalog.foods.map { $0.toFoodItem(language: language) }
    let names = Dictionary(uniqueKeysWithValues: Catalog.foods.map { ($0.id, $0.name) })
    var n = 0
    let results = MealTemplateGenerator(profile: profile, language: language)
        .generateTemplates(availableFoods: foods, catalogNameById: names) { n += 1; return "id\(n)" }
    return results.map { r in
        [
            "name": r.template.name,
            "description": r.template.description ?? "",
            "origin": r.template.origin.rawValue,
            "items": r.items.map { ["foodId": $0.foodId, "amount": $0.amount] as [String: Any] },
        ]
    }
}

// MARK: - Replay

@Suite("Golden corpus — domain generators")
struct GoldenGeneratorReplayTests {
    @Test func goldenSetupEngineReplays() throws {
        let golden = try loadGolden("setup_engine")
        #expect(golden.count == 200)
        for entry in golden {
            let actual = try normalized(setupEntry(from: entry)) as! [String: Any]
            for (key, expected) in entry {
                #expect(sameJSON(expected, actual[key] as Any),
                        "setup_engine \(entry["sex"]!)/\(entry["goal"]!)/\(entry["activityLevel"]!): \(key) golden=\(expected) actual=\(actual[key] ?? "nil")")
            }
        }
    }

    @Test func goldenActivityKeysAreAllRecognised() throws {
        // DOM-5: legacy keys must not silently fall back to sedentary (x1.2).
        let levels = Set(try loadGolden("setup_engine").map { $0["activityLevel"] as! String })
        for level in levels where level != "sedentary" {
            #expect(SetupEngine.activityFactor(level) > 1.2, "\(level) fell back to sedentary")
        }
    }

    @Test func goldenWorkoutGenerationReplays() throws {
        let golden = try loadGolden("workout_generation")
        #expect(golden.count == 10)
        for entry in golden {
            let key = entry["profileKey"] as! String
            let profile = try decodeProfile(entry["profile"] as! [String: Any])
            let actual = try normalized(workoutSnapshot(profile)) as! [[String: Any]]
            let expected = entry["templates"] as! [[String: Any]]
            #expect(actual.count == (entry["templateCount"] as! Int), "\(key) template count")
            #expect(sameJSON(expected, actual), "workout_generation \(key) diverged from golden")
        }
    }

    @Test func goldenMealGenerationReplays() throws {
        let profiles = try Dictionary(uniqueKeysWithValues: loadGolden("workout_generation").map {
            ($0["profileKey"] as! String, try decodeProfile($0["profile"] as! [String: Any]))
        })
        let golden = try loadGolden("meal_generation")
        #expect(golden.count == 20)
        for entry in golden {
            let key = entry["profileKey"] as! String
            let lang: AppLanguage = (entry["language"] as! String) == "he" ? .hebrew : .english
            let actual = try normalized(mealSnapshot(try #require(profiles[key]), lang)) as! [[String: Any]]
            #expect(sameJSON(entry["templates"]!, actual), "meal_generation \(key)/\(entry["language"]!) diverged from golden")
        }
    }

    @Test func goldenDietProfilesAreActuallyFiltered() throws {
        // DOM-1: the corpus must not bake in meat/fish for a vegan profile.
        let wg = try loadGolden("workout_generation")
        let profiles = try Dictionary(uniqueKeysWithValues: wg.map {
            ($0["profileKey"] as! String, try decodeProfile($0["profile"] as! [String: Any]))
        })
        let foodsById = Dictionary(uniqueKeysWithValues: Catalog.foods.map { ($0.id, $0) })
        var checked = 0
        for entry in try loadGolden("meal_generation") {
            let p = try #require(profiles[entry["profileKey"] as! String])
            guard ["vegan", "vegetarian", "herbivore"].contains(p.dietType) else { continue }
            checked += 1
            for template in entry["templates"] as! [[String: Any]] {
                for item in template["items"] as! [[String: Any]] {
                    let food = try #require(foodsById[item["foodId"] as! String])
                    let tags = Set(food.tags ?? [])
                    #expect(!tags.contains(.meat) && !tags.contains(.fish), "\(p.dietType) got \(food.name)")
                }
            }
        }
        #expect(checked > 0, "no vegan/vegetarian profile was checked")
    }

    @Test func goldenKetoAndPaleoProfilesAreActuallyFiltered() throws {
        // DOM-1 remainder: keto has no carb-dense foods and stays under ~50 g carbs a
        // day; paleo has no grains, legumes or dairy. Both still get a full day.
        let wg = try loadGolden("workout_generation")
        let profiles = try Dictionary(uniqueKeysWithValues: wg.map {
            ($0["profileKey"] as! String, try decodeProfile($0["profile"] as! [String: Any]))
        })
        let foodsById = Dictionary(uniqueKeysWithValues: Catalog.foods.map { ($0.id, $0) })
        var seen = Set<String>()
        for entry in try loadGolden("meal_generation") {
            let p = try #require(profiles[entry["profileKey"] as! String])
            guard p.dietType == "keto" || p.dietType == "paleo" else { continue }
            seen.insert(p.dietType)
            let templates = entry["templates"] as! [[String: Any]]
            #expect(templates.count == 3, "\(p.dietType) should still get every meal")
            var carbs = 0.0
            for template in templates {
                for item in template["items"] as! [[String: Any]] {
                    let food = try #require(foodsById[item["foodId"] as! String])
                    let tags = Set(food.tags ?? [])
                    carbs += food.carbs * (item["amount"] as! Double)
                    if p.dietType == "keto" {
                        #expect(!tags.contains(.highCarb) && food.category != .grains, "keto got \(food.name)")
                    } else {
                        #expect(tags.isDisjoint(with: [.grain, .legume, .dairy, .processed]), "paleo got \(food.name)")
                    }
                }
            }
            if p.dietType == "keto" { #expect(carbs <= 50, "keto day carbs \(carbs)") }
        }
        #expect(seen == ["keto", "paleo"])
    }
}

// MARK: - Corpus housekeeping

@Suite("Golden corpus — housekeeping")
struct GoldenCorpusTests {
    @Test("every file in Corpus/ is replayed by a test, and every replayed file exists")
    func everyCorpusFileIsReplayed() throws {
        let onDisk = Set(try FileManager.default.contentsOfDirectory(atPath: corpusDirectory.path))
        #expect(onDisk.subtracting(replayedCorpusFiles).isEmpty,
                "orphaned corpus files, delete them or replay them: \(onDisk.subtracting(replayedCorpusFiles).sorted())")
        #expect(replayedCorpusFiles.subtracting(onDisk).isEmpty,
                "replayed files missing from Corpus/: \(replayedCorpusFiles.subtracting(onDisk).sorted())")
    }

    // MARK: Regeneration (opt-in)

    @Test(.enabled(if: ProcessInfo.processInfo.environment["WELLNESS_REGEN_GOLDEN"] != nil))
    func regenerateGoldenCorpus() async throws {
        func write(_ name: String, _ value: Any) throws {
            try Data((canonicalJSON(try normalized(value)) + "\n").utf8).write(to: goldenURL(name))
        }

        try write("setup_engine", try loadGolden("setup_engine").map { setupEntry(from: $0) })

        var workouts: [[String: Any]] = []
        var profiles: [String: UserProfile] = [:]
        for entry in try loadGolden("workout_generation") {
            let key = entry["profileKey"] as! String
            let profile = withTargets(try decodeProfile(entry["profile"] as! [String: Any]))
            profiles[key] = profile
            let templates = workoutSnapshot(profile)
            workouts.append([
                "profileKey": key,
                "profile": try profileObject(profile),
                "templateCount": templates.count,
                "templates": templates,
            ])
        }
        try write("workout_generation", workouts)

        var meals: [[String: Any]] = []
        for entry in try loadGolden("meal_generation") {
            let key = entry["profileKey"] as! String
            let langKey = entry["language"] as! String
            let templates = mealSnapshot(try #require(profiles[key]), langKey == "he" ? .hebrew : .english)
            meals.append(["profileKey": key, "language": langKey, "templateCount": templates.count, "templates": templates])
        }
        try write("meal_generation", meals)

        // portion_solver: DOM-4 (produce counted against the targets) moved every
        // solution; the inputs (foods and targets) are kept, the portions recomputed.
        try write("portion_solver", try loadGolden("portion_solver").map { portionEntry(from: $0) })

        // schedule_generation: CAL-1 (Sunday-first weekday numbers in recurrenceDays).
        try write("schedule_generation", try recomputedScheduleEntries())

        // content_language_switch: Hebrew content stores Hebrew muscle names (DOM-2), so
        // `primaryMuscle` changes with the language. `catalogRowsChanged` is the Swift
        // count of catalog rows only (380 since the 2026-12 home exercises); the Flutter export's 361 also counted the
        // regenerated templates and events, which `ContentLanguageChange` reports separately.
        try write("content_language_switch", try await recomputedLanguageSwitchEntries())
    }
}
