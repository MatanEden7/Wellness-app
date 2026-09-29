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
    let generation = try! #require(outbox.due().first).generation
    outbox.acknowledge(r.key, serverSeq: 1, pushedGeneration: generation)
    #expect(outbox.isEmpty)
}

@Test("a row edited again mid-push is not dropped by the acknowledgement")
func acknowledgeDoesNotDropNewerEdit() {
    var outbox = Outbox()
    let pushed = rec(updated: 10, payload: "sent")
    outbox.enqueue(pushed)
    let pushedGeneration = try! #require(outbox.due().first).generation
    // User edits again before the ack lands.
    outbox.enqueue(rec(updated: 50, payload: "newer"))

    outbox.acknowledge(pushed.key, serverSeq: 1, pushedGeneration: pushedGeneration)

    #expect(outbox.count == 1)
    #expect(outbox.due().first?.record.payload == Data("newer".utf8))
}

@Test("a backward clock step does not make the ack drop a newer edit (SYNC-5)")
func acknowledgeSurvivesBackwardClockStep() {
    var outbox = Outbox()
    outbox.enqueue(rec(updated: 100, payload: "sent"))
    let pushedGeneration = try! #require(outbox.due().first).generation
    // The clock stepped back before the second edit: its updatedAt is EARLIER
    // than what was pushed. A date comparison would have dropped it.
    outbox.enqueue(rec(updated: 10, payload: "newer-after-clock-step"))

    outbox.acknowledge(RecordKey(entity: .meals, id: "r1"), serverSeq: 1,
                       pushedGeneration: pushedGeneration)

    #expect(outbox.count == 1)
    #expect(outbox.due().first?.record.payload == Data("newer-after-clock-step".utf8))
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

// MARK: - Regression: timestamps, tiebreak, tombstone order

@Test("a device's own echo does not lose last-write-wins to sub-microsecond noise (SYNC-2)")
func ownEchoDoesNotEndlesslyRepush() {
    // Postgres keeps microseconds. Locally the same edit carries ~200ns more.
    let echoed = Date(timeIntervalSince1970: 1_700_000_000.123456)
    let local = SyncRecord(
        entity: .meals, id: "m1", ownerId: "u1",
        updatedAt: echoed.addingTimeInterval(0.0000002),
        occurredOn: at(0), payload: Data("p".utf8)
    )
    let incoming = SyncRecord(
        entity: .meals, id: "m1", ownerId: "u1", updatedAt: echoed,
        serverSeq: 42, occurredOn: at(0), payload: Data("p".utf8)
    )
    #expect(local.updatedAt == incoming.updatedAt)
    // Tie -> the server-acknowledged copy wins; the device stops re-pushing.
    #expect(MergeResolver.resolve(incoming: incoming, local: local).outcome
            == .acceptIncoming(incoming))
}

@Test("all envelope dates are normalised to microseconds")
func envelopeDatesAreMicrosecondPrecision() {
    let noisy = Date(timeIntervalSince1970: 1_700_000_000.1234562)
    let r = SyncRecord(entity: .meals, id: "m", ownerId: "u", updatedAt: noisy,
                       deletedAt: noisy, occurredOn: noisy, payload: Data())
    let expected = Date(timeIntervalSince1970: 1_700_000_000.123456)
    #expect(r.updatedAt == expected)
    #expect(r.deletedAt == expected)
    #expect(r.occurredOn == expected)
}

@Test("a parent tombstone never applies before its child's tombstone (SYNC-3)")
func childTombstoneAppliesBeforeParentTombstone() {
    let batch = [
        rec(.meals, "m1", updated: 10, deleted: 10),
        rec(.mealItems, "i1", updated: 10, deleted: 10),
    ]
    let ordered = SyncDependencyOrder.applyOrder(batch).map(\.entity)
    #expect(ordered.firstIndex(of: .mealItems)! < ordered.firstIndex(of: .meals)!)
}

