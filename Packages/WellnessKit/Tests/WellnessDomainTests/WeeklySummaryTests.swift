import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessDomain

// W1. The week of Sunday 8 – Saturday 14 March 2026; all dates fixed.

private let week = WeeklySummary.week(endingOn: at(2026, 3, 14, 21))
private let targets = GoalTargets(calorieGoal: 2000, trainingDaysPerWeek: 3)

private func day(_ d: Int, kcal: Double, meals: Int = 3) -> DailyNutrition {
    DailyNutrition(dateInt: dateInt(2026, 3, d), kcal: kcal, protein: 100, carbs: 200, fat: 60,
                   logged: true, mealCount: meals)
}

private func workout(_ d: Int) -> TrainingSession {
    TrainingSession(id: "w\(d)", startedAt: at(2026, 3, d, 18), duration: 3600, sets: [])
}

@Suite("Weekly summary")
struct WeeklySummaryTests {

    @Test("the week runs Sunday 00:00 to the next Sunday 00:00")
    func weekRange() {
        #expect(week.start == at(2026, 3, 8, 0))
        #expect(week.endExclusive == at(2026, 3, 15, 0))
    }

    @Test("workouts, average kcal over complete days only, and weight change")
    func numbers() throws {
        let snap = AnalyticsSnapshot(
            nutrition: [
                day(9, kcal: 1900), day(10, kcal: 2100), day(11, kcal: 1834),
                day(12, kcal: 400, meals: 1),             // breakfast only: not complete
                day(7, kcal: 5000),                       // last week
            ],
            sessions: [workout(9), workout(11), workout(13), workout(7)],
            weighIns: [WeighIn(day: at(2026, 3, 9, 7), kg: 80.4), WeighIn(day: at(2026, 3, 13, 7), kg: 80.1)]
        )
        let s = try #require(WeeklySummary.compute(snapshot: snap, targets: targets, week: week))
        #expect(s.workouts == 3)
        #expect(s.averageKcal == 1940)                    // (1900+2100+1834)/3 = 1944.7 → 1940
        #expect(s.weightChangeKg == -0.3)
        #expect(s.metWorkoutGoal)
        #expect(s.loggedDays == 5)                        // 9, 10, 11, 12, 13
    }

    @Test("a week with almost no logs gets no summary")
    func almostNoLogs() {
        let snap = AnalyticsSnapshot(nutrition: [day(9, kcal: 2000)], sessions: [workout(10)])
        #expect(WeeklySummary.compute(snapshot: snap, targets: targets, week: week) == nil)
    }

    @Test("a calorie average far below target is left out, never shown as an achievement")
    func farBelowTargetOmitted() throws {
        let snap = AnalyticsSnapshot(
            nutrition: [day(9, kcal: 1100), day(10, kcal: 1200), day(11, kcal: 1300)],
            sessions: [workout(9)]
        )
        let s = try #require(WeeklySummary.compute(snapshot: snap, targets: targets, week: week))
        #expect(s.averageKcal == nil)
        #expect(s.workouts == 1)
        #expect(!s.metWorkoutGoal)
    }

    @Test("only low-calorie days and nothing else to say: no summary at all")
    func nothingPositiveToSay() {
        let snap = AnalyticsSnapshot(nutrition: [day(9, kcal: 900), day(10, kcal: 1000), day(11, kcal: 950)])
        #expect(WeeklySummary.compute(snapshot: snap, targets: targets, week: week) == nil)
    }

    @Test("one complete day is not an average; one weigh-in is not a change")
    func tooThin() throws {
        let snap = AnalyticsSnapshot(
            nutrition: [day(9, kcal: 2000), day(10, kcal: 300, meals: 1)],
            sessions: [workout(11)],
            weighIns: [WeighIn(day: at(2026, 3, 12, 7), kg: 80)]
        )
        let s = try #require(WeeklySummary.compute(snapshot: snap, targets: targets, week: week))
        #expect(s.averageKcal == nil)
        #expect(s.weightChangeKg == nil)
    }

    @Test("no training goal set: never 'goal met'")
    func noGoal() throws {
        let snap = AnalyticsSnapshot(sessions: [workout(9), workout(10), workout(11)])
        let s = try #require(WeeklySummary.compute(
            snapshot: snap, targets: GoalTargets(calorieGoal: 2000), week: week))
        #expect(s.workouts == 3)
        #expect(!s.metWorkoutGoal)
    }
}
