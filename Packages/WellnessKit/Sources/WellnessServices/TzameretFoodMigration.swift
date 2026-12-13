import Foundation
import WellnessCatalog
import WellnessModels
import WellnessPersistence

/// Adds the Tzameret foods (Israeli national nutrition database, ROADMAP L5) to an
/// install that was seeded before the catalog had them.
///
/// Seeding copies the catalog once, so an existing install would otherwise keep
/// only the 235 starter foods. Runs once per version: a food already in the store
/// (the user may have edited it since) is never overwritten, and once the version
/// is recorded nothing is re-added — a Tzameret food the user deletes later stays
/// deleted. New installs get the foods at setup (`seedFoods`).
public enum TzameretFoodMigration {
    /// Bump, and say which ids are new, when `tzameret_foods.json` gains foods.
    public static let currentVersion = 1
    public static let versionKey = "tzameret_foods_version"

    /// Ids added in each version; nil = every Tzameret food in the catalog.
    static let addedIds: [Int: Set<String>?] = [1: nil]

    /// Returns the number of foods inserted. On an install that hasn't finished
    /// setup it only records the version: setup seeds the whole catalog.
    @discardableResult
    public static func runIfNeeded(
        foods: any FoodStore,
        defaults: UserDefaults = .standard
    ) async throws -> Int {
        let stored = defaults.integer(forKey: versionKey)
        guard stored < currentVersion else { return 0 }
        guard SetupFlags.isSetupComplete(defaults) else {
            defaults.set(currentVersion, forKey: versionKey)
            return 0
        }
        let language = SetupFlags.resolvedContentLanguage(defaults)
        var wanted: Set<String>? = []
        for version in (stored + 1)...currentVersion {
            guard let ids = addedIds[version] else { continue }
            guard let ids, let sofar = wanted else { wanted = nil; break }
            wanted = sofar.union(ids)
        }
        let existing = Set(try await foods.allFoods().map(\.id))
        let missing = Catalog.tzameretFoods.filter {
            !existing.contains($0.id) && (wanted?.contains($0.id) ?? true)
        }
        try await foods.insertFoods(missing.map { $0.toFoodItem(language: language) })
        defaults.set(currentVersion, forKey: versionKey)
        return missing.count
    }

    /// The Tzameret foods for a fresh setup, in the install's content language.
    public static func seedFoods(language: AppLanguage) -> [FoodItem] {
        Catalog.tzameretFoods.map { $0.toFoodItem(language: language) }
    }

    /// Setup seeded the foods itself: record the version so the migration never runs.
    public static func markSeeded(_ defaults: UserDefaults = .standard) {
        defaults.set(currentVersion, forKey: versionKey)
    }
}
