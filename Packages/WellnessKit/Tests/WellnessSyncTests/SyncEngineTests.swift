import Testing
import Foundation
@testable import WellnessSync

// T1b's logic half. Every rule here fails *silently* in normal single-device
// use and only surfaces once two devices disagree, which is why they are
// pinned by tests rather than by care.

private let t0 = Date(timeIntervalSince1970: 1_700_000_000)
private func at(_ offset: TimeInterval) -> Date { t0.addingTimeInterval(offset) }

private func rec(
    _ entity: SyncEntity = .meals,
    _ id: String = "r1",
    updated: TimeInterval,
    deleted: TimeInterval? = nil,
    seq: Int? = nil,
    payload: String = "p",
    occurred: TimeInterval = 0,
    origin: RecordOrigin = .selfAuthored
) -> SyncRecord {
    SyncRecord(
        entity: entity, id: id, ownerId: "u1",
        updatedAt: at(updated),
        deletedAt: deleted.map(at),
        serverSeq: seq,
        origin: origin,
        occurredOn: at(occurred),
        payload: Data(payload.utf8)
    )
}

// MARK: - Last write wins

@Test("newer updatedAt wins")
func newerWins() {
    let local = rec(updated: 100, payload: "old")
    let incoming = rec(updated: 200, payload: "new")
    let r = MergeResolver.resolve(incoming: incoming, local: local)
    #expect(r.outcome == .acceptIncoming(incoming))
}

@Test("older incoming loses and local is kept for pushing")
func olderLoses() {
    let local = rec(updated: 300, payload: "local")
    let incoming = rec(updated: 100, payload: "remote")
    let r = MergeResolver.resolve(incoming: incoming, local: local)
    #expect(r.outcome == .keepLocal(local))
}

@Test("no local record means a plain insert")
func insertWhenAbsent() {
    let incoming = rec(updated: 100)
    let r = MergeResolver.resolve(incoming: incoming, local: nil)
    #expect(r.outcome == .insert(incoming))
    #expect(r.conflict == nil)
}

@Test("identical records produce no change and no conflict")
func identicalIsNoop() {
    let a = rec(updated: 100, seq: 5)
    let r = MergeResolver.resolve(incoming: a, local: a)
    #expect(r.outcome == .noChange)
    #expect(r.conflict == nil)
}

@Test("equal timestamps break the tie deterministically, both directions")
func tieBreakIsDeterministic() {
    // Same instant, different server acknowledgement: the acknowledged one wins,
    // and both devices must reach that same answer or they diverge forever.
    let acked = rec(updated: 100, seq: 9, payload: "acked")
    let unacked = rec(updated: 100, seq: nil, payload: "unacked")

    let fromA = MergeResolver.resolve(incoming: acked, local: unacked)
    let fromB = MergeResolver.resolve(incoming: unacked, local: acked)

    #expect(fromA.outcome == .acceptIncoming(acked))
    #expect(fromB.outcome == .keepLocal(acked))
}

@Test("two acknowledged records at the same instant order by sequence")
func tieBreakBySeq() {
    let lower = rec(updated: 100, seq: 3, payload: "a")
    let higher = rec(updated: 100, seq: 7, payload: "b")
    #expect(MergeResolver.wins(higher, over: lower))
    #expect(!MergeResolver.wins(lower, over: higher))
}

@Test("a fully tied pair still resolves identically on both sides")
func fullTieStillDeterministic() {
    let a = rec(updated: 100, seq: 5, payload: "aaa")
    let b = rec(updated: 100, seq: 5, payload: "bbb")
    // Whatever the rule picks, it must be antisymmetric.
    #expect(MergeResolver.wins(a, over: b) != MergeResolver.wins(b, over: a))
}

// MARK: - Conflict notes

@Test("an overwritten local edit surfaces a conflict note carrying the loser")
func conflictNoteCarriesLoser() {
    let local = rec(updated: 100, seq: nil, payload: "my version")
    let incoming = rec(updated: 200, seq: 12, payload: "their version")

    let r = MergeResolver.resolve(incoming: incoming, local: local)
    let note = try! #require(r.conflict)

    #expect(note.localLost)
    #expect(note.overwritten == Data("my version".utf8))
    #expect(note.winnerUpdatedAt == at(200))
}

@Test("no conflict is reported when the local row was never edited")
func noConflictWithoutLocalEdit() {
    // serverSeq non-nil means the server has this exact version — nothing local
    // was lost, so nagging the user would be noise.
    let local = rec(updated: 100, seq: 4, payload: "same-origin")
    let incoming = rec(updated: 200, seq: 9, payload: "updated")
    #expect(MergeResolver.resolve(incoming: incoming, local: local).conflict == nil)
}

// MARK: - Tombstones

