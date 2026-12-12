import Foundation
import WellnessCatalog
import WellnessModels
import WellnessPersistence

/// Adds starter exercises the catalog gained after an install was seeded.
///
/// Seeding copies the catalog once, so an existing install would never see the
/// loaded press, row and machine variations that let the plan generator and
/// "swap exercise" (W-3) give gym-goers real alternatives. Only the ids added in
/// each version are inserted, in the install's content language, and only when
/// missing — a starter exercise the user deleted earlier stays deleted.
public enum StarterExerciseMigration {
    /// Bump, and list the new ids, when `starter_exercises.json` gains exercises.
    public static let currentVersion = 2
    public static let versionKey = "starter_exercises_version"
    static let addedIds: [Int: [String]] = [
        1: (117...130).map(String.init),
        // Home push / pull variations (bodyweight and bands) so home plans with
        // an injury vary from day to day.
        2: (131...146).map(String.init),
    ]

    /// Returns the number of exercises inserted. On an install that hasn't
    /// finished setup it only records the version: setup seeds the whole catalog.
    @discardableResult
    public static func runIfNeeded(
        exercises: any ExerciseStore,
        defaults: UserDefaults = .standard
    ) async throws -> Int {
        let stored = defaults.integer(forKey: versionKey)
        guard stored < currentVersion else { return 0 }
        guard SetupFlags.isSetupComplete(defaults) else {
            defaults.set(currentVersion, forKey: versionKey)
            return 0
        }
        let language = SetupFlags.resolvedContentLanguage(defaults)
        let wanted = Set(((stored + 1)...currentVersion).flatMap { addedIds[$0] ?? [] })
        let existing = Set(try await exercises.allExercises().map(\.id))
        var inserted = 0
        for starter in Catalog.exercises where wanted.contains(starter.id) && !existing.contains(starter.id) {
            try await exercises.insertExercise(starter.toExercise(language: language))
            inserted += 1
        }
        defaults.set(currentVersion, forKey: versionKey)
        return inserted
    }
}
