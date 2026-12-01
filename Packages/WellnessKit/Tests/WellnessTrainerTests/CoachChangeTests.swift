import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessTrainer
import WellnessSync

@Suite("Coach changes")
struct CoachChangeTests {
    private func change(
        _ id: String = "c1", target: String = "m1",
        mandatory: Bool = false, deliver: TimeInterval = 100,
        before: String? = "old", after: String? = "new",
        status: CoachChangeStatus = .pending
    ) -> CoachChange {
        CoachChange(
            id: id, linkId: "l1", entity: .scheduledEvents, targetId: target,
            before: before.map { Data($0.utf8) }, after: after.map { Data($0.utf8) },
            isMandatory: mandatory, deliverAt: at(deliver), status: status
        )
    }

    @Test("a scheduled change is not due before its time")
    func scheduledChangeNotDueEarly() {
        let c = change(deliver: 100)
        #expect(CoachChangeScheduler.due([c], now: at(50)).isEmpty)
        #expect(CoachChangeScheduler.due([c], now: at(100)).count == 1)
    }

    @Test("applying is idempotent — a cron re-run does not double-apply")
    func applyIsIdempotent() {
        let c = change()
        let once = CoachChangeScheduler.apply(c, at: at(200))
        let twice = CoachChangeScheduler.apply(once, at: at(300))
        #expect(once.appliedAt == at(200))
        #expect(twice.appliedAt == at(200))
        #expect(twice.status == .applied)
    }

    @Test("a mandatory change exposes no undo path at the model level")
    func mandatoryHasNoUndo() {
        #expect(!change(mandatory: true).canBeUndoneByTrainee)
        #expect(change(mandatory: false).canBeUndoneByTrainee)
    }

    @Test("a second edit to one target supersedes the first")
    func secondEditSupersedes() {
        var set = ChangeSet()
        set.stage(change("c1", after: "first"))
        set.stage(change("c2", after: "second"))
        #expect(set.count == 1)
        #expect(set.pending[0].after == Data("second".utf8))
    }

    @Test("superseding keeps the superseded record rather than discarding it (§10)")
    func supersededRecordIsKept() {
        var set = ChangeSet()
        set.stage(change("c1", after: "first"))
        set.stage(change("c2", after: "second"))
        #expect(set.changes.count == 2)
        #expect(set.changes.first { $0.status == .superseded }?.after == Data("first".utf8))
        #expect(set.changes.first { $0.status == .superseded }?.id == "c1")
        #expect(set.pending.map(\.id) == ["c2"])
    }

    @Test("cancelling the live edit leaves the superseded history alone")
    func cancelKeepsHistory() {
        var set = ChangeSet()
        set.stage(change("c1", after: "first"))
        set.stage(change("c2", after: "second"))
        set.cancel(targetId: "m1", entity: .scheduledEvents)
        #expect(set.isEmpty)
        #expect(set.changes.map(\.status) == [.superseded])
    }

    @Test("superseding preserves the original before-state")
    func supersedeKeepsOriginalBefore() {
        // The trainee should see the net change from where they actually were, not
        // from an intermediate the trainer passed through while editing.
        var set = ChangeSet()
        set.stage(change("c1", before: "original", after: "draft"))
        set.stage(change("c2", before: "draft", after: "final"))
        #expect(set.pending[0].before == Data("original".utf8))
        #expect(set.pending[0].after == Data("final".utf8))
    }

    @Test("edits to different targets both survive")
    func differentTargetsCoexist() {
        var set = ChangeSet()
        set.stage(change("c1", target: "m1"))
        set.stage(change("c2", target: "m2"))
        #expect(set.count == 2)
    }

    @Test("cancelling a staged change leaves no trace")
    func cancelLeavesNoTrace() {
        var set = ChangeSet()
        set.stage(change(target: "m1"))
        set.cancel(targetId: "m1", entity: .scheduledEvents)
        #expect(set.isEmpty)
    }

