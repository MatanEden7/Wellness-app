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
    /// The sync clock, compared for last-write-wins (D13). **Server-authoritative
    /// once `serverSeq` is set**: the server stamps it on push, so a device with
    /// a wrong clock cannot win or lose every conflict (SYN-C). On a local,
    /// unacknowledged record it is only a *provisional* stamp, taken from a
    /// `SyncClock` that has learned the device's skew from the server.
    public var updatedAt: Date
    /// The device's own wall-clock reading when the edit was made. Context for
    /// ties only — never compared ahead of `updatedAt`/`serverSeq`.
    public var clientUpdatedAt: Date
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
        occurredOn: Date, payload: Data, clientUpdatedAt: Date? = nil
    ) {
        self.entity = entity; self.id = id; self.ownerId = ownerId
        // Normalised at the envelope boundary: Postgres keeps microseconds, a
        // Swift `Date` can carry finer noise, and comparing the raw values made
        // a device's own echo lose last-write-wins by under 1µs (SYNC-2).
        self.updatedAt = updatedAt.truncatedToMicrosecond
        self.deletedAt = deletedAt?.truncatedToMicrosecond
        self.serverSeq = serverSeq; self.origin = origin
        self.occurredOn = occurredOn.truncatedToMicrosecond
        self.payload = payload
        self.clientUpdatedAt = (clientUpdatedAt ?? updatedAt).truncatedToMicrosecond
    }

    /// The record as the server stamped it on push: authoritative `updatedAt`
    /// and `serverSeq`, with the device's own reading kept in `clientUpdatedAt`.
    public func acknowledged(by stamp: ServerStamp) -> SyncRecord {
        var copy = self
        copy.updatedAt = stamp.updatedAt.truncatedToMicrosecond
        copy.serverSeq = stamp.serverSeq
        return copy
    }

    /// Deterministic discriminator for breaking a fully tied merge. Built from
    /// every field a tie can hide behind — payload alone is not antisymmetric
    /// for records that differ only in `deletedAt`/`origin`/`ownerId`/
    /// `occurredOn` (SYNC-4).
    var tiebreakKey: String {
        [
            payload.base64EncodedString(),
            deletedAt.map { String($0.timeIntervalSince1970) } ?? "",
            origin.rawValue, ownerId,
            String(occurredOn.timeIntervalSince1970),
            String(clientUpdatedAt.timeIntervalSince1970),
            id, entity.rawValue,
        ].joined(separator: "|")
    }

    private enum CodingKeys: String, CodingKey {
        case entity, id, ownerId, updatedAt, clientUpdatedAt, deletedAt
        case serverSeq, origin, occurredOn, payload
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            entity: c.decode(SyncEntity.self, forKey: .entity),
            id: c.decode(String.self, forKey: .id),
            ownerId: c.decode(String.self, forKey: .ownerId),
            updatedAt: c.decode(Date.self, forKey: .updatedAt),
            deletedAt: c.decodeIfPresent(Date.self, forKey: .deletedAt),
            serverSeq: c.decodeIfPresent(Int.self, forKey: .serverSeq),
            origin: c.decode(RecordOrigin.self, forKey: .origin),
            occurredOn: c.decode(Date.self, forKey: .occurredOn),
            payload: c.decode(Data.self, forKey: .payload),
            // Records persisted before the server-stamped design have none.
            clientUpdatedAt: c.decodeIfPresent(Date.self, forKey: .clientUpdatedAt)
        )
    }

    public var isTombstone: Bool { deletedAt != nil }

    /// Identity across devices: an entity + id pair is the same row everywhere.
    public var key: RecordKey { RecordKey(entity: entity, id: id) }
}

/// What the server assigns when it accepts a push.
public struct ServerStamp: Sendable, Hashable, Codable {
    public let serverSeq: Int
    public let updatedAt: Date
    public init(serverSeq: Int, updatedAt: Date) {
        self.serverSeq = serverSeq; self.updatedAt = updatedAt
    }
}

/// Learns how far the device clock is from the server's, so a provisional
/// local `updatedAt` is expressed in server time rather than in whatever the
/// device believes. Updated from every server response.
public struct SyncClock: Sendable, Hashable, Codable {
    /// Seconds to add to the device clock to get server time.
    public private(set) var offset: TimeInterval

    public init(offset: TimeInterval = 0) { self.offset = offset }

    public mutating func observe(serverTime: Date, deviceTime: Date) {
        offset = serverTime.timeIntervalSince(deviceTime)
    }

    /// Best estimate of server time for a device reading.
    public func serverTime(forDevice deviceTime: Date) -> Date {
        deviceTime.addingTimeInterval(offset)
    }

    /// A provisional local record: skew-corrected `updatedAt`, raw device time
    /// kept in `clientUpdatedAt`.
    public func localRecord(
        entity: SyncEntity, id: String, ownerId: String, deviceNow: Date,
        deletedAt: Date? = nil, origin: RecordOrigin = .selfAuthored,
        occurredOn: Date, payload: Data
    ) -> SyncRecord {
        SyncRecord(
            entity: entity, id: id, ownerId: ownerId,
            updatedAt: serverTime(forDevice: deviceNow),
            deletedAt: deletedAt, origin: origin,
            occurredOn: occurredOn, payload: payload,
            clientUpdatedAt: deviceNow
        )
    }
}

public struct RecordKey: Sendable, Hashable, Codable {
    public let entity: SyncEntity
    public let id: String
    public init(entity: SyncEntity, id: String) {
        self.entity = entity; self.id = id
    }
}

extension Date {
    /// Postgres `timestamptz` resolution.
    var truncatedToMicrosecond: Date {
        Date(timeIntervalSince1970: (timeIntervalSince1970 * 1_000_000).rounded() / 1_000_000)
    }
}
