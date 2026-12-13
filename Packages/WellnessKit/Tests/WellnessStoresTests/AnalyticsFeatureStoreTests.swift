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

@Suite("Analytics — deep insights and monthly report (I-7)")
struct AnalyticsDeepInsightsTests {
    /// Sixteen squat workouts over eleven weeks: after 8-hour nights the top set is
    /// 110, after 5-hour nights 100.
    @MainActor private func sleepPattern(_ h: StoreHarness) async throws -> [Exercise] {
        let cal = Calendar.wellnessGregorian
        for i in 0..<16 {
            let day = cal.date(byAdding: .day, value: -(80 - i * 5), to: at(2026, 3, 10, 18))!
            let good = i % 2 == 0
            let wake = cal.date(bySettingHour: 7, minute: 0, second: 0, of: day)!
            try await h.data.insertSleepEntry(Fixture.sleep(
                id: "n\(i)", startedAt: wake.addingTimeInterval(good ? -8 * 3_600 : -5 * 3_600), endedAt: wake))
            try await h.data.insertWorkoutSession(Fixture.session(
                id: "s\(i)", startedAt: day, endedAt: day.addingTimeInterval(3_600),
                sets: [Fixture.setEntry(id: "se\(i)", sessionId: "s\(i)", exerciseId: "e1", reps: 1,
                                        weight: good ? 110 : 100)]))
        }
        return [Fixture.exercise(id: "e1", unit: "kg")]
    }

    @Test("deep insights join the card only when asked for (the FF)")
    @MainActor func deepOnlyWhenOn() async throws {
        let h = try StoreHarness()
        let exercises = try await sleepPattern(h)
        await h.analytics.loadInsights(exercises: exercises, targets: GoalTargets(), now: referenceNow)
        #expect(!h.analytics.insights.contains { $0.kind == .sleepPerformance })
        await h.analytics.loadInsights(exercises: exercises, targets: GoalTargets(), now: referenceNow,
                                       includeDeep: true)
        #expect(h.analytics.insights.contains { $0.kind == .sleepPerformance })
    }

    @Test("the monthly report reads the month, the month before and twelve weeks of patterns")
    @MainActor func monthlyReport() async throws {
        let h = try StoreHarness()
        let exercises = try await sleepPattern(h)
        let report = try #require(await h.analytics.monthlyReport(
            containing: referenceNow, targets: GoalTargets(), exercises: exercises, now: referenceNow))
        #expect(report.month.start == at(2026, 3, 1, 0))
        #expect(report.current.workouts == 1)          // 5 March
        #expect(report.previous.workouts == 6)
        #expect(report.insights.contains { $0.kind == .sleepPerformance })
    }
}
