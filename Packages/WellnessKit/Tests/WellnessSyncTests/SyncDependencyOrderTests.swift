import Testing
import Foundation
@testable import WellnessSync

@Suite("SyncDependencyOrder")
struct SyncDependencyOrderTests {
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
}
