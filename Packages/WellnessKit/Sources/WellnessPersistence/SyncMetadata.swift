import Foundation

/// Provenance of a row. Permanent once set — a trainee editing a coach-authored
/// row does NOT make it theirs (D34 in `docs/TRAINER_PLATFORM_PLAN.md`).
public enum SyncOrigin: String, Sendable, CaseIterable {
    case selfAuthored = "self"
    case coach
}

/// The sync envelope carried by every persisted model.
///
/// Deliberately `sync`-prefixed: three models already carry a *domain* `updatedAt`
/// mirrored from their value type, and two carry a `TemplateOrigin` named
/// `originValue`. Reusing either for sync would conflate a domain field the caller
/// controls with a clock the store must own, and last-write-wins would compare
/// values that callers can set to anything.
protocol SyncTracked: AnyObject {
    /// The sync clock. Set by the store on every write, never by a caller.
    var syncUpdatedAt: Date { get set }
    /// Tombstone. Non-nil means deleted; the row is retained for propagation.
    var syncDeletedAt: Date? { get set }
    /// Server-assigned ordering, nil until the row has been acknowledged.
    var syncServerSeq: Int? { get set }
    var syncOriginValue: String { get set }
    /// The account this row belongs to. Nil in solo mode, stamped at first link.
    var syncOwnerId: String? { get set }
}

extension SyncTracked {
    var isTombstoned: Bool { syncDeletedAt != nil }

    var syncOrigin: SyncOrigin {
        get { SyncOrigin(rawValue: syncOriginValue) ?? .selfAuthored }
        set { syncOriginValue = newValue.rawValue }
    }

    /// Stamps the sync clock. Called by the store on every insert and update.
    func markUpdated(at date: Date = .now) {
        syncUpdatedAt = date
        syncServerSeq = nil   // local edit: needs re-acknowledging by the server
    }

    /// Soft-deletes. The row stays so the deletion can propagate; a hard delete
    /// would be invisible to every other device.
    func markDeleted(at date: Date = .now) {
        syncDeletedAt = date
        syncUpdatedAt = date
        syncServerSeq = nil
    }

    /// Clears a tombstone. Used by backup restore, where importing a deleted row
    /// is an explicit undelete rather than a skip (D32).
    func markRestored(at date: Date = .now) {
        syncDeletedAt = nil
        syncUpdatedAt = date
        syncServerSeq = nil
    }
}
