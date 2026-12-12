import Testing
import Foundation
import WellnessModels
import WellnessServices
import WellnessTestSupport
@testable import WellnessStores

@MainActor
@Suite("Fill from Apple Health (O-3)")
struct HealthBodyProfileTests {
    private func makeStore(_ source: FakeHealthSource?) -> (HealthFeatureStore, Preferences) {
        let prefs = Preferences(suiteName: "health-body-\(UUID().uuidString)")
        return (HealthFeatureStore(source: source, prefs: prefs, now: { referenceNow }), prefs)
    }

    @Test("asks permission on the tap, reads the profile, leaves the connection off")
    func readsWithoutConnecting() async {
        let source = FakeHealthSource()
        source.body = HealthBodyProfile(sex: "female", dateOfBirth: DateComponents(year: 1990, month: 5, day: 1),
                                        heightCm: 168.4, weightKg: 61.25)
        let (store, prefs) = makeStore(source)
        let profile = await store.readBodyProfile()
        #expect(source.authorizationRequests == 1)
        #expect(profile == source.body)
        #expect(!store.isEnabled)
        #expect(!prefs.healthEnabled)
        #expect(!store.isConnecting)
    }

    @Test("unavailable or refused reads as nil")
    func unavailableOrRefused() async {
        #expect(await makeStore(nil).0.readBodyProfile() == nil)
        #expect(await makeStore(FakeHealthSource(isAvailable: false)).0.readBodyProfile() == nil)
        let refused = FakeHealthSource()
        refused.authorizationError = CocoaError(.userCancelled)
        #expect(await makeStore(refused).0.readBodyProfile() == nil)
    }

    @Test("age comes from the birth date and an injected day")
    func ageFromBirthDate() {
        let p = HealthBodyProfile(dateOfBirth: DateComponents(year: 2000, month: 3, day: 11))
        #expect(p.ageYears(on: at(2026, 3, 10, 12)) == 25)
        #expect(p.ageYears(on: at(2026, 3, 11, 12)) == 26)
        #expect(HealthBodyProfile(dateOfBirth: DateComponents(year: 2000)).ageYears(on: referenceNow) == nil)
        #expect(HealthBodyProfile.empty.isEmpty)
        #expect(!p.isEmpty)
    }
}