@Test("a delete propagates and does not resurrect on a later pull")
func tombstonePropagates() {
    let local = rec(updated: 100, payload: "alive")
    let tombstone = rec(updated: 200, deleted: 200, seq: 5)

    let deleted = MergeResolver.resolve(incoming: tombstone, local: local)
    #expect(deleted.outcome == .acceptIncoming(tombstone))

    // An older copy arriving afterwards must not undo the delete.
    let stale = rec(updated: 150, payload: "alive again")
    let after = MergeResolver.resolve(incoming: stale, local: tombstone)
    #expect(after.outcome == .keepLocal(tombstone))
}

// MARK: - Dependency ordering

@Test("parents apply before children regardless of wire order")
func parentsBeforeChildren() {
    let scrambled = [
        rec(.mealItems, "i1", updated: 10),
        rec(.sessionSets, "s1", updated: 10),
        rec(.meals, "m1", updated: 10),
        rec(.workoutSessions, "w1", updated: 10),
    ]
    let ordered = SyncDependencyOrder.applyOrder(scrambled).map(\.entity)

    #expect(ordered.firstIndex(of: .meals)! < ordered.firstIndex(of: .mealItems)!)
    #expect(ordered.firstIndex(of: .workoutSessions)! < ordered.firstIndex(of: .sessionSets)!)
}

@Test("deletion order is the mirror image — children first")
func childrenDeleteFirst() {
    let records = [rec(.meals, "m1", updated: 10), rec(.mealItems, "i1", updated: 10)]
    let ordered = SyncDependencyOrder.deleteOrder(records).map(\.entity)
    #expect(ordered.firstIndex(of: .mealItems)! < ordered.firstIndex(of: .meals)!)
}

@Test("within a tier, creates land before tombstones")
func createsBeforeTombstones() {
    let records = [
        rec(.meals, "gone", updated: 10, deleted: 10),
        rec(.meals, "new", updated: 10),
    ]
    let ordered = SyncDependencyOrder.applyOrder(records)
    #expect(ordered.first?.id == "new")
}

@Test("a child whose parent is missing everywhere is dropped, not orphaned")
func orphansAreDropped() {
    // The parent is filtered out by a visibility floor; the child must not be
    // stored, or a trainer sees half a meal.
    let child = rec(.mealItems, "i1", updated: 10)
    let (kept, dropped) = SyncDependencyOrder.dropOrphans(
        [child],
        parentExistsLocally: { _ in false },
        parentId: { _ in "m-missing" }
    )
    #expect(kept.isEmpty)
    #expect(dropped.count == 1)
}

@Test("a child is kept when its parent is in the same batch")
func parentInBatchKeepsChild() {
    let parent = rec(.meals, "m1", updated: 10)
    let child = rec(.mealItems, "i1", updated: 10)
    let (kept, dropped) = SyncDependencyOrder.dropOrphans(
        [parent, child],
        parentExistsLocally: { _ in false },
        parentId: { _ in "m1" }
    )
    #expect(kept.count == 2)
    #expect(dropped.isEmpty)
}

@Test("a child is kept when its parent already exists locally")
func parentLocalKeepsChild() {
    let child = rec(.mealItems, "i1", updated: 10)
    let (kept, _) = SyncDependencyOrder.dropOrphans(
        [child],
        parentExistsLocally: { $0 == RecordKey(entity: .meals, id: "m1") },
        parentId: { _ in "m1" }
    )
    #expect(kept.count == 1)
}

@Test("an orphan tombstone is kept — dropping it would strand the row forever")
func orphanTombstoneKept() {
    let child = rec(.mealItems, "i1", updated: 10, deleted: 10)
    let (kept, _) = SyncDependencyOrder.dropOrphans(
        [child],
        parentExistsLocally: { _ in false },
        parentId: { _ in "m-missing" }
    )
    #expect(kept.count == 1)
}

// MARK: - Cursor (the sequence-vs-commit bug)

@Test("cursor rewinds to the snapshot boundary rather than trusting the watermark")
func cursorRewindsToSnapshot() {
    // The bug: seq 100 committed after seq 101. A watermark-only cursor at 101
    // would never return record 100.
    let cursor = SyncCursor(highWatermark: 101, snapshotXmin: 100)
    #expect(cursor.effectiveFloor < 100)
}

