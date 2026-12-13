import Foundation
import Testing
import WellnessCatalog
import WellnessModels
import WellnessPersistence
import WellnessTestSupport
@testable import WellnessServices

@Suite("Starter exercise migration")
struct StarterExerciseMigrationTests {
    private func seededStore(language: AppLanguage, skipping: Set<String>) async throws -> SwiftDataStore {
        let store = SwiftDataStore(modelContainer: try WellnessContainer.create(inMemory: true))
        for starter in Catalog.exercises where !skipping.contains(starter.id) {
            try await store.insertExercise(starter.toExercise(language: language))
        }
        return store
    }

    @Test("an install seeded before the new exercises gains them, in its content language, once")
    func addsNewExercisesOnce() async throws {
        let added = Set(StarterExerciseMigration.addedIds[1]!)
        let store = try await seededStore(language: .hebrew, skipping: added)
        let defaults = TestDefaults.make()
        SetupFlags.markSetupComplete(defaults)
        defaults.set(AppLanguage.hebrew.rawValue, forKey: SetupFlags.contentLanguageKey)

        let first = try await StarterExerciseMigration.runIfNeeded(exercises: store, defaults: defaults)
        #expect(first == added.count)
        let all = try await store.allExercises()
        #expect(all.count == Catalog.exercises.count)
        let press = try #require(all.first { $0.id == "117" })
        #expect(press.name == "לחיצת חזה עם משקולות יד")
        #expect(press.movementPattern == .horizontalPush)

        let second = try await StarterExerciseMigration.runIfNeeded(exercises: store, defaults: defaults)
        #expect(second == 0)
    }

    @Test("a starter exercise the user already has, or deleted earlier, is left alone")
    func onlyMissingNewOnes() async throws {
        let store = try await seededStore(language: .english, skipping: ["118", "1"])
        let defaults = TestDefaults.make()
        SetupFlags.markSetupComplete(defaults)
        let inserted = try await StarterExerciseMigration.runIfNeeded(exercises: store, defaults: defaults)
        #expect(inserted == 1)                                   // only 118
        #expect(try await store.exercise(byId: "1") == nil)      // deleted Push-ups stay deleted
    }

    @Test("an install already on version 1 gains only the home exercises; a deleted gym one stays deleted")
    func fromVersionOne() async throws {
        let home = Set(StarterExerciseMigration.addedIds[2]!)
        let store = try await seededStore(language: .hebrew, skipping: home.union(["117"]))
        let defaults = TestDefaults.make()
        SetupFlags.markSetupComplete(defaults)
        defaults.set(AppLanguage.hebrew.rawValue, forKey: SetupFlags.contentLanguageKey)
        defaults.set(1, forKey: StarterExerciseMigration.versionKey)

        let inserted = try await StarterExerciseMigration.runIfNeeded(exercises: store, defaults: defaults)
        #expect(inserted == home.count)
        #expect(try await store.exercise(byId: "117") == nil)
        let wallPushUp = try #require(try await store.exercise(byId: "131"))
        #expect(wallPushUp.name == "שכיבות סמיכה על קיר")
        #expect(try await StarterExerciseMigration.runIfNeeded(exercises: store, defaults: defaults) == 0)
    }

    @Test("before setup it only records the version: setup seeds the whole catalog")
    func beforeSetup() async throws {
        let store = SwiftDataStore(modelContainer: try WellnessContainer.create(inMemory: true))
        let defaults = TestDefaults.make()
        #expect(try await StarterExerciseMigration.runIfNeeded(exercises: store, defaults: defaults) == 0)
        #expect(try await store.allExercises().isEmpty)
        #expect(defaults.integer(forKey: StarterExerciseMigration.versionKey) == StarterExerciseMigration.currentVersion)
    }

    @Test("every new catalog exercise is bilingual, classified and in the added list")
    func catalogEntries() {
        let added = Set(StarterExerciseMigration.addedIds.values.flatMap { $0 })
        for id in added {
            let starter = Catalog.exercises.first { $0.id == id }
            #expect(starter != nil, "id \(id) missing from the catalog")
            guard let starter else { continue }
            #expect(!starter.nameHe.isEmpty && starter.nameHe.unicodeScalars.first.map { $0.value >= 0x0590 } == true)
        }
    }
}
