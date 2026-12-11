import Foundation
import SwiftData

public enum WellnessContainer {
    /// Every persisted model (current schema). Add new models here; `schema` and
    /// `WellnessSchemaV2` read this list. CloudKit rules apply: optional or
    /// defaulted attributes, no `.unique`, no relationships.
    static let modelTypes: [any PersistentModel.Type] = [
        SDFoodItem.self, SDMeal.self, SDMealItem.self,
        SDMealTemplate.self, SDMealTemplateItem.self,
        SDExercise.self, SDWorkoutTemplate.self, SDTemplateExercise.self,
        SDWorkoutSession.self, SDSetEntry.self,
        SDSleepEntry.self, SDBodyWeightEntry.self,
        SDScheduledEvent.self, SDEventOccurrence.self, SDUserProfile.self,
    ]

    public static let schema = Schema(modelTypes)

    /// The user's own store.
    ///
    /// `iCloudContainer` nil (today) keeps everything on the device. Passing the
    /// app's CloudKit container id (`iCloud.<bundle id>`) mirrors the same store to
    /// the user's private iCloud database — see docs/ICLOUD_SYNC.md for the switch.
    /// The schema is already CloudKit-shaped (no unique constraints, a default for
    /// every attribute, no relationships), which `CloudKitSchemaTests` guards.
    public static func create(inMemory: Bool = false, iCloudContainer: String? = nil) throws -> ModelContainer {
        let config = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: inMemory,
            cloudKitDatabase: iCloudContainer.map { .private($0) } ?? .none
        )
        return try ModelContainer(
            for: schema, migrationPlan: WellnessMigrationPlan.self, configurations: [config])
    }
}

// MARK: - Schema versioning (DATA-9)

/// 1.0.0 as first shipped, frozen in SchemaV1Models.swift.
enum WellnessSchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] {
        [SDFoodItem.self, SDMeal.self, SDMealItem.self,
         SDMealTemplate.self, SDMealTemplateItem.self,
         SDExercise.self, SDWorkoutTemplate.self, SDTemplateExercise.self,
         SDWorkoutSession.self, SDSetEntry.self,
         SDSleepEntry.self, SDBodyWeightEntry.self,
         SDScheduledEvent.self, SDEventOccurrence.self, SDUserProfile.self]
    }
}

/// 2.0.0, the current models: CloudKit-ready. Unique constraints dropped (CloudKit
/// can't enforce them; `SwiftDataStore` upserts by id and `deduplicate()` merges
/// copies two devices made) and every attribute has a default.
enum WellnessSchemaV2: VersionedSchema {
    static let versionIdentifier = Schema.Version(2, 0, 0)
    static var models: [any PersistentModel.Type] { WellnessContainer.modelTypes }
}

enum WellnessMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [WellnessSchemaV1.self, WellnessSchemaV2.self] }
    /// Dropping a constraint and adding defaults are both lightweight: no data is
    /// rewritten, existing stores open as 2.0.0.
    static var stages: [MigrationStage] {
        [.lightweight(fromVersion: WellnessSchemaV1.self, toVersion: WellnessSchemaV2.self)]
    }
}
