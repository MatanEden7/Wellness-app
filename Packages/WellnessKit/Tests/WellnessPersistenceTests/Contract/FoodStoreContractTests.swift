import Testing
import Foundation
import WellnessModels
import WellnessPersistence
import WellnessTestSupport

@Suite("FoodStore contract")
struct FoodStoreContractTests {

    @Test("insert stores every field and every read method finds it", arguments: StoreBackend.allCases)
    func insertRoundTrips(backend: StoreBackend) async throws {
        let foods = try backend.makeStores().foods
        let food = Fixture.food(
            id: "chicken", name: "Chicken Breast", brand: "Tnuva", unit: "100g",
            kcal: 165, protein: 31, carbs: 0, fat: 3.6,
            isStarter: true, tags: [.meat], category: .protein,
            createdAt: at(2026, 1, 1), updatedAt: at(2026, 1, 2))
        try await foods.insertFood(food)

        #expect(try await foods.food(byId: "chicken") == food)
        #expect(try await foods.allFoods() == [food])
        #expect(try await foods.food(byId: "missing") == nil)
    }

    @Test("barcode is stored and found; deleted foods and blank codes are not", arguments: StoreBackend.allCases)
    func barcodeLookup(backend: StoreBackend) async throws {
        let foods = try backend.makeStores().foods
        var milk = Fixture.food(id: "milk", name: "Milk 3%")
        milk.barcode = "7290004131074"
        var gone = Fixture.food(id: "gone", name: "Old yogurt")
        gone.barcode = "7290000000002"
        try await foods.insertFood(milk)
        try await foods.insertFood(gone)
        try await foods.insertFood(Fixture.food(id: "plain", name: "Plain"))
        try await foods.deleteFood(id: "gone")

        #expect(try await foods.food(byId: "milk")?.barcode == "7290004131074")
        #expect(try await foods.food(byBarcode: "7290004131074")?.id == "milk")
        #expect(try await foods.food(byBarcode: " 7290004131074 ")?.id == "milk")
        #expect(try await foods.food(byBarcode: "7290000000002") == nil)
        #expect(try await foods.food(byBarcode: "") == nil)
        #expect(try await foods.food(byBarcode: "123") == nil)
    }

    @Test("insert of an existing id upserts instead of duplicating", arguments: StoreBackend.allCases)
    func insertUpserts(backend: StoreBackend) async throws {
        let foods = try backend.makeStores().foods
        try await foods.insertFood(Fixture.food(id: "f", name: "Old"))
        try await foods.insertFood(Fixture.food(id: "f", name: "New", kcal: 99))

        let all = try await foods.allFoods()
        #expect(all.count == 1)
        #expect(all.first?.name == "New")
        #expect(all.first?.kcalPerUnit == 99)
    }

    @Test("update rewrites the stored content", arguments: StoreBackend.allCases)
    func updateRewrites(backend: StoreBackend) async throws {
        let foods = try backend.makeStores().foods
        let food = Fixture.food(id: "f", name: "Chicken Breast", kcal: 165)
        try await foods.insertFood(food)

        var edited = food
        edited.name = "Turkey Breast"
        edited.kcalPerUnit = 135
        try await foods.updateFood(edited)

        let stored = try await foods.food(byId: "f")
        #expect(stored?.name == "Turkey Breast")
        #expect(stored?.kcalPerUnit == 135)
        #expect(try await foods.allFoods().count == 1)
    }

    @Test("update of an id that does not exist stores nothing", arguments: StoreBackend.allCases)
    func updateOfMissingIsNoOp(backend: StoreBackend) async throws {
        let foods = try backend.makeStores().foods
        try await foods.updateFood(Fixture.food(id: "ghost"))
        #expect(try await foods.allFoods().isEmpty)
        #expect(try await foods.food(byId: "ghost") == nil)
    }

