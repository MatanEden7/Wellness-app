import Testing
import Foundation
import WellnessModels
import WellnessPersistence
import WellnessTestSupport

@Suite("WaterStore contract")
struct WaterStoreContractTests {
    private let day1 = LocalDate(year: 2026, month: 3, day: 1)
    private let day2 = LocalDate(year: 2026, month: 3, day: 2)
    private let day3 = LocalDate(year: 2026, month: 3, day: 3)

    private func water(_ date: LocalDate, _ glasses: Int, ml: Int = 250) -> WaterDay {
        WaterDay(date: date, glasses: glasses, glassMl: ml, updatedAt: at(2026, 3, 1, 9))
    }

    @Test("save stores every field and every read finds it", arguments: StoreBackend.allCases)
    func saveRoundTrips(backend: StoreBackend) async throws {
        let store = try backend.makeStores().water
        let day = water(day1, 3, ml: 300)
        try await store.saveWaterDay(day)

        #expect(try await store.waterDay(on: day1) == day)
        #expect(try await store.allWaterDays() == [day])
        #expect(try await store.waterDay(on: day2) == nil)
    }

    @Test("saving the same day replaces it: one record per day", arguments: StoreBackend.allCases)
    func saveReplaces(backend: StoreBackend) async throws {
        let store = try backend.makeStores().water
        try await store.saveWaterDay(water(day1, 1))
        try await store.saveWaterDay(water(day1, 4))

        #expect(try await store.allWaterDays().map(\.glasses) == [4])
    }

    @Test("range reads include both ends, oldest first", arguments: StoreBackend.allCases)
    func rangeIncludesEnds(backend: StoreBackend) async throws {
        let store = try backend.makeStores().water
        try await store.saveWaterDay(water(day3, 3))
        try await store.saveWaterDay(water(day1, 1))
        try await store.saveWaterDay(water(day2, 2))
        try await store.saveWaterDay(water(LocalDate(year: 2026, month: 3, day: 4), 9))

        #expect(try await store.waterDays(from: day1, through: day3).map(\.glasses) == [1, 2, 3])
    }

    @Test("delete hides the day; saving it again brings it back", arguments: StoreBackend.allCases)
    func deleteThenRevive(backend: StoreBackend) async throws {
        let store = try backend.makeStores().water
        try await store.saveWaterDay(water(day1, 2))
        try await store.deleteWaterDay(on: day1)
        #expect(try await store.waterDay(on: day1) == nil)
        #expect(try await store.allWaterDays().isEmpty)
        #expect(try await store.waterDays(from: day1, through: day1).isEmpty)

        try await store.saveWaterDay(water(day1, 5))
        #expect(try await store.waterDay(on: day1)?.glasses == 5)
    }
}
