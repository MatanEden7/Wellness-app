import Foundation
@testable import WellnessSync

// Fixtures shared by the sync tests.

/// An arbitrary fixed instant; the sync tests only need offsets from one another.
let t0 = Date(timeIntervalSince1970: 1_700_000_000)
func at(_ offset: TimeInterval) -> Date { t0.addingTimeInterval(offset) }

func rec(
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
