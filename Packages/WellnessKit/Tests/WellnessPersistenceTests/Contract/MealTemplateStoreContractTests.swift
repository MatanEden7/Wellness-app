import Testing
import Foundation
import WellnessModels
import WellnessPersistence
import WellnessTestSupport

@Suite("MealTemplateStore contract")
struct MealTemplateStoreContractTests {

    private func titem(_ id: String, template: String = "t", food: String = "f", amount: Double = 1) -> MealTemplateItem {
        Fixture.mealTemplateItem(id: id, templateId: template, foodId: food, amount: amount)
    }

    @Test("insert stores the template with its items", arguments: StoreBackend.allCases)
    func insertRoundTrips(backend: StoreBackend) async throws {
        let templates = try backend.makeStores().mealTemplates
        let template = Fixture.mealTemplate(
            id: "t", name: "Breakfast: Eggs & Toast", description: "Eggs with toast",
            origin: .generated, isFavorite: true, slot: .breakfast,
            createdAt: at(2026, 1, 1), updatedAt: at(2026, 1, 2),
            items: [titem("i1", amount: 1.5), titem("i2", food: "g")])
        try await templates.insertMealTemplate(template)

        let stored = try #require(try await templates.mealTemplate(byId: "t"))
        #expect(stored.name == "Breakfast: Eggs & Toast")
        #expect(stored.description == "Eggs with toast")
        #expect(stored.origin == .generated)
        #expect(stored.isFavorite)
        #expect(stored.slot == .breakfast)
        #expect(stored.createdAt == at(2026, 1, 1))
        #expect(Set(stored.items) == Set(template.items))
        #expect(try await templates.allMealTemplates().map(\.id) == ["t"])
        #expect(try await templates.mealTemplate(byId: "missing") == nil)
    }

    @Test("insert of an existing id upserts instead of duplicating", arguments: StoreBackend.allCases)
    func insertUpserts(backend: StoreBackend) async throws {
        let templates = try backend.makeStores().mealTemplates
        try await templates.insertMealTemplate(Fixture.mealTemplate(id: "t", name: "Old", items: [titem("i")]))
        try await templates.insertMealTemplate(Fixture.mealTemplate(id: "t", name: "New", items: [titem("i")]))

        let all = try await templates.allMealTemplates()
        #expect(all.count == 1)
        #expect(all.first?.name == "New")
        #expect(try await templates.mealTemplateItems(byTemplateId: "t").count == 1)
    }

    @Test("update changes name and description but keeps origin, favorite, createdAt and items",
          arguments: StoreBackend.allCases)
    func updateKeepsProtectedFields(backend: StoreBackend) async throws {
        let templates = try backend.makeStores().mealTemplates
        let created = at(2026, 1, 1)
        try await templates.insertMealTemplate(Fixture.mealTemplate(
            id: "t", name: "Oats", origin: .generated, isFavorite: true, createdAt: created,
            items: [titem("i")]))

        // A caller rebuilding the model from scratch, with default origin and favorite.
        try await templates.updateMealTemplate(Fixture.mealTemplate(
            id: "t", name: "Oats+", description: "with berries", origin: .user, isFavorite: false,
            createdAt: at(2030, 1, 1)))

        let stored = try #require(try await templates.mealTemplate(byId: "t"))
        #expect(stored.name == "Oats+")
        #expect(stored.description == "with berries")
        #expect(stored.isFavorite)
        #expect(stored.origin == .generated)
        #expect(stored.createdAt == created)
        #expect(stored.items.map(\.id) == ["i"])
    }

    @Test("update of an id that does not exist stores nothing", arguments: StoreBackend.allCases)
    func updateOfMissingIsNoOp(backend: StoreBackend) async throws {
        let templates = try backend.makeStores().mealTemplates
        try await templates.updateMealTemplate(Fixture.mealTemplate(id: "ghost"))
        #expect(try await templates.allMealTemplates().isEmpty)
    }

