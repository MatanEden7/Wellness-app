import Testing
import Foundation
import WellnessModels
import WellnessPersistence
import WellnessTestSupport

@Suite("UserProfileStore contract")
struct UserProfileStoreContractTests {

    @Test("a fresh store has no profile", arguments: StoreBackend.allCases)
    func startsEmpty(backend: StoreBackend) async throws {
        let profiles = try backend.makeStores().profile
        #expect(try await profiles.profile() == nil)
    }

    @Test("save stores every field", arguments: StoreBackend.allCases)
    func saveRoundTrips(backend: StoreBackend) async throws {
        let profiles = try backend.makeStores().profile
        let profile = Fixture.profile(
            sex: "female", ageYears: 41, heightCm: 168, weightKg: 62.5, goal: "muscle_gain",
            activityLevel: "active", trainingDaysPerWeek: 4, trainingExperience: "intermediate",
            equipment: ["dumbbells", "barbell_rack"], dietType: "vegetarian", mealCountPerDay: "4",
            exclusions: ["peanut"], injuries: ["knee"], energyUnit: "kj", weightUnit: "oz",
            bmr: 1850, tdee: 2590, calorieTarget: 2850, proteinTargetG: 170, fatTargetG: 76, carbsTargetG: 355)
        try await profiles.saveProfile(profile)

        #expect(try await profiles.profile() == profile)
    }

    @Test("the profile is a singleton: saving twice leaves one profile with the latest values",
          arguments: StoreBackend.allCases)
    func saveTwiceKeepsOne(backend: StoreBackend) async throws {
        let profiles = try backend.makeStores().profile
        try await profiles.saveProfile(Fixture.profile(weightKg: 85))
        try await profiles.saveProfile(Fixture.profile(weightKg: 86))

        #expect(try await profiles.profile()?.weightKg == 86)
    }

    @Test("delete removes the profile", arguments: StoreBackend.allCases)
    func deleteRemoves(backend: StoreBackend) async throws {
        let profiles = try backend.makeStores().profile
        try await profiles.saveProfile(Fixture.profile())
        try await profiles.deleteProfile()
        #expect(try await profiles.profile() == nil)
    }

    @Test("deleting when there is no profile is not an error", arguments: StoreBackend.allCases)
    func deleteOfMissingIsNoOp(backend: StoreBackend) async throws {
        let profiles = try backend.makeStores().profile
        try await profiles.deleteProfile()
        #expect(try await profiles.profile() == nil)
    }

    @Test("save after delete works and yields the new profile", arguments: StoreBackend.allCases)
    func saveAfterDelete(backend: StoreBackend) async throws {
        let profiles = try backend.makeStores().profile
        try await profiles.saveProfile(Fixture.profile(weightKg: 80))
        try await profiles.deleteProfile()
        try await profiles.saveProfile(Fixture.profile(weightKg: 70))

        #expect(try await profiles.profile()?.weightKg == 70)
    }
}
