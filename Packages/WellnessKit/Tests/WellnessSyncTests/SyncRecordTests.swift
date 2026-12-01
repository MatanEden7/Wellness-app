import Testing
import Foundation
@testable import WellnessSync

@Suite("SyncRecord")
struct SyncRecordTests {
    @Test("every parent/child pair declares both its parent and its id field", arguments: SyncEntity.allCases)
    func parentPairsAreComplete(_ entity: SyncEntity) {
        #expect((entity.parent == nil) == (entity.parentIdField == nil),
                "\(entity) declares one half of the parent relationship")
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

    @Test("records persisted without clientUpdatedAt still decode")
    func legacyRecordDecodes() throws {
        let json = #"{"entity":"meals","id":"m1","ownerId":"u1","updatedAt":700000000,"origin":"self","occurredOn":700000000,"payload":"cA=="}"#
        let r = try JSONDecoder().decode(SyncRecord.self, from: Data(json.utf8))
        #expect(r.clientUpdatedAt == r.updatedAt)
    }
}