    @Test("setMealTemplateFavorite stars and unstars without touching content", arguments: StoreBackend.allCases)
    func favoriteToggles(backend: StoreBackend) async throws {
        let templates = try backend.makeStores().mealTemplates
        try await templates.insertMealTemplate(Fixture.mealTemplate(id: "t", name: "Oats", origin: .generated))

        try await templates.setMealTemplateFavorite(id: "t", isFavorite: true)
        #expect(try await templates.mealTemplate(byId: "t")?.isFavorite == true)
        try await templates.setMealTemplateFavorite(id: "t", isFavorite: false)

        let stored = try #require(try await templates.mealTemplate(byId: "t"))
        #expect(stored.isFavorite == false)
        #expect(stored.name == "Oats")
        #expect(stored.origin == .generated)
    }

    @Test("delete hides the template from every read method and removes its items", arguments: StoreBackend.allCases)
    func deleteHidesTemplateAndChildren(backend: StoreBackend) async throws {
        let templates = try backend.makeStores().mealTemplates
        try await templates.insertMealTemplate(Fixture.mealTemplate(id: "gone", items: [titem("gi", template: "gone")]))
        try await templates.insertMealTemplate(Fixture.mealTemplate(id: "kept", items: [titem("ki", template: "kept")]))

        try await templates.deleteMealTemplate(id: "gone")

        #expect(try await templates.mealTemplate(byId: "gone") == nil)
        #expect(try await templates.allMealTemplates().map(\.id) == ["kept"])
        #expect(try await templates.mealTemplateItems(byTemplateId: "gone").isEmpty)
        #expect(try await templates.mealTemplateItems(byTemplateId: "kept").map(\.id) == ["ki"])
    }

    @Test("re-inserting a deleted template id revives it", arguments: StoreBackend.allCases)
    func reinsertRevives(backend: StoreBackend) async throws {
        let templates = try backend.makeStores().mealTemplates
        try await templates.insertMealTemplate(Fixture.mealTemplate(id: "t", name: "A"))
        try await templates.deleteMealTemplate(id: "t")
        try await templates.insertMealTemplate(Fixture.mealTemplate(id: "t", name: "B"))

        #expect(try await templates.allMealTemplates().map(\.name) == ["B"])
    }

    @Test("item methods add, rewrite and remove one item; the template carries the result",
          arguments: StoreBackend.allCases)
    func itemLifecycle(backend: StoreBackend) async throws {
        let templates = try backend.makeStores().mealTemplates
        try await templates.insertMealTemplate(Fixture.mealTemplate(id: "t", items: [titem("i1", amount: 1)]))
        try await templates.insertMealTemplate(Fixture.mealTemplate(id: "other", items: [titem("o1", template: "other")]))

        try await templates.insertMealTemplateItem(titem("i2", amount: 2))
        #expect(try await templates.mealTemplateItems(byTemplateId: "t").map(\.id).sorted() == ["i1", "i2"])

        try await templates.updateMealTemplateItem(titem("i1", amount: 3.5))
        let items = try await templates.mealTemplateItems(byTemplateId: "t")
        #expect(items.first { $0.id == "i1" }?.amount == 3.5)
        #expect(items.first { $0.id == "i2" }?.amount == 2)

        try await templates.deleteMealTemplateItem(id: "i1")
        #expect(try await templates.mealTemplateItems(byTemplateId: "t").map(\.id) == ["i2"])
        #expect(try await templates.mealTemplate(byId: "t")?.items.map(\.id) == ["i2"])
        // The other template is untouched.
        #expect(try await templates.mealTemplateItems(byTemplateId: "other").map(\.id) == ["o1"])
    }

    @Test("insertMealTemplateItem of an existing id upserts; updating a missing item stores nothing",
          arguments: StoreBackend.allCases)
    func itemUpsertAndMissingUpdate(backend: StoreBackend) async throws {
        let templates = try backend.makeStores().mealTemplates
        try await templates.insertMealTemplate(Fixture.mealTemplate(id: "t", items: [titem("i", amount: 1)]))
        try await templates.insertMealTemplateItem(titem("i", amount: 9))
        try await templates.updateMealTemplateItem(titem("ghost"))

        let items = try await templates.mealTemplateItems(byTemplateId: "t")
        #expect(items.map(\.id) == ["i"])
        #expect(items.first?.amount == 9)
    }
}
