import Foundation

/// Which mirror table a record belongs to. §3.2.
///
/// Catalogs are absent on purpose (D26): starter foods and exercises carry
/// stable ids and are seeded identically on every device, so mirroring them is
/// storage waste that resolves to the same values. User-authored foods and
/// exercises DO sync, as `customFoods` / `customExercises`.
public enum SyncEntity: String, CaseIterable, Sendable, Codable {
    case meals
    case mealItems
    case mealTemplates
    case mealTemplateItems
    case workoutTemplates
    case templateExercises
    case workoutSessions
    case sessionSets
    case sleepEntries
    case bodyWeights
    case scheduledEvents
    case userProfiles
    case planSettings
    case customFoods
    case customExercises

    /// The entity this one hangs off, if any. Drives ordering — see
    /// `SyncDependencyOrder`.
    public var parent: SyncEntity? {
        switch self {
        case .mealItems:         .meals
        case .mealTemplateItems: .mealTemplates
        case .templateExercises: .workoutTemplates
        case .sessionSets:       .workoutSessions
        default:                 nil
        }
    }

    /// The field on this entity holding its parent's id.
    public var parentIdField: String? {
        switch self {
        case .mealItems:         "mealId"
        case .mealTemplateItems: "templateId"
        case .templateExercises: "templateId"
        case .sessionSets:       "sessionId"
        default:                 nil
        }
    }
}

/// Provenance. Permanent once set (D34).
public enum RecordOrigin: String, Sendable, Codable {
    case selfAuthored = "self"
    case coach
}

/// One row in transit, either direction. `payload` is the Codable value type
/// verbatim — see §3.2 for why it is stored opaque rather than shredded.
public struct SyncRecord: Sendable, Hashable, Codable {
    public var entity: SyncEntity
    public var id: String
    public var ownerId: String
    /// The sync clock. Compared for last-write-wins (D13).
    public var updatedAt: Date
    /// Non-nil means tombstoned.
    public var deletedAt: Date?
    /// Server-assigned, nil for a local record not yet acknowledged.
    public var serverSeq: Int?
    public var origin: RecordOrigin
    /// The row's *own* date — when the meal was eaten, the session trained.
    /// Never `updatedAt`; the visibility floor (D16) depends on this
    /// distinction, and so does adherence bucketing.
    public var occurredOn: Date
    public var payload: Data

    public init(
        entity: SyncEntity, id: String, ownerId: String,
        updatedAt: Date, deletedAt: Date? = nil, serverSeq: Int? = nil,
        origin: RecordOrigin = .selfAuthored,
        occurredOn: Date, payload: Data
    ) {
        self.entity = entity; self.id = id; self.ownerId = ownerId
        self.updatedAt = updatedAt; self.deletedAt = deletedAt
        self.serverSeq = serverSeq; self.origin = origin
        self.occurredOn = occurredOn; self.payload = payload
    }

    public var isTombstone: Bool { deletedAt != nil }

    /// Identity across devices: an entity + id pair is the same row everywhere.
    public var key: RecordKey { RecordKey(entity: entity, id: id) }
}

public struct RecordKey: Sendable, Hashable, Codable {
    public let entity: SyncEntity
    public let id: String
    public init(entity: SyncEntity, id: String) {
        self.entity = entity; self.id = id
    }
}
