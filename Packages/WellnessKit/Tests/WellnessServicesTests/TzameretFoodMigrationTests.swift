import Foundation
import Testing
import WellnessCatalog
import WellnessModels
import WellnessPersistence
import WellnessTestSupport
@testable import WellnessServices

@Suite("Tzameret food migration")
struct TzameretFoodMigrationTests {
    private func starterStore(language: AppLanguage) async throws -> SwiftDataStore {
        let store = SwiftDataStore(modelContainer: try WellnessContainer.create(inMemory: true))
        try await store.insertFoods(Catalog.foods.map { $0.toFoodItem(language: language) })
        return store
    }

    private func setUpDefaults(_ language: AppLanguage) -> UserDefaults {
        let defaults = TestDefaults.make()
        SetupFlags.markSetupComplete(defaults)
        defaults.set(language.rawValue, forKey: SetupFlags.contentLanguageKey)
        return defaults
    }

    @Test("an install seeded before Tzameret gains every food, in its content language, once")
    func addsOnce() async throws {
        let store = try await starterStore(language: .hebrew)
        let defaults = setUpDefaults(.hebrew)

        let first = try await TzameretFoodMigration.runIfNeeded(foods: store, defaults: defaults)
        #expect(first == Catalog.tzameretFoods.count)
        let all = try await store.allFoods()
        #expect(all.count == Catalog.foods.count + Catalog.tzameretFoods.count)
        let tz = try #require(Catalog.tzameretFoods.first)
        let stored = try #require(try await store.food(byId: tz.id))
        #expect(stored.name == tz.nameHe && stored.isStarter && stored.unit == "100g")

        #expect(try await TzameretFoodMigration.runIfNeeded(foods: store, defaults: defaults) == 0)
        #expect(defaults.integer(forKey: TzameretFoodMigration.versionKey) == TzameretFoodMigration.currentVersion)
    }

    @Test("a Tzameret food the user already edited is not overwritten; one deleted later stays deleted")
    func keepsUserChanges() async throws {
        let store = try await starterStore(language: .hebrew)
        let tz = Catalog.tzameretFoods[0]
        var edited = tz.toFoodItem(language: .hebrew)
        edited.name = "השם שלי"
        edited.kcalPerUnit = 1
        try await store.insertFood(edited)
        let defaults = setUpDefaults(.hebrew)

        let inserted = try await TzameretFoodMigration.runIfNeeded(foods: store, defaults: defaults)
        #expect(inserted == Catalog.tzameretFoods.count - 1)
        let kept = try #require(try await store.food(byId: tz.id))
        #expect(kept.name == "השם שלי" && kept.kcalPerUnit == 1)

        let other = Catalog.tzameretFoods[1].id
        try await store.deleteFood(id: other)
        #expect(try await TzameretFoodMigration.runIfNeeded(foods: store, defaults: defaults) == 0)
        #expect(try await store.food(byId: other) == nil)
    }

    @Test("before setup it only records the version; setup seeds the foods and marks them")
    func beforeSetup() async throws {
        let store = SwiftDataStore(modelContainer: try WellnessContainer.create(inMemory: true))
        let defaults = TestDefaults.make()
        #expect(try await TzameretFoodMigration.runIfNeeded(foods: store, defaults: defaults) == 0)
        #expect(try await store.allFoods().isEmpty)
        #expect(defaults.integer(forKey: TzameretFoodMigration.versionKey) == TzameretFoodMigration.currentVersion)

        let fresh = TestDefaults.make()
        let seed = TzameretFoodMigration.seedFoods(language: .english)
        #expect(seed.count == Catalog.tzameretFoods.count)
        #expect(seed.allSatisfy { !$0.name.isEmpty })
        TzameretFoodMigration.markSeeded(fresh)
        SetupFlags.markSetupComplete(fresh)
        #expect(try await TzameretFoodMigration.runIfNeeded(foods: store, defaults: fresh) == 0)
    }
}
