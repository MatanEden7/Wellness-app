import Testing
import Foundation
@testable import WellnessSync

// T1b's logic half. Every rule here fails *silently* in normal single-device
// use and only surfaces once two devices disagree, which is why they are
// pinned by tests rather than by care.

@Suite("MergeResolver")
struct MergeResolverTests {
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

    @Test("an overwritten local edit surfaces a conflict note carrying the loser")
    func conflictNoteCarriesLoser() throws {
        let local = rec(updated: 100, seq: nil, payload: "my version")
        let incoming = rec(updated: 200, seq: 12, payload: "their version")

        let r = MergeResolver.resolve(incoming: incoming, local: local)
        let note = try #require(r.conflict)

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

    @Test("when the local edit wins a collision, the note says the remote version lost")
    func localWinCarriesAConflictNote() throws {
        // Local is unacknowledged and newer; the incoming copy is the server's older one.
        let local = rec(updated: 300, seq: nil, payload: "mine")
        let incoming = rec(updated: 100, seq: 7, payload: "theirs")

        let r = MergeResolver.resolve(incoming: incoming, local: local)
        let note = try #require(r.conflict)

        #expect(r.outcome == .keepLocal(local))
        #expect(!note.localLost)
        #expect(note.overwritten == Data("theirs".utf8))
        #expect(note.winnerUpdatedAt == at(300) && note.loserUpdatedAt == at(100))
        #expect(note.key == local.key)
    }

    @Test("two devices racing to the same payload are not a conflict, whoever wins")
    func samePayloadIsNotAConflict() {
        let local = rec(updated: 100, seq: nil, payload: "same")
        #expect(MergeResolver.resolve(incoming: rec(updated: 200, seq: 3, payload: "same"), local: local).conflict == nil)
        #expect(MergeResolver.resolve(incoming: rec(updated: 50, seq: 3, payload: "same"), local: local).conflict == nil)
    }

    @Test("a batch resolves parents before children and collects every conflict")
    func batchResolvesInDependencyOrder() throws {
        let local = [RecordKey(entity: .meals, id: "m1"): rec(.meals, "m1", updated: 100, payload: "mine")]
        let theirsMeal = rec(.meals, "m1", updated: 200, seq: 5, payload: "theirs")
        let newItem = rec(.mealItems, "i1", updated: 10)

        let (results, conflicts) = MergeResolver.resolveBatch(incoming: [newItem, theirsMeal], local: local)

        #expect(results.map(\.outcome) == [.acceptIncoming(theirsMeal), .insert(newItem)],
                "the meal is applied before its item whatever the wire order")
        #expect(conflicts.count == 1)
        #expect(conflicts.first?.overwritten == Data("mine".utf8))
    }

    @Test("an empty batch resolves to nothing")
    func emptyBatch() {
        let (results, conflicts) = MergeResolver.resolveBatch(incoming: [], local: [:])
        #expect(results.isEmpty && conflicts.isEmpty)
    }
}