    @Test("one delivery decision applies to the whole set")
    func deliveryAppliesToSet() {
        var set = ChangeSet()
        set.stage(change("c1", target: "m1"))
        set.stage(change("c2", target: "m2"))
        let sent = set.withDelivery(mandatory: true, at: at(500))
        #expect(sent.changes.allSatisfy { $0.isMandatory && $0.deliverAt == at(500) })
    }

    @Test("the trainer sees their own undelivered edit; a re-read does not lose it")
    func overlayShowsPendingToTrainer() {
        let key = RecordKey(entity: .scheduledEvents, id: "m1")
        let base = [key: Data("trainee's current".utf8)]
        let overlaid = CoachChangeScheduler.overlay(
            base: base, pending: [change(target: "m1", deliver: 500)], now: at(100)
        )
        #expect(overlaid[key] == Data("new".utf8))
    }

    @Test("a due-but-unapplied change stays in the trainer's view until it is applied (TR-2)")
    func overlayPersistsUntilApplied() {
        let key = RecordKey(entity: .scheduledEvents, id: "m1")
        let base = [key: Data("mirror".utf8)]
        let due = change(target: "m1", deliver: 100)
        // deliverAt has passed, but nothing has applied it: it must not vanish.
        #expect(CoachChangeScheduler.overlay(base: base, pending: [due], now: at(200))[key]
                == Data("new".utf8))
        // Only the scheduler flipping it to .applied hands the view back to the mirror.
        let applied = CoachChangeScheduler.apply(due, at: at(200))
        #expect(CoachChangeScheduler.overlay(base: base, pending: [applied], now: at(200))[key]
                == Data("mirror".utf8))
    }

    @Test("a send-now change (deliverAt == now) is overlaid")
    func sendNowChangeIsOverlaid() {
        let key = RecordKey(entity: .scheduledEvents, id: "m1")
        let overlaid = CoachChangeScheduler.overlay(
            base: [key: Data("mirror".utf8)], pending: [change(target: "m1", deliver: 100)], now: at(100))
        #expect(overlaid[key] == Data("new".utf8))
    }

    @Test("pending changes to one target apply in deliverAt order, not array order", arguments: [false, true])
    func overlayOrdersByDeliverAt(reversed: Bool) {
        let key = RecordKey(entity: .scheduledEvents, id: "m1")
        let early = change("c1", target: "m1", deliver: 100, after: "early")
        let late = change("c2", target: "m1", deliver: 900, after: "late")
        let input = reversed ? [late, early] : [early, late]
        #expect(CoachChangeScheduler.overlay(base: [:], pending: input, now: at(50))[key]
                == Data("late".utf8))
    }

    @Test("a staged deletion removes the row from the trainer's view (§3.3)")
    func stagedDeletionOverlay() {
        let key = RecordKey(entity: .scheduledEvents, id: "m1")
        let deletion = change(target: "m1", after: nil)
        #expect(deletion.after == nil)
        #expect(CoachChangeScheduler.overlay(
            base: [key: Data("existing".utf8)], pending: [deletion], now: at(0))[key] == nil)
    }

    @Test("cancelling restores the trainer's view to the trainee's real data")
    func cancellingClearsOverlay() {
        let key = RecordKey(entity: .scheduledEvents, id: "m1")
        let base = [key: Data("real".utf8)]
        #expect(CoachChangeScheduler.overlay(base: base, pending: [], now: at(0))[key]
                == Data("real".utf8))
    }

    @Test("pending targets are identifiable so the composer can mark them")
    func pendingTargetsAreMarked() {
        let key = RecordKey(entity: .scheduledEvents, id: "m1")
        let pending = [change(target: "m1", deliver: 500)]
        #expect(CoachChangeScheduler.isPending(key, in: pending, now: at(100)))
        // Past deliverAt but not yet applied: still pending (TR-2).
        #expect(CoachChangeScheduler.isPending(key, in: pending, now: at(600)))
        let applied = pending.map { CoachChangeScheduler.apply($0, at: at(600)) }
        #expect(!CoachChangeScheduler.isPending(key, in: applied, now: at(600)))
    }
}
