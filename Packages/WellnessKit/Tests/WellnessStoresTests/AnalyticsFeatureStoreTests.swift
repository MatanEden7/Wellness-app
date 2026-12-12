import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessStores

@Suite("Analytics — superseded loads")
struct AnalyticsLoadTests {
    @Test("a later range wins and body weight is limited to the range")
    @MainActor func laterLoadWins() async throws {
        let h = try StoreHarness()
        try await h.data.insertBodyWeightEntry(Fixture.bodyWeight(id: "old", recordedAt: at(2025, 1, 1), kg: 90))
        try await h.data.insertBodyWeightEntry(Fixture.bodyWeight(id: "new", recordedAt: at(2026, 3, 9), kg: 80))

        await h.analytics.load(range: at(2025, 1, 1)...at(2026, 3, 11))       // "year"
        #expect(h.analytics.bodyWeightEntries.count == 2)
        await h.analytics.load(range: at(2026, 3, 4)...at(2026, 3, 11))       // "week"
        #expect(h.analytics.bodyWeightEntries.map(\.id) == ["new"])
    }

    @Test("a failed load raises didFail and keeps the previous series")
    @MainActor func failedLoadKeepsState() async throws {
        let h = try StoreHarness()
        try await h.data.insertBodyWeightEntry(Fixture.bodyWeight(id: "w", recordedAt: at(2026, 3, 9)))
        let store = AnalyticsFeatureStore(
            mealStore: h.flaky, sessionStore: h.flaky, sleepStore: h.flaky, bodyWeightStore: h.flaky)
        await store.load(range: at(2026, 3, 1)...at(2026, 3, 11))
        #expect(store.bodyWeightEntries.map(\.id) == ["w"])

        h.flaky.failing = true
        await store.load(range: at(2026, 3, 1)...at(2026, 3, 11))

        #expect(store.didFail)
        #expect(store.bodyWeightEntries.map(\.id) == ["w"])
        #expect(store.isLoading == false)
    }

    @Test("insight readiness is published with the insights (I-3)")
    @MainActor func readinessPublished() async throws {
        let h = try StoreHarness()
        #expect(h.analytics.insightReadiness == nil)
        await h.analytics.loadInsights(exercises: [], targets: GoalTargets(calorieGoal: 2000), now: referenceNow)
        #expect(h.analytics.insights.isEmpty)
        #expect(h.analytics.insightReadiness?.remainingDays == 3)
    }
}
