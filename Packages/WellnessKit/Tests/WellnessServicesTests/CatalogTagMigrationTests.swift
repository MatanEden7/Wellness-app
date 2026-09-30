import Foundation
import Testing
import WellnessCatalog
import WellnessModels
import WellnessPersistence
@testable import WellnessServices

@Suite("Catalog tag migration")
struct CatalogTagMigrationTests {
    private func makeDefaults() -> UserDefaults {
        let name = "catalog-tags-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    @Test("old installs gain the catalog's new tags, user tags survive, runs once")
    func addsMissingTagsOnce() async throws {
        let store = SwiftDataStore(modelContainer: try WellnessContainer.create(inMemory: true))
        let tagged = try #require(Catalog.foods.first { !($0.tags ?? []).isEmpty })
        var stale = tagged.toFoodItem(language: .english)
        stale.tags = [.soy]                       // seeded before the new tags existed, plus a user tag
        try await store.insertFood(stale)
        let defaults = makeDefaults()

        let first = try await CatalogTagMigration.runIfNeeded(foods: store, defaults: defaults)
        #expect(first == 1)
        let migrated = try #require(try await store.starterFoods().first { $0.id == tagged.id })
        #expect(migrated.tags.isSuperset(of: Set(tagged.tags ?? [])))
        #expect(migrated.tags.contains(.soy))

        let second = try await CatalogTagMigration.runIfNeeded(foods: store, defaults: defaults)
        #expect(second == 0)
    }
}