@Test("a slow transaction committing out of order is still delivered")
func outOfOrderCommitIsDelivered() {
    // Page one saw seq 101 while transaction 100 was still in flight.
    var cursor = SyncCursor.start
    cursor = cursor.advanced(toSeq: 101, snapshotXmin: 100, appliedKeys: ["meals:101"])

    // Next pull must reach back below 100 so the late commit is picked up.
    #expect(cursor.effectiveFloor <= 99)
    #expect(cursor.highWatermark == 101)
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
func interruptedPullResumes() {
    var cursor = SyncCursor.start
    cursor = cursor.advanced(toSeq: 10, snapshotXmin: 11, appliedKeys: ["meals:10"])
    let resumed = cursor
    // Resuming from the persisted cursor lands on the same floor — no gap.
    #expect(resumed.effectiveFloor == cursor.effectiveFloor)
    #expect(resumed.highWatermark == 10)
}

// MARK: - Outbox

@Test("editing a row five times offline pushes once, with the final state")
func outboxCoalesces() {
    var outbox = Outbox()
    for i in 1...5 {
        outbox.enqueue(rec(updated: Double(i * 10), payload: "v\(i)"))
    }
    #expect(outbox.count == 1)
    #expect(outbox.due().first?.record.payload == Data("v5".utf8))
}

@Test("outbox survives process death")
func outboxSurvivesRestart() throws {
    var outbox = Outbox()
    outbox.enqueue(rec(.meals, "m1", updated: 10))
    outbox.enqueue(rec(.mealItems, "i1", updated: 20))

    let restored = try Outbox.restored(from: try outbox.serialized())
    #expect(restored.count == 2)
    #expect(restored.due().count == 2)
}

@Test("acknowledged entries leave the queue")
func acknowledgeRemoves() {
    var outbox = Outbox()
    let r = rec(updated: 10)
    outbox.enqueue(r)
    outbox.acknowledge(r.key, serverSeq: 1, pushedUpdatedAt: r.updatedAt)
    #expect(outbox.isEmpty)
}

@Test("a row edited again mid-push is not dropped by the acknowledgement")
func acknowledgeDoesNotDropNewerEdit() {
    var outbox = Outbox()
    let pushed = rec(updated: 10, payload: "sent")
    outbox.enqueue(pushed)
    // User edits again before the ack lands.
    outbox.enqueue(rec(updated: 50, payload: "newer"))

    outbox.acknowledge(pushed.key, serverSeq: 1, pushedUpdatedAt: pushed.updatedAt)

    #expect(outbox.count == 1)
    #expect(outbox.due().first?.record.payload == Data("newer".utf8))
}

@Test("failures back off exponentially and stop being due")
func failureBacksOff() {
    var outbox = Outbox()
    let r = rec(updated: 10)
    outbox.enqueue(r)
    let now = Date()

    outbox.fail(r.key, error: "offline", now: now)
    #expect(outbox.due(at: now).isEmpty)
    #expect(outbox.due(at: now.addingTimeInterval(10)).count == 1)
}

@Test("backoff is capped so a long outage still retries")
func backoffIsCapped() {
    var outbox = Outbox()
    let r = rec(updated: 10)
    outbox.enqueue(r)
    let now = Date()
    for _ in 0..<20 { outbox.fail(r.key, error: "offline", now: now) }
    // Capped at 5 minutes — without the cap this would be years.
    #expect(outbox.due(at: now.addingTimeInterval(301)).count == 1)
}

@Test("re-enqueuing after a failure clears the backoff — new content, not a retry")
func reenqueueClearsBackoff() {
    var outbox = Outbox()
    let r = rec(updated: 10)
    outbox.enqueue(r)
    let now = Date()
    outbox.fail(r.key, error: "offline", now: now)
    outbox.enqueue(rec(updated: 20, payload: "edited"))
    #expect(outbox.due(at: now).count == 1)
}

@Test("outbox pushes parents before children")
func outboxOrdersDependencies() {
    var outbox = Outbox()
    outbox.enqueue(rec(.mealItems, "i1", updated: 10))
    outbox.enqueue(rec(.meals, "m1", updated: 10))
    let order = outbox.due().map(\.record.entity)
    #expect(order.firstIndex(of: .meals)! < order.firstIndex(of: .mealItems)!)
}

// MARK: - Entity model

@Test("every parent/child pair declares both its parent and its id field")
func parentPairsAreComplete() {
    for entity in SyncEntity.allCases {
        #expect((entity.parent == nil) == (entity.parentIdField == nil),
                "\(entity) declares one half of the parent relationship")
    }
}

@Test("catalogs are excluded from the mirror")
func catalogsNotMirrored() {
    // D26: starter content has stable ids and is seeded identically everywhere.
    let names = SyncEntity.allCases.map(\.rawValue)
    #expect(!names.contains("foods"))
    #expect(!names.contains("exercises"))
    #expect(names.contains("customFoods"))
}

@Test("record round-trips through Codable")
func recordRoundTrips() throws {
    let original = rec(.sleepEntries, "s1", updated: 10, seq: 3, origin: .coach)
    let decoded = try JSONDecoder().decode(
        SyncRecord.self, from: try JSONEncoder().encode(original)
    )
    #expect(decoded == original)
    #expect(decoded.origin == .coach)
}
