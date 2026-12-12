import Testing
import Foundation
import WellnessModels
import WellnessDomain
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

    /// A week of low-protein meals (two a day, so the days are complete).
    @MainActor private func lowProteinWeek(_ h: StoreHarness) async throws {
        for offset in 0..<7 {
            let day = Calendar.wellnessGregorian.date(byAdding: .day, value: -offset, to: referenceNow)!
            for i in 0..<2 {
                try await h.data.insertMeal(Fixture.meal(
                    id: "m\(offset)-\(i)", date: DateHelpers.dateToInt(day),
                    items: [Fixture.mealItem(id: "i\(offset)-\(i)", mealId: "m\(offset)-\(i)", kcal: 1000, protein: 30)]))
            }
        }
    }

    @Test("a dismissed insight leaves at once and stays out on the next load (I-5)")
    @MainActor func dismissedInsightStaysHidden() async throws {
        let h = try StoreHarness()
        try await lowProteinWeek(h)
        let targets = GoalTargets(calorieGoal: 2000, proteinGoal: 150)
        await h.analytics.loadInsights(exercises: [], targets: targets, now: referenceNow)
        let protein = try #require(h.analytics.insights.first { $0.kind == .proteinShortfall })

        h.analytics.hideInsight(protein)
        #expect(!h.analytics.insights.contains { $0.kind == .proteinShortfall })

        var dismissals = InsightDismissals()
        dismissals.dismiss(protein, now: referenceNow)
        await h.analytics.loadInsights(exercises: [], targets: targets, now: referenceNow, dismissals: dismissals)
        #expect(!h.analytics.insights.contains { $0.kind == .proteinShortfall })

        let weekLater = referenceNow.addingTimeInterval(InsightDismissals.cooldown)
        await h.analytics.loadInsights(exercises: [], targets: targets, now: weekLater, dismissals: dismissals)
        #expect(h.analytics.insights.contains { $0.kind == .proteinShortfall }, "back after the cooldown")
    }
}