    @Test("delete hides the row from every read method", arguments: StoreBackend.allCases)
    func deleteHidesFromEveryRead(backend: StoreBackend) async throws {
        let foods = try backend.makeStores().foods
        try await foods.insertFood(Fixture.food(id: "starter", name: "Starter", isStarter: true))
        try await foods.insertFood(Fixture.food(id: "mine", name: "Mine", isStarter: false))
        try await foods.insertFood(Fixture.food(id: "keep", name: "Keep", isStarter: false))

        try await foods.deleteFood(id: "starter")
        try await foods.deleteFood(id: "mine")

        #expect(try await foods.food(byId: "starter") == nil)
        #expect(try await foods.food(byId: "mine") == nil)
        #expect(try await foods.allFoods().map(\.id) == ["keep"])
        #expect(try await foods.starterFoods().isEmpty)
        #expect(try await foods.userFoods().map(\.id) == ["keep"])
    }

    @Test("delete of an id that does not exist is not an error", arguments: StoreBackend.allCases)
    func deleteOfMissingIsNoOp(backend: StoreBackend) async throws {
        let foods = try backend.makeStores().foods
        try await foods.insertFood(Fixture.food(id: "f"))
        try await foods.deleteFood(id: "ghost")
        #expect(try await foods.allFoods().map(\.id) == ["f"])
    }

    @Test("re-inserting a deleted id revives it with the new values", arguments: StoreBackend.allCases)
    func reinsertRevives(backend: StoreBackend) async throws {
        let foods = try backend.makeStores().foods
        try await foods.insertFood(Fixture.food(id: "f", name: "Original"))
        try await foods.deleteFood(id: "f")
        try await foods.insertFood(Fixture.food(id: "f", name: "Restored"))

        #expect(try await foods.food(byId: "f")?.name == "Restored")
        #expect(try await foods.allFoods().count == 1)
    }

    @Test("starterFoods and userFoods split the table on isStarter", arguments: StoreBackend.allCases)
    func starterUserSplit(backend: StoreBackend) async throws {
        let foods = try backend.makeStores().foods
        try await foods.insertFood(Fixture.food(id: "s1", isStarter: true))
        try await foods.insertFood(Fixture.food(id: "s2", isStarter: true))
        try await foods.insertFood(Fixture.food(id: "u1", isStarter: false))

        #expect(try await foods.starterFoods().map(\.id).sorted() == ["s1", "s2"])
        #expect(try await foods.userFoods().map(\.id) == ["u1"])
        #expect(try await foods.allFoods().count == 3)
    }

    @Test("batch insert upserts like insertFood and revives a deleted id", arguments: StoreBackend.allCases)
    func batchInsert(backend: StoreBackend) async throws {
        let foods = try backend.makeStores().foods
        try await foods.insertFood(Fixture.food(id: "a", name: "Old A"))
        try await foods.insertFood(Fixture.food(id: "gone", name: "Gone"))
        try await foods.deleteFood(id: "gone")
        try await foods.insertFoods([
            Fixture.food(id: "a", name: "New A"),
            Fixture.food(id: "b", name: "B"),
            Fixture.food(id: "gone", name: "Back"),
        ])
        try await foods.insertFoods([])

        let all = try await foods.allFoods().sorted { $0.id < $1.id }
        #expect(all.map(\.id) == ["a", "b", "gone"])
        #expect(all.map(\.name) == ["New A", "B", "Back"])
    }

    @Test("batch update rewrites live foods and skips missing or deleted ones", arguments: StoreBackend.allCases)
    func batchUpdate(backend: StoreBackend) async throws {
        let foods = try backend.makeStores().foods
        try await foods.insertFood(Fixture.food(id: "a", name: "A"))
        try await foods.insertFood(Fixture.food(id: "gone", name: "Gone"))
        try await foods.deleteFood(id: "gone")
        try await foods.updateFoods([
            Fixture.food(id: "a", name: "A2", kcal: 7),
            Fixture.food(id: "gone", name: "Gone2"),
            Fixture.food(id: "missing", name: "M"),
        ])

        let all = try await foods.allFoods()
        #expect(all.map(\.id) == ["a"])
        #expect(all.first?.name == "A2")
        #expect(all.first?.kcalPerUnit == 7)
        #expect(try await foods.food(byId: "gone") == nil)
    }
}
