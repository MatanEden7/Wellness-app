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

    // MARK: - Viewing store (D38)

    /// Where a trainer's cached view of ONE client lives.
    ///
    /// A second container rather than an owner column on every model, because
    /// the local store is structurally single-user: `SDUserProfile` is keyed on
    /// the literal `"profile"`, and no query in `SwiftDataStore` filters by
    /// owner. Mixing two people into one container would let a cached client
    /// profile collide with the trainer's own, and `hasProfile` — which
    /// `RootView` uses to choose between onboarding and the app — would start
    /// answering about the wrong person.
    ///
    /// One container at a time, wiped on switch, so each store still holds
    /// exactly one person and every existing query keeps working unmodified.
    /// The roster never reads from here: it comes from the server RPC, so no
    /// design needs 100 clients on disk.
    public static var viewingStoreURL: URL {
        URL.applicationSupportDirectory.appending(path: "WellnessViewing.store")
    }

    public static func createViewing(inMemory: Bool = false) throws -> ModelContainer {
        let config: ModelConfiguration = inMemory
            ? ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            : ModelConfiguration(schema: schema, url: viewingStoreURL)
        return try ModelContainer(
            for: schema, migrationPlan: WellnessMigrationPlan.self, configurations: [config])
    }

    static func sidecar(of base: URL, _ suffix: String) -> URL {
        base.deletingLastPathComponent().appending(path: base.lastPathComponent + suffix)
    }

    /// Destroys the viewing store's files. Called when switching clients and
    /// when a link ends — a trainer must not retain a readable cache of someone
    /// who revoked their access (§9.2).
    public static func destroyViewingStore(
        at base: URL? = nil,
        fileManager: FileManager = .default
    ) throws {
        let base = base ?? viewingStoreURL
        // SQLite's sidecars are `<name>-shm` / `<name>-wal` (a dash appended to the
        // full file name, NOT a path extension); leaving them behind would
        // resurrect part of the previous client's data on next open (DATA-8).
        for path in [base, sidecar(of: base, "-shm"), sidecar(of: base, "-wal")] {
            do {
                try fileManager.removeItem(at: path)
            } catch CocoaError.fileNoSuchFile, CocoaError.fileReadNoSuchFile {
                // Already gone. Checking existence first and removing second is
                // a race — anything else touching the store between the two
                // makes the remove throw for a file we wanted deleted anyway.
                continue
            }
        }
    }
}

/// Which person's data the app is currently showing. D38/§2.1.
///
/// Not a role — D2 and D19 make a role a property of a relationship, and one
/// account can coach clients while being coached. This is only which store the
/// environment publishes.
public enum ActiveContext: Hashable, Sendable {
    /// The user's own data, from their own container. Today's behaviour.
    case selfUser
    /// One client's data, from the viewing container.
    case trainee(id: String)

    public var isSelf: Bool { self == .selfUser }

    public var traineeId: String? {
        if case let .trainee(id) = self { return id }
        return nil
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
