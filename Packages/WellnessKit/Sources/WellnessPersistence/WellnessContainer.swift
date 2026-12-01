import Foundation
import SwiftData

public enum WellnessContainer {
    /// Every persisted model. Add new models here; `schema` and
    /// `WellnessSchemaV1` both read this list.
    static let modelTypes: [any PersistentModel.Type] = [
        SDFoodItem.self, SDMeal.self, SDMealItem.self,
        SDMealTemplate.self, SDMealTemplateItem.self,
        SDExercise.self, SDWorkoutTemplate.self, SDTemplateExercise.self,
        SDWorkoutSession.self, SDSetEntry.self,
        SDSleepEntry.self, SDBodyWeightEntry.self,
        SDScheduledEvent.self, SDEventOccurrence.self, SDUserProfile.self,
    ]

    public static let schema = Schema(modelTypes)

    /// The user's own store. Unchanged, always present.
    public static func create(inMemory: Bool = false) throws -> ModelContainer {
        let config = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: inMemory
        )
        return try ModelContainer(
            for: schema, migrationPlan: WellnessMigrationPlan.self, configurations: [config])
    }
}

// MARK: - Schema versioning (DATA-9)

/// V1 is the schema as first versioned. It reads its model list from
/// `WellnessContainer.schema`, so a model added there is picked up here; a
/// change to an existing model's shape needs a V2 plus a stage in
/// `WellnessMigrationPlan`, not an edit of V1.
enum WellnessSchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] { WellnessContainer.modelTypes }
}

enum WellnessMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [WellnessSchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}
