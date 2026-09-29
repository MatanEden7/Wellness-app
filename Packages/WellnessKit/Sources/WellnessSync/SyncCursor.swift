import Foundation

/// Where a client has read up to. §2.6.
///
/// **Not a bare sequence watermark.** A Postgres sequence assigns its value at
/// INSERT, not at COMMIT, so a transaction that takes seq 100 and commits after
/// one that took 101 becomes permanently invisible to a client that already read
/// past 101 — silent, permanent data loss presenting as "some meals
/// occasionally don't sync".
///
/// The cursor therefore carries a commit-visibility snapshot alongside the
/// watermark: `xmin` is the oldest transaction still in flight when the page was
/// read, and anything at or above it must be re-read next time even though its
/// sequence number is below the watermark.
///
/// **`highWatermark` and `snapshotXmin` live in unrelated number spaces and are
/// never combined arithmetically.** `snapshotXmin` is a Postgres transaction id;
/// `highWatermark` is an application-level `server_seq` counter. An earlier
/// version computed `effectiveFloor` as `min(highWatermark, snapshotXmin - 1)`,
/// which silently assumes the two counters sit at comparable magnitudes — at
/// real magnitudes that either never rewinds (xmin's counter runs far ahead of
/// seq) or pins the floor near zero forever (xmin runs far behind), livelocking
/// paging. The safety net for a late commit is `pendingKeys`, not a rewound
/// floor: a transport re-checks those ids by identity, regardless of their
/// eventual sequence number.
public struct SyncCursor: Sendable, Hashable, Codable {
    /// Highest `server_seq` seen.
    public var highWatermark: Int
    /// Oldest transaction id still in flight as of the most recent read. Kept
    /// for bookkeeping/monotonicity only — never mixed into `effectiveFloor`.
    public var snapshotXmin: Int
    /// Ids seen at or above `snapshotXmin` on any page read so far, so a
    /// transport can ask for them again by identity even though their sequence
    /// number is below `highWatermark`. Accumulates across pages (unioned, never
    /// replaced) — a key still unresolved from an earlier page must not be
    /// forgotten just because a later page didn't mention it again.
    public var pendingKeys: Set<String>

    public static let start = SyncCursor(highWatermark: 0, snapshotXmin: 0, pendingKeys: [])

    public init(highWatermark: Int, snapshotXmin: Int, pendingKeys: Set<String> = []) {
        self.highWatermark = highWatermark
        self.snapshotXmin = snapshotXmin
        self.pendingKeys = pendingKeys
    }

    /// The `server_seq` a pull should start from — the watermark, and only the
    /// watermark. `pendingKeys` is the mechanism that catches a late commit;
    /// this floor never reaches into the xmin number space to approximate it.
    public var effectiveFloor: Int { highWatermark }

    /// Advances after a successfully applied page.
    ///
    /// The new snapshot must never move backwards: a later read seeing an older
    /// in-flight transaction would re-open a window already closed.
    public func advanced(
        toSeq seq: Int,
        snapshotXmin newXmin: Int,
        appliedKeys: [String]
    ) -> SyncCursor {
        SyncCursor(
            highWatermark: Swift.max(highWatermark, seq),
            snapshotXmin: Swift.max(snapshotXmin, newXmin),
            pendingKeys: pendingKeys.union(appliedKeys)
        )
    }
}

/// The seam the Supabase client plugs into (T1b). Kept behind a protocol so the
/// merge, ordering and cursor rules above stay testable with no server.
public protocol SyncTransport: Sendable {
    /// Records visible to this client at or after the cursor's floor.
    func pull(since cursor: SyncCursor, limit: Int) async throws -> SyncPage
    /// Pushes local changes. Returns the server's stamp (sequence *and*
    /// authoritative `updatedAt`) for each accepted record — the client
    /// replaces its provisional stamp with it (`SyncRecord.acknowledged(by:)`).
    func push(_ records: [SyncRecord]) async throws -> [RecordKey: ServerStamp]
}

public struct SyncPage: Sendable {
    public var records: [SyncRecord]
    public var highestSeq: Int
    public var snapshotXmin: Int
    public var hasMore: Bool

    public init(records: [SyncRecord], highestSeq: Int, snapshotXmin: Int, hasMore: Bool) {
        self.records = records; self.highestSeq = highestSeq
        self.snapshotXmin = snapshotXmin; self.hasMore = hasMore
    }
}
