import Testing
import Foundation
import WellnessModels
@testable import WellnessDomain

@Suite("WorkoutTemplateGenerator")
struct WorkoutTemplateGeneratorTests {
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

    private func isolationCount(_ results: [(template: WorkoutTemplate, exercises: [TemplateExercise])], _ exercises: [Exercise]) -> Int {
        let byId = Dictionary(uniqueKeysWithValues: exercises.map { ($0.id, $0) })
        return results.flatMap(\.exercises).filter { byId[$0.exerciseId]?.mechanicOrDefault == .isolation }.count
    }

    @Test func bodyweightOnlyUsersGetNoLoadedPrescriptions() {
        let results = generate(generatorProfile(equipment: ["bodyweight"]), .english)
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
        let p = generatorProfile(equipment: ["bodyweight", "barbell_rack"])
        let w = WorkoutProgramming.startingWeightKg(
            loadClass: squats.loadClassOrDefault, unit: squats.unit, bodyweightKg: p.weightKg,
            sex: p.sex, experience: p.trainingExperience, ageYears: p.ageYears, reps: 8,
            ownsLoadEquipment: ProfileFit.ownsLoadEquipment(for: squats, p)
        )
        #expect((w ?? 0) > 0)
    }

    @Test func hebrewSeededCatalogGetsTheSameSessionsAsEnglish() {
        let p = generatorProfile(equipment: ["bodyweight", "dumbbells", "barbell_rack", "cable", "machines"], days: 5)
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
        let p = generatorProfile(days: 1)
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
        let p = generatorProfile(equipment: ["bodyweight", "dumbbells"], days: 4)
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
        let p = generatorProfile(equipment: ["bodyweight", "bands"], injuries: ["knee"], days: 3)
        let results = generate(p, .english)
        let byId = Dictionary(uniqueKeysWithValues: catalogExercisesEn.map { ($0.id, $0) })
        for r in results { for te in r.exercises { #expect(!byId[te.exerciseId]!.contraindicatedFor.contains(.knee)) } }
        #expect(results.contains { $0.template.name.hasPrefix("Physiotherapy") })
        let he = generate(p, .hebrew)
        #expect(he.contains { $0.template.name.hasPrefix("פיזיותרפיה") })
    }

    @Test(arguments: 1...7)
    func sessionCountFollowsTrainingDays(days: Int) {
        let p = generatorProfile(equipment: ["bodyweight", "dumbbells", "barbell_rack", "machines", "cable"], days: days)
        #expect(generate(p, .english).count == days, "\(days) days")
    }
}

@Suite("Known split names (W-5)")
struct SplitNameTests {
    private func names(days: Int, _ lang: AppLanguage) -> [String] {
        var n = 0
        let p = generatorProfile(equipment: ["bodyweight", "dumbbells", "barbell_rack", "cable", "machines"], days: days)
        return WorkoutTemplateGenerator(profile: p, language: lang).generateTemplates(
            allExercises: lang == .hebrew ? catalogExercisesHe : catalogExercisesEn
        ) { n += 1; return "id\(n)" }.map(\.template.name)
    }

    @Test("days per week pick a known split", arguments: [
        (1, WorkoutSplit.fullBody), (2, .fullBody), (3, .fullBody), (4, .upperLower),
        (5, .upperLowerPushPullLegs), (6, .pushPullLegs), (7, .pushPullLegs),
    ])
    func splitForDays(days: Int, split: WorkoutSplit) {
        #expect(WorkoutSplit.forDays(days) == split)
    }

    @Test("templates carry the split's session names in English")
    func englishNames() {
        #expect(names(days: 1, .english) == ["Full Body"])
        #expect(names(days: 3, .english) == ["Full Body A", "Full Body B", "Full Body C"])
        #expect(names(days: 4, .english) == ["Upper A", "Lower A", "Upper B", "Lower B"])
        #expect(names(days: 5, .english) == ["Upper", "Lower", "Push", "Pull", "Legs"])
        #expect(names(days: 6, .english) == ["Push A", "Pull A", "Legs A", "Push B", "Pull B", "Legs B"])
        #expect(names(days: 7, .english).last == "Core & Mobility")
    }

    @Test("templates carry the split's session names in Hebrew")
    func hebrewNames() {
        #expect(names(days: 1, .hebrew) == ["גוף מלא"])
        #expect(names(days: 2, .hebrew) == ["גוף מלא א", "גוף מלא ב"])
        #expect(names(days: 4, .hebrew) == ["עליון א", "תחתון א", "עליון ב", "תחתון ב"])
        #expect(names(days: 5, .hebrew) == ["עליון", "תחתון", "דחיפה", "משיכה", "רגליים"])
        #expect(names(days: 6, .hebrew) == ["דחיפה א", "משיכה א", "רגליים א", "דחיפה ב", "משיכה ב", "רגליים ב"])
        #expect(names(days: 7, .hebrew).last == "ליבה וניידות")
    }
}
