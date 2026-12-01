import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessStores

@Suite("Profile — ProfileFeatureStore")
struct ProfileFeatureStoreTests {

    @Test("a fresh store has no profile")
    @MainActor func startsWithoutProfile() async throws {
        let store = try StoreHarness().profile
        await store.load()
        #expect(store.profile == nil)
        #expect(store.hasProfile == false)
    }

    @Test("save persists the profile, sets hasProfile, and a later load returns it")
    @MainActor func saveThenLoad() async throws {
        let h = try StoreHarness()
        let profile = Fixture.profile(sex: "female", ageYears: 41, weightKg: 62.5, goal: "muscle_gain")

        try await h.profile.save(profile)

        #expect(h.profile.profile == profile)
        #expect(h.profile.hasProfile)
        #expect(try await h.data.profile() == profile)               // really stored

        // A second feature store over the same data sees it after load().
        let other = ProfileFeatureStore(store: h.data)
        #expect(other.hasProfile == false)
        await other.load()
        #expect(other.profile == profile)
        #expect(other.isLoading == false)
    }

    @Test("saving again replaces the profile")
    @MainActor func saveReplaces() async throws {
        let h = try StoreHarness()
        try await h.profile.save(Fixture.profile(weightKg: 85))
        try await h.profile.save(Fixture.profile(weightKg: 86))

        #expect(h.profile.profile?.weightKg == 86)
        #expect(try await h.data.profile()?.weightKg == 86)
    }

    @Test("delete clears the profile and hasProfile, in memory and in storage")
    @MainActor func deleteClears() async throws {
        let h = try StoreHarness()
        try await h.profile.save(Fixture.profile())

        try await h.profile.delete()

        #expect(h.profile.profile == nil)
        #expect(h.profile.hasProfile == false)
        #expect(try await h.data.profile() == nil)
    }

    @Test("a failed save throws and leaves the profile as it was")
    @MainActor func failedSaveKeepsProfile() async throws {
        let h = try StoreHarness()
        let store = h.flakyProfile()
        try await store.save(Fixture.profile(weightKg: 80))

        h.flaky.failing = true
        await #expect(throws: InjectedFailure.self) { try await store.save(Fixture.profile(weightKg: 99)) }

        #expect(store.profile?.weightKg == 80)
        h.flaky.failing = false
        #expect(try await h.data.profile()?.weightKg == 80)
    }

    @Test("a failed delete throws and the profile stays")
    @MainActor func failedDeleteKeepsProfile() async throws {
        let h = try StoreHarness()
        let store = h.flakyProfile()
        try await store.save(Fixture.profile())

        h.flaky.failing = true
        await #expect(throws: InjectedFailure.self) { try await store.delete() }

        #expect(store.hasProfile)
        h.flaky.failing = false
        #expect(try await h.data.profile() != nil)
    }

    @Test("a failed load raises didFail and keeps the loaded profile")
    @MainActor func failedLoadRaisesDidFail() async throws {
        let h = try StoreHarness()
        let store = h.flakyProfile()
        try await store.save(Fixture.profile(weightKg: 80))

        h.flaky.failing = true
        await store.load()

        #expect(store.didFail)
        #expect(store.profile?.weightKg == 80)
        #expect(store.isLoading == false)
    }
}
