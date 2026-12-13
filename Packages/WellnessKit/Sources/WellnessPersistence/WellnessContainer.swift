import Foundation
import SwiftData

public enum WellnessContainer {
    /// Every persisted model (current schema). Add new models here; `schema` and
    /// `WellnessSchemaV4` read this list. CloudKit rules apply: optional or
    /// defaulted attributes, no `.unique`, no relationships.
    static let modelTypes: [any PersistentModel.Type] = [
        SDFoodItem.self, SDMeal.self, SDMealItem.self,
        SDMealTemplate.self, SDMealTemplateItem.self,
        SDExercise.self, SDWorkoutTemplate.self, SDTemplateExercise.self,
        SDWorkoutSession.self, SDSetEntry.self,
        SDSleepEntry.self, SDBodyWeightEntry.self,
        SDScheduledEvent.self, SDEventOccurrence.self, SDUserProfile.self,
        SDWaterDay.self,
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

/// 2.0.0: CloudKit-ready. Unique constraints dropped (CloudKit can't enforce them;
/// `SwiftDataStore` upserts by id and `deduplicate()` merges copies two devices
/// made) and every attribute has a default. Frozen in SchemaV2Models.swift.
enum WellnessSchemaV2: VersionedSchema {
    static let versionIdentifier = Schema.Version(2, 0, 0)
    static var models: [any PersistentModel.Type] {
        [SDFoodItem.self, SDMeal.self, SDMealItem.self,
         SDMealTemplate.self, SDMealTemplateItem.self,
         SDExercise.self, SDWorkoutTemplate.self, SDTemplateExercise.self,
         SDWorkoutSession.self, SDSetEntry.self,
         SDSleepEntry.self, SDBodyWeightEntry.self,
         SDScheduledEvent.self, SDEventOccurrence.self, SDUserProfile.self]
    }
}

/// 3.0.0: optional `SDFoodItem.barcode` (barcode scanning) and
/// `SDMealItem.quickName` (quick add). Both optional, so CloudKit-safe. Frozen in
/// SchemaV3Models.swift.
enum WellnessSchemaV3: VersionedSchema {
    static let versionIdentifier = Schema.Version(3, 0, 0)
    static var models: [any PersistentModel.Type] {
        [SDFoodItem.self, SDMeal.self, SDMealItem.self,
         SDMealTemplate.self, SDMealTemplateItem.self,
         SDExercise.self, SDWorkoutTemplate.self, SDTemplateExercise.self,
         SDWorkoutSession.self, SDSetEntry.self,
         SDSleepEntry.self, SDBodyWeightEntry.self,
         SDScheduledEvent.self, SDEventOccurrence.self, SDUserProfile.self]
    }
}

/// 4.0.0, the current models: a new `SDWaterDay` table (water tracking, W3).
/// Every attribute defaulted, no unique constraint, so CloudKit-safe.
enum WellnessSchemaV4: VersionedSchema {
    static let versionIdentifier = Schema.Version(4, 0, 0)
    static var models: [any PersistentModel.Type] { WellnessContainer.modelTypes }
}

enum WellnessMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [WellnessSchemaV1.self, WellnessSchemaV2.self, WellnessSchemaV3.self, WellnessSchemaV4.self]
    }
    /// Every stage is lightweight: dropping a constraint, adding defaults (V1→V2)
    /// adding optional attributes (V2→V3) and adding a table (V3→V4) rewrite no data.
    static var stages: [MigrationStage] {
        [.lightweight(fromVersion: WellnessSchemaV1.self, toVersion: WellnessSchemaV2.self),
         .lightweight(fromVersion: WellnessSchemaV2.self, toVersion: WellnessSchemaV3.self),
         .lightweight(fromVersion: WellnessSchemaV3.self, toVersion: WellnessSchemaV4.self)]
    }
}
