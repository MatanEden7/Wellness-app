import Foundation

/// Batches apply parents before children, and tombstone children before
/// parents. §2.6.
///
/// A `mealItem` arriving before its `meal` is an orphan — it renders as a
/// phantom entry or fails outright. Nothing about the wire order guarantees
/// parents come first, so ordering is imposed here rather than hoped for.
public enum SyncDependencyOrder {

    /// Parents first. Within a tier, tombstones last so a delete never lands
    /// before a create it should follow.
    static let applyTiers: [[SyncEntity]] = [
        [.userProfiles, .planSettings, .customFoods, .customExercises],
        [.meals, .mealTemplates, .workoutTemplates, .workoutSessions,
         .sleepEntries, .bodyWeights, .scheduledEvents],
        [.mealItems, .mealTemplateItems, .templateExercises, .sessionSets],
    ]

    static func tierIndex(of entity: SyncEntity) -> Int {
        applyTiers.firstIndex { $0.contains(entity) } ?? applyTiers.count
    }

    /// Orders records for application: creates/updates first, parents before
    /// children; then tombstones, children before parents, so a parent's delete
    /// never lands ahead of its child's (§2.6, SYNC-3). Partitioning by
    /// tombstone first keeps the comparator a strict weak order.
    public static func applyOrder(_ records: [SyncRecord]) -> [SyncRecord] {
        records.enumerated().sorted { a, b in
            if a.element.isTombstone != b.element.isTombstone {
                return !a.element.isTombstone
            }
            let ta = tierIndex(of: a.element.entity)
            let tb = tierIndex(of: b.element.entity)
            if ta != tb {
                return a.element.isTombstone ? ta > tb : ta < tb
            }
            return a.offset < b.offset   // stable
        }.map(\.element)
    }

    /// Orders records for deletion: children before parents — the mirror image.
    public static func deleteOrder(_ records: [SyncRecord]) -> [SyncRecord] {
        applyOrder(records).reversed()
    }

    /// Drops children whose parent is absent from both the batch and the store.
    ///
    /// Needed because a parent can be filtered out by a link's visibility floor
    /// (D16) while its child is not — the child would otherwise be stored as a
    /// permanent orphan, and a trainer would see half a meal.
    public static func dropOrphans(
        _ records: [SyncRecord],
        parentExistsLocally: (RecordKey) -> Bool,
        parentId: (SyncRecord) -> String?
    ) -> (kept: [SyncRecord], dropped: [SyncRecord]) {
        let liveKeys = Set(
            records.filter { !$0.isTombstone }.map(\.key)
        )
        var kept: [SyncRecord] = []
        var dropped: [SyncRecord] = []

        for record in records {
            guard let parentEntity = record.entity.parent else {
                kept.append(record); continue
            }
            // A tombstone needs no parent — deleting an orphan is harmless and
            // dropping it would strand the row forever.
            guard !record.isTombstone else {
                kept.append(record); continue
            }
            guard let pid = parentId(record) else {
                dropped.append(record); continue
            }
            let parentKey = RecordKey(entity: parentEntity, id: pid)
            if liveKeys.contains(parentKey) || parentExistsLocally(parentKey) {
                kept.append(record)
            } else {
                dropped.append(record)
            }
        }
        return (kept, dropped)
    }
}