@Test("creates still apply parent-first when tombstones share the batch")
func createsStayParentFirstAmongTombstones() {
    let batch = [
        rec(.mealItems, "i-new", updated: 10),
        rec(.meals, "m-new", updated: 10),
        rec(.meals, "m-old", updated: 10, deleted: 10),
        rec(.mealItems, "i-old", updated: 10, deleted: 10),
    ]
    let ordered = SyncDependencyOrder.applyOrder(batch)
    let idx = { (id: String) in ordered.firstIndex { $0.id == id }! }
    #expect(idx("m-new") < idx("i-new"))
    #expect(idx("i-old") < idx("m-old"))
}

@Test("the tiebreak is antisymmetric when only non-payload fields differ (SYNC-4)")
func tiebreakSeesEveryField() {
    let alive = rec(updated: 100, payload: "same")
    func variant(deleted: TimeInterval? = nil, origin: RecordOrigin = .selfAuthored,
                 owner: String = "u1", occurred: TimeInterval = 0) -> SyncRecord {
        SyncRecord(entity: alive.entity, id: alive.id, ownerId: owner,
                   updatedAt: alive.updatedAt, deletedAt: deleted.map(at),
                   origin: origin, occurredOn: at(occurred), payload: alive.payload)
    }
    for other in [variant(deleted: 50), variant(origin: .coach),
                  variant(owner: "u2"), variant(occurred: 9)] {
        #expect(MergeResolver.wins(alive, over: other) != MergeResolver.wins(other, over: alive))
    }
}

// MARK: - Server-stamped time (SYN-C)

@Test("a fast device clock is corrected by the learned skew, not trusted")
func skewedClockIsCorrectedToServerTime() {
    // The device believes it is a day ahead of the server.
    let serverNow = at(1_000)
    let deviceNow = serverNow.addingTimeInterval(86_400)
    var clock = SyncClock()
    clock.observe(serverTime: serverNow, deviceTime: deviceNow)

    let local = clock.localRecord(
        entity: .meals, id: "m1", ownerId: "u1", deviceNow: deviceNow,
        occurredOn: at(0), payload: Data("mine".utf8)
    )
    #expect(local.updatedAt == serverNow)              // server time
    #expect(local.clientUpdatedAt == deviceNow)        // raw reading kept as context

    // A genuinely newer edit from another device now beats it, which the
    // uncorrected clock (a day in the future) would have prevented forever.
    let theirs = rec(updated: 1_500, seq: 8, payload: "theirs")
    #expect(MergeResolver.resolve(incoming: theirs, local: local).outcome
            == .acceptIncoming(theirs))
}

@Test("the server's stamp replaces the provisional one on acknowledgement")
func serverStampIsAuthoritative() {
    let deviceNow = at(50_000)                          // wildly wrong clock
    let local = SyncRecord(entity: .meals, id: "m1", ownerId: "u1",
                           updatedAt: deviceNow, occurredOn: at(0), payload: Data("p".utf8))
    let acked = local.acknowledged(by: ServerStamp(serverSeq: 9, updatedAt: at(100)))
    #expect(acked.updatedAt == at(100))
    #expect(acked.serverSeq == 9)
    #expect(acked.clientUpdatedAt == deviceNow)
}

@Test("clientUpdatedAt never outranks updatedAt or serverSeq")
func clientClockOnlyBreaksFullTies() {
    func r(client: TimeInterval, seq: Int) -> SyncRecord {
        SyncRecord(entity: .meals, id: "m1", ownerId: "u1", updatedAt: at(100),
                   serverSeq: seq, occurredOn: at(0), payload: Data("p".utf8),
                   clientUpdatedAt: at(client))
    }
    // Higher seq wins even though its device clock reads far earlier.
    #expect(MergeResolver.wins(r(client: 1, seq: 9), over: r(client: 99_999, seq: 3)))
    // Same stamp and seq: the device reading breaks the tie, antisymmetrically.
    let a = r(client: 5, seq: 4), b = r(client: 6, seq: 4)
    #expect(MergeResolver.wins(a, over: b) != MergeResolver.wins(b, over: a))
}

@Test("records persisted without clientUpdatedAt still decode")
func legacyRecordDecodes() throws {
    let json = #"{"entity":"meals","id":"m1","ownerId":"u1","updatedAt":700000000,"origin":"self","occurredOn":700000000,"payload":"cA=="}"#
    let r = try JSONDecoder().decode(SyncRecord.self, from: Data(json.utf8))
    #expect(r.clientUpdatedAt == r.updatedAt)
}
