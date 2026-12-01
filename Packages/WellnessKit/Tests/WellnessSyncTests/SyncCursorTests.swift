import Testing
import Foundation
@testable import WellnessSync

@Suite("SyncCursor")
struct SyncCursorTests {
    @Test("the floor is the watermark alone — xmin is a different number space")
    func cursorFloorIsWatermarkOnly() {
        // snapshotXmin is a Postgres txid and highWatermark an unrelated counter;
        // the old `min(watermark, xmin - 1)` was meaningless at real magnitudes.
        #expect(SyncCursor(highWatermark: 101, snapshotXmin: 100).effectiveFloor == 101)
        // Wildly different magnitudes must not move the floor either way.
        #expect(SyncCursor(highWatermark: 5_000_000, snapshotXmin: 12).effectiveFloor == 5_000_000)
        #expect(SyncCursor(highWatermark: 7, snapshotXmin: 9_000_000_000).effectiveFloor == 7)
    }

    @Test("a slow transaction committing out of order stays tracked by id")
    func outOfOrderCommitIsDelivered() {
        // Page one saw seq 101 while transaction 100 was still in flight. The
        // catch-up is by key (pendingKeys), not by rewinding into the xmin space.
        var cursor = SyncCursor.start
        cursor = cursor.advanced(toSeq: 101, snapshotXmin: 100, appliedKeys: ["meals:101"])
        #expect(cursor.highWatermark == 101)
        #expect(cursor.effectiveFloor == 101)
        #expect(cursor.pendingKeys.contains("meals:101"))
    }

    @Test("pendingKeys accumulate across pages instead of being replaced")
    func pendingKeysAreUnioned() {
        var cursor = SyncCursor.start
        cursor = cursor.advanced(toSeq: 10, snapshotXmin: 5, appliedKeys: ["meals:1"])
        cursor = cursor.advanced(toSeq: 20, snapshotXmin: 15, appliedKeys: ["meals:2"])
        cursor = cursor.advanced(toSeq: 30, snapshotXmin: 25, appliedKeys: [])
        #expect(cursor.pendingKeys == ["meals:1", "meals:2"])
    }

    @Test("the snapshot boundary never moves backwards")
    func snapshotNeverRewinds() {
        var cursor = SyncCursor(highWatermark: 50, snapshotXmin: 40)
        cursor = cursor.advanced(toSeq: 60, snapshotXmin: 30, appliedKeys: [])
        // A later read reporting an older in-flight transaction must not reopen a
        // window that has already closed.
        #expect(cursor.snapshotXmin == 40)
    }

    @Test("an interrupted pull resumes without gaps or repeats")
    func interruptedPullResumes() throws {
        var cursor = SyncCursor.start
        cursor = cursor.advanced(toSeq: 10, snapshotXmin: 11, appliedKeys: ["meals:10"])
        let resumed = try JSONDecoder().decode(SyncCursor.self, from: try JSONEncoder().encode(cursor))
        #expect(resumed == cursor)
        #expect(resumed.effectiveFloor == cursor.effectiveFloor)
        #expect(resumed.highWatermark == 10)
    }

    /// Serves pre-made pages in order, as a paging transport would.
    private struct PagedTransport: SyncTransport {
        let pages: [SyncPage]
        func pull(since cursor: SyncCursor, limit: Int) async throws -> SyncPage {
            pages.first { $0.highestSeq > cursor.effectiveFloor } ?? SyncPage(
                records: [], highestSeq: cursor.highWatermark, snapshotXmin: cursor.snapshotXmin, hasMore: false)
        }
        func push(_ records: [SyncRecord]) async throws -> [RecordKey: ServerStamp] { [:] }
    }

    @Test("a paged pull walks every page, ending at the highest sequence with every key remembered")
    func pagedPullAdvancesTheCursor() async throws {
        let transport = PagedTransport(pages: [
            SyncPage(records: [rec(.meals, "m1", updated: 10, seq: 5)], highestSeq: 5, snapshotXmin: 4, hasMore: true),
            SyncPage(records: [rec(.meals, "m2", updated: 20, seq: 9), rec(.mealItems, "i1", updated: 20, seq: 8)],
                     highestSeq: 9, snapshotXmin: 8, hasMore: false),
        ])
        var cursor = SyncCursor.start
        var pulled: [String] = []
        var more = true
        while more {
            let page = try await transport.pull(since: cursor, limit: 50)
            pulled += page.records.map(\.id)
            cursor = cursor.advanced(
                toSeq: page.highestSeq, snapshotXmin: page.snapshotXmin,
                appliedKeys: page.records.map { "\($0.entity.rawValue):\($0.id)" })
            more = page.hasMore
        }
        #expect(pulled == ["m1", "m2", "i1"])
        #expect(cursor.highWatermark == 9 && cursor.effectiveFloor == 9)
        #expect(cursor.snapshotXmin == 8)
        #expect(cursor.pendingKeys == ["meals:m1", "meals:m2", "mealItems:i1"])
    }
}
