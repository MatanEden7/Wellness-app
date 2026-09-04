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
public struct SyncCursor: Sendable, Hashable, Codable {
    /// Highest `server_seq` seen.
    public var highWatermark: Int
    /// Oldest transaction id still in flight as of that read. Records written by
    /// transactions at or above this may not have been visible yet.
    public var snapshotXmin: Int
    /// Ids seen at or above `snapshotXmin`, so re-reading them is idempotent
    /// rather than duplicative.
    public var pendingKeys: Set<String>

    public static let start = SyncCursor(highWatermark: 0, snapshotXmin: 0, pendingKeys: [])

    public init(highWatermark: Int, snapshotXmin: Int, pendingKeys: Set<String> = []) {
        self.highWatermark = highWatermark
        self.snapshotXmin = snapshotXmin
        self.pendingKeys = pendingKeys
    }

    /// The `server_seq` a pull should start from. Rewinds to the snapshot
    /// boundary rather than trusting the watermark, which is exactly the step
    /// that prevents the lost-write bug.
    public var effectiveFloor: Int {
        min(highWatermark, snapshotXmin > 0 ? snapshotXmin - 1 : highWatermark)
    }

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
            pendingKeys: Set(appliedKeys)
        )
    }
}

/// The seam the Supabase client plugs into (T1b). Kept behind a protocol so the
/// merge, ordering and cursor rules above stay testable with no server.
public protocol SyncTransport: Sendable {
    /// Records visible to this client at or after the cursor's floor.
    func pull(since cursor: SyncCursor, limit: Int) async throws -> SyncPage
    /// Pushes local changes. Returns the server's assigned sequences.
    func push(_ records: [SyncRecord]) async throws -> [RecordKey: Int]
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
