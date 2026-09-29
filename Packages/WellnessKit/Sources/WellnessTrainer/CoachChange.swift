import Foundation
import WellnessSync

/// Lifecycle of a coach's edit. §6.2.
public enum CoachChangeStatus: String, Sendable, Codable {
    case pending
    case applied
    case cancelled
    /// Replaced by a later change to the same target before either landed.
    case superseded
}

/// One edit a trainer has made to a trainee's plan.
///
/// A trainer write is never an anonymous row update: it carries authority
/// (`isMandatory`, D8) and timing (`deliverAt`, D9), and it is staged rather
/// than applied immediately so a change scheduled for Sunday does not silently
/// differ from what the trainee's app showed them on Saturday.
public struct CoachChange: Sendable, Hashable, Codable, Identifiable {
    public let id: String
    public let linkId: String
    public let entity: SyncEntity
    public let targetId: String
    /// State before the edit, for the trainee's before/after screen and for
    /// undoing an optional change.
    public let before: Data?
    /// The proposed state. `nil` stages a coach-initiated *deletion* (§3.3,
    /// `after jsonb` is nullable).
    public let after: Data?
    public let isMandatory: Bool
    /// Stored UTC; composed in the *trainee's* timezone (§6.2).
    public var deliverAt: Date
    public var appliedAt: Date?
    public var status: CoachChangeStatus
    public var note: String?

    public init(
        id: String, linkId: String, entity: SyncEntity, targetId: String,
        before: Data?, after: Data?, isMandatory: Bool, deliverAt: Date,
        appliedAt: Date? = nil, status: CoachChangeStatus = .pending,
        note: String? = nil
    ) {
        self.id = id; self.linkId = linkId; self.entity = entity
        self.targetId = targetId; self.before = before; self.after = after
        self.isMandatory = isMandatory; self.deliverAt = deliverAt
        self.appliedAt = appliedAt; self.status = status; self.note = note
    }

    public var target: RecordKey { RecordKey(entity: entity, id: targetId) }
    public var isPending: Bool { status == .pending }

    /// A mandatory change exposes no undo path — not merely in the UI, but here,
    /// so no caller can construct one (D8/D10). The trainee's recourse is chat,
    /// or leaving the plan.
    public var canBeUndoneByTrainee: Bool { !isMandatory }
}

/// A trainer's staged edits for one client, reviewed before sending.
public struct ChangeSet: Sendable {
    /// Every change staged, in staging order — **including superseded ones**,
    /// which are kept (marked `.superseded`) rather than discarded, per §10.
    public private(set) var changes: [CoachChange]

    public init(changes: [CoachChange] = []) {
        self.changes = changes
    }

    /// The live edits awaiting review/sending — what the composer counts.
    public var pending: [CoachChange] { changes.filter { $0.status == .pending } }

    public var isEmpty: Bool { pending.isEmpty }
    public var count: Int { pending.count }

    /// Stages an edit. A second edit to the same target supersedes the first
    /// rather than queueing behind it — otherwise the trainee would receive two
    /// notifications for one decision, the first already obsolete. The
    /// superseded record stays in `changes` for the audit trail.
    public mutating func stage(_ change: CoachChange) {
        if let existing = changes.firstIndex(where: {
            $0.target == change.target && $0.status == .pending
        }) {
            var superseded = changes[existing]
            superseded.status = .superseded
            changes[existing] = superseded
            // Preserve the *original* before-state: the trainee should see the
            // net change from where they were, not from an intermediate the
            // trainer passed through while editing.
            changes.append(CoachChange(
                id: change.id, linkId: change.linkId, entity: change.entity,
                targetId: change.targetId,
                before: superseded.before,
                after: change.after,
                isMandatory: change.isMandatory, deliverAt: change.deliverAt,
                note: change.note
            ))
        } else {
            changes.append(change)
        }
    }

    /// Withdraws the live edit for a target. Superseded history is untouched.
    public mutating func cancel(targetId: String, entity: SyncEntity) {
        changes.removeAll {
            $0.entity == entity && $0.targetId == targetId && $0.status == .pending
        }
    }

    /// Applies one delivery decision to the pending edits, which is how the
    /// composer presents it — one "Required" switch and one delivery time for
    /// the batch. Superseded records keep the terms they were staged with.
    public func withDelivery(mandatory: Bool, at deliverAt: Date) -> ChangeSet {
        ChangeSet(changes: changes.map {
            guard $0.status == .pending else { return $0 }
            return CoachChange(
                id: $0.id, linkId: $0.linkId, entity: $0.entity,
                targetId: $0.targetId, before: $0.before, after: $0.after,
                isMandatory: mandatory, deliverAt: deliverAt,
                status: $0.status, note: $0.note
            )
        })
    }
}

/// Decides which staged changes are due, and what the trainer should see
/// meanwhile.
public enum CoachChangeScheduler {

    /// Changes ready to apply. A scheduled change must not touch trainee data
    /// before its time.
    public static func due(_ changes: [CoachChange], now: Date) -> [CoachChange] {
        changes.filter { $0.status == .pending && $0.deliverAt <= now }
    }

    /// Marks a change applied. Idempotent: a cron re-run must not double-apply.
    public static func apply(_ change: CoachChange, at now: Date) -> CoachChange {
        guard change.status == .pending else { return change }
        var applied = change
        applied.status = .applied
        applied.appliedAt = now
        return applied
    }

    /// The trainer's view of a client: mirror state with their own unapplied
    /// edits laid on top.
    ///
    /// Without this the composer looks broken — the store protocols return
    /// `Void`, so a screen writes and then re-reads, and a re-read of staged
    /// data would return the trainee's current state and appear to discard the
    /// edit. The trainee's device applies no overlay: they see the plan as it
    /// stands until the change is applied.
    ///
    /// Keyed on `status == .pending`, **not** on `deliverAt > now`: a change
    /// stays the trainer's truth until the scheduler actually applies it, so a
    /// due-but-unapplied (or send-now) change must not vanish from view. Edits
    /// apply in `deliverAt` order so the result never depends on array order,
    /// and a `nil` `after` removes the row (a staged deletion).
    public static func overlay(
        base: [RecordKey: Data],
        pending: [CoachChange],
        now: Date
    ) -> [RecordKey: Data] {
        var result = base
        let ordered = pending
            .filter { $0.status == .pending }
            .sorted { $0.deliverAt < $1.deliverAt }
        for change in ordered {
            if let after = change.after {
                result[change.target] = after
            } else {
                result.removeValue(forKey: change.target)
            }
        }
        return result
    }

    /// Whether a target currently carries an unapplied edit — the composer
    /// marks these visibly as pending rather than presenting them as live.
    public static func isPending(
        _ key: RecordKey, in changes: [CoachChange], now: Date
    ) -> Bool {
        changes.contains { $0.target == key && $0.status == .pending }
    }
}
