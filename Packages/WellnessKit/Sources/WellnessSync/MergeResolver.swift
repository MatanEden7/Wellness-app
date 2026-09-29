import Foundation

/// What happened when an incoming record met a local one.
public enum MergeOutcome: Sendable, Hashable {
    /// No local record — take the incoming one.
    case insert(SyncRecord)
    /// Incoming is newer — it wins.
    case acceptIncoming(SyncRecord)
    /// Local is newer — keep it, and it still needs pushing.
    case keepLocal(SyncRecord)
    /// Identical; nothing to do.
    case noChange
}

/// A collision that a human should be told about (D13). Losing an edit silently
/// is the failure mode this exists to prevent.
public struct ConflictNote: Sendable, Hashable, Codable {
    public let key: RecordKey
    public let winnerUpdatedAt: Date
    public let loserUpdatedAt: Date
    /// The payload that lost, so the UI can offer to look at it.
    public let overwritten: Data
    public let localLost: Bool

    public init(
        key: RecordKey, winnerUpdatedAt: Date, loserUpdatedAt: Date,
        overwritten: Data, localLost: Bool
    ) {
        self.key = key; self.winnerUpdatedAt = winnerUpdatedAt
        self.loserUpdatedAt = loserUpdatedAt
        self.overwritten = overwritten; self.localLost = localLost
    }
}

public struct MergeResult: Sendable {
    public var outcome: MergeOutcome
    public var conflict: ConflictNote?
}

/// Last-write-wins, with the loser surfaced rather than discarded (D13).
public enum MergeResolver {

    /// Resolves one incoming record against the local one, if any.
    ///
    /// Ties break on `serverSeq` so the result is deterministic: two devices
    /// resolving the same pair must reach the same answer, or they diverge
    /// permanently. A record the server has seen beats one it hasn't.
    public static func resolve(
        incoming: SyncRecord,
        local: SyncRecord?
    ) -> MergeResult {
        guard let local else {
            return MergeResult(outcome: .insert(incoming), conflict: nil)
        }

        if local == incoming {
            return MergeResult(outcome: .noChange, conflict: nil)
        }

        let incomingWins = wins(incoming, over: local)

        // A collision only counts as a conflict worth reporting when both sides
        // genuinely changed — identical payloads racing are not interesting, and
        // neither is a record the local side never touched since its last push.
        let bothEdited = local.serverSeq == nil && incoming.serverSeq != nil
            && local.payload != incoming.payload

        if incomingWins {
            let note = bothEdited ? ConflictNote(
                key: incoming.key,
                winnerUpdatedAt: incoming.updatedAt,
                loserUpdatedAt: local.updatedAt,
                overwritten: local.payload,
                localLost: true
            ) : nil
            return MergeResult(outcome: .acceptIncoming(incoming), conflict: note)
        } else {
            let note = bothEdited ? ConflictNote(
                key: local.key,
                winnerUpdatedAt: local.updatedAt,
                loserUpdatedAt: incoming.updatedAt,
                overwritten: incoming.payload,
                localLost: false
            ) : nil
            return MergeResult(outcome: .keepLocal(local), conflict: note)
        }
    }

    /// Deterministic ordering. Never returns "equal" for two distinct records —
    /// an undecidable pair would let two devices disagree forever.
    static func wins(_ a: SyncRecord, over b: SyncRecord) -> Bool {
        if a.updatedAt != b.updatedAt {
            return a.updatedAt > b.updatedAt
        }
        // Same instant: a server-acknowledged record beats an unacknowledged one.
        switch (a.serverSeq, b.serverSeq) {
        case let (x?, y?) where x != y: return x > y
        case (_?, nil):                 return true
        case (nil, _?):                 return false
        default: break
        }
        // Still tied: fall back to a stable, arbitrary but *identical
        // everywhere* discriminator over every field that can differ, so the
        // result is antisymmetric for any two distinct records.
        return a.tiebreakKey > b.tiebreakKey
    }

    /// Resolves a whole batch, preserving dependency order so a child is never
    /// applied before its parent.
    public static func resolveBatch(
        incoming: [SyncRecord],
        local: [RecordKey: SyncRecord]
    ) -> (results: [MergeResult], conflicts: [ConflictNote]) {
        let ordered = SyncDependencyOrder.applyOrder(incoming)
        var results: [MergeResult] = []
        var conflicts: [ConflictNote] = []
        for record in ordered {
            let r = resolve(incoming: record, local: local[record.key])
            results.append(r)
            if let c = r.conflict { conflicts.append(c) }
        }
        return (results, conflicts)
    }
}
