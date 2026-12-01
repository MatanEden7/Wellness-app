import Testing
import Foundation
@testable import WellnessSync

@Suite("Outbox")
struct OutboxTests {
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
    func acknowledgeRemoves() throws {
        var outbox = Outbox()
        let r = rec(updated: 10)
        outbox.enqueue(r)
        let generation = try #require(outbox.due().first).generation
        outbox.acknowledge(r.key, serverSeq: 1, pushedGeneration: generation)
        #expect(outbox.isEmpty)
    }

    @Test("a row edited again mid-push is not dropped by the acknowledgement")
    func acknowledgeDoesNotDropNewerEdit() throws {
        var outbox = Outbox()
        let pushed = rec(updated: 10, payload: "sent")
        outbox.enqueue(pushed)
        let pushedGeneration = try #require(outbox.due().first).generation
        // User edits again before the ack lands.
        outbox.enqueue(rec(updated: 50, payload: "newer"))

        outbox.acknowledge(pushed.key, serverSeq: 1, pushedGeneration: pushedGeneration)

        #expect(outbox.count == 1)
        #expect(outbox.due().first?.record.payload == Data("newer".utf8))
    }

    @Test("a backward clock step does not make the ack drop a newer edit (SYNC-5)")
    func acknowledgeSurvivesBackwardClockStep() throws {
        var outbox = Outbox()
        outbox.enqueue(rec(updated: 100, payload: "sent"))
        let pushedGeneration = try #require(outbox.due().first).generation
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
        let now = at(1_000)

        outbox.fail(r.key, error: "offline", now: now)
        #expect(outbox.due(at: now).isEmpty)
        #expect(outbox.due(at: now.addingTimeInterval(10)).count == 1)
    }

    @Test("backoff is capped so a long outage still retries")
    func backoffIsCapped() {
        var outbox = Outbox()
        let r = rec(updated: 10)
        outbox.enqueue(r)
        let now = at(1_000)
        for _ in 0..<20 { outbox.fail(r.key, error: "offline", now: now) }
        // Capped at 5 minutes — without the cap this would be years.
        #expect(outbox.due(at: now.addingTimeInterval(301)).count == 1)
    }

    @Test("re-enqueuing after a failure clears the backoff — new content, not a retry")
    func reenqueueClearsBackoff() {
        var outbox = Outbox()
        let r = rec(updated: 10)
        outbox.enqueue(r)
        let now = at(1_000)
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
}
