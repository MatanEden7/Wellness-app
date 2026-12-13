import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessDomain

// L12. Seven days ending Saturday 14 March 2026; all dates fixed.

private let week = WeeklyShareStats.lastWeek(endingOn: at(2026, 3, 14, 21))

private func set(_ ex: String, reps: Int, kg: Double, session: String) -> SetEntry {
    Fixture.setEntry(id: "\(session)\(ex)", sessionId: session, exerciseId: ex, reps: reps, weight: kg)
}

private func day(_ d: Int, kcal: Double) -> DailyNutrition {
    DailyNutrition(dateInt: dateInt(2026, 3, d), kcal: kcal, protein: 100, carbs: 200, fat: 60,
                   logged: true, mealCount: 3)
}

@Suite("Weekly share card")
struct WeeklyShareStatsTests {

    @Test("the week is the last seven whole days, today included")
    func range() {
        #expect(week.start == at(2026, 3, 8, 0))
        #expect(week.endExclusive == at(2026, 3, 15, 0))
    }

    @Test("workouts and records count finished sessions in the week; earlier ones set the bar")
    func workoutsAndRecords() {
        let before = Fixture.session(id: "old", startedAt: at(2026, 3, 2, 18), endedAt: at(2026, 3, 2, 19),
                                     sets: [set("squat", reps: 5, kg: 100, session: "old")])
        let record = Fixture.session(id: "pr", startedAt: at(2026, 3, 10, 18), endedAt: at(2026, 3, 10, 19),
                                     sets: [set("squat", reps: 5, kg: 105, session: "pr")])
        let tie = Fixture.session(id: "tie", startedAt: at(2026, 3, 12, 18), endedAt: at(2026, 3, 12, 19),
                                  sets: [set("squat", reps: 5, kg: 105, session: "tie")])
        let open = Fixture.session(id: "open", startedAt: at(2026, 3, 13, 18),
                                   sets: [set("squat", reps: 5, kg: 200, session: "open")])
        let snapshot = AnalyticsSnapshot(nutrition: [day(9, kcal: 2000)])
        let stats = WeeklyShareStats.compute(snapshot: snapshot, sessions: [before, record, tie, open], week: week)
        #expect(stats.workouts == 2)
        #expect(stats.personalBests == 1)
        #expect(stats.loggedDays == 1)
    }

    @Test("calories and weight are there to opt into, and absent without enough data")
    func optionalNumbers() {
        let full = AnalyticsSnapshot(
            nutrition: [day(9, kcal: 2004), day(10, kcal: 1996)],
            weighIns: [WeighIn(day: at(2026, 3, 9, 7), kg: 80.4), WeighIn(day: at(2026, 3, 13, 7), kg: 80.1)])
        let stats = WeeklyShareStats.compute(snapshot: full, sessions: [], week: week)
        #expect(stats.averageKcal == 2000)
        #expect(stats.weightChangeKg == -0.3)
        #expect(stats.loggedDays == 3)

        let thin = AnalyticsSnapshot(nutrition: [day(9, kcal: 2000)],
                                     weighIns: [WeighIn(day: at(2026, 3, 9, 7), kg: 80)])
        let none = WeeklyShareStats.compute(snapshot: thin, sessions: [], week: week)
        #expect(none.averageKcal == nil)
        #expect(none.weightChangeKg == nil)
    }
}
