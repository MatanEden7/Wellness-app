import Foundation
import WellnessCatalog
import WellnessModels
import WellnessPersistence

/// Brings already-seeded starter foods up to the catalog's current tags.
///
/// Diet filtering (keto, paleo, allergens) reads `FoodItem.tags`, but seeding
/// copies tags once. Foods seeded before a catalog tag was added (sesame,
/// grain, legume, highCarb, processed) would otherwise never match the new
/// filters on an existing install. Tags are only ever added, never removed, so
/// an allergen the user set by hand survives.
public enum CatalogTagMigration {
    /// Bump when `starter_foods.json` gains tags existing installs need.
    public static let currentVersion = 1
    public static let versionKey = "catalog_tags_version"

    /// Returns the number of foods updated.
    @discardableResult
    public static func runIfNeeded(
        foods: any FoodStore,
        defaults: UserDefaults = .standard
    ) async throws -> Int {
        guard defaults.integer(forKey: versionKey) < currentVersion else { return 0 }
        let catalogTags = Dictionary(
            uniqueKeysWithValues: Catalog.foods.map { ($0.id, Set($0.tags ?? [])) }
        )
        var updated = 0
        for food in try await foods.starterFoods() {
            guard let wanted = catalogTags[food.id], !wanted.isSubset(of: food.tags) else { continue }
            var copy = food
            copy.tags.formUnion(wanted)
            try await foods.updateFood(copy)
            updated += 1
        }
        defaults.set(currentVersion, forKey: versionKey)
        return updated
    }
}
