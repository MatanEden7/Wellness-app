import Testing
import Foundation
import SwiftData
import WellnessModels
import WellnessTestSupport
@testable import WellnessPersistence

/// The store must stay switchable to iCloud (docs/ICLOUD_SYNC.md). CloudKit
/// refuses to open a store that breaks these rules, and only at launch on a real
/// device with the capability on — so they are checked here, on every change.
@Suite("iCloud readiness")
struct CloudKitSchemaTests {
    private let schema = WellnessContainer.schema

    @Test("no unique constraints")
    func noUniqueConstraints() {
        let offending = schema.entities.filter { !$0.uniquenessConstraints.isEmpty }.map(\.name)
        #expect(offending.isEmpty, "CloudKit can't enforce uniqueness: \(offending)")
        let uniqueAttributes = schema.entities.flatMap { e in
            e.attributes.filter(\.isUnique).map { "\(e.name).\($0.name)" }
        }
        #expect(uniqueAttributes.isEmpty, "@Attribute(.unique) on: \(uniqueAttributes)")
    }

    @Test("every attribute is optional or has a default")
    func everyAttributeOptionalOrDefaulted() {
        let offending = schema.entities.flatMap { e in
            e.attributes.filter { !$0.isOptional && $0.defaultValue == nil }.map { "\(e.name).\($0.name)" }
        }
        #expect(offending.isEmpty, "Needs `= default` or `?`: \(offending)")
    }

    @Test("no relationships (rows reference each other by id)")
    func noRelationships() {
        let offending = schema.entities.filter { !$0.relationships.isEmpty }.map(\.name)
        #expect(offending.isEmpty, "A relationship must be optional with an inverse for CloudKit: \(offending)")
    }
}

@Suite("Duplicate cleanup after sync")
struct DeduplicateTests {
    @Test("copies of one id collapse to the newest write; distinct ids are untouched")
    func newestCopyWins() async throws {
        let container = try WellnessContainer.create(inMemory: true)
        let context = ModelContext(container)
        let older = SDMeal(Fixture.meal(id: "m", name: "Older"))
        older.syncUpdatedAt = at(2026, 3, 1)
        let newer = SDMeal(Fixture.meal(id: "m", name: "Newer"))
        newer.syncUpdatedAt = at(2026, 3, 2)
        let other = SDMeal(Fixture.meal(id: "other", name: "Other"))
        [older, newer, other].forEach(context.insert)
        try context.save()

        let store = SwiftDataStore(modelContainer: container)
        #expect(try await store.deduplicate() == 1)
        #expect(Set(try await store.allMeals().map(\.name)) == ["Newer", "Other"])
        #expect(try await store.deduplicate() == 0)
    }
}
