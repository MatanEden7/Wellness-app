import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessDomain

@Suite("Recent insights — snapshot from stored records")
struct RecentInsightsTests {
    @Test("meals on the same day add up into one logged nutrition day")
    func mealsSumPerDay() {
        let meals = [
            Fixture.meal(id: "a", date: dateInt(2026, 3, 9), items: [Fixture.mealItem(kcal: 500, protein: 30)]),
            Fixture.meal(id: "b", date: dateInt(2026, 3, 9), items: [Fixture.mealItem(kcal: 700, protein: 40)]),
            Fixture.meal(id: "c", date: dateInt(2026, 3, 10), items: [Fixture.mealItem(kcal: 300, protein: 10)]),
        ]
        let snap = AnalyticsSnapshot(meals: meals, sessions: [], sleep: [], weighIns: [], exercises: [])
        #expect(snap.nutrition.map(\.dateInt) == [dateInt(2026, 3, 9), dateInt(2026, 3, 10)])
        #expect(snap.nutrition[0].kcal == 1200)
        #expect(snap.nutrition[0].protein == 70)
        #expect(snap.nutrition.filter { !$0.logged }.isEmpty)
    }

    @Test("unfinished workouts and running sleep are left out")
    func unfinishedRecordsAreSkipped() {
        let sessions = [
            Fixture.session(id: "done", startedAt: at(2026, 3, 9, 18), endedAt: at(2026, 3, 9, 19)),
            Fixture.session(id: "open", startedAt: at(2026, 3, 10, 11)),
        ]
        let sleep = [
            Fixture.sleep(id: "night", startedAt: at(2026, 3, 8, 23), endedAt: at(2026, 3, 9, 7), quality: 4),
            Fixture.sleep(id: "running", startedAt: at(2026, 3, 9, 23)),
        ]
        let snap = AnalyticsSnapshot(meals: [], sessions: sessions, sleep: sleep, weighIns: [], exercises: [])
        #expect(snap.sessions.map(\.id) == ["done"])
        #expect(snap.sleep.count == 1)
        #expect(snap.sleep[0].hours == 8)
        #expect(snap.sleep[0].quality == 4)
    }

    @Test("only loaded exercises carry a weight into the training sets")
    func bodyweightSetsHaveNoLoad() {
        let exercises = [
            Fixture.exercise(id: "squat", unit: "kg"),
            Fixture.exercise(id: "pushup", name: "Push-up", unit: "bodyweight"),
        ]
        let session = Fixture.session(
            startedAt: at(2026, 3, 9, 18), endedAt: at(2026, 3, 9, 19),
            sets: [
                Fixture.setEntry(id: "1", exerciseId: "squat", reps: 5, weight: 100),
                Fixture.setEntry(id: "2", exerciseId: "pushup", reps: 20, weight: 5),
            ])
        let snap = AnalyticsSnapshot(meals: [], sessions: [session], sleep: [], weighIns: [], exercises: exercises)
        #expect(snap.sessions[0].sets.map(\.weightKg) == [100, nil])
        #expect(snap.exercises["pushup"]?.name == "Push-up")
    }

    @Test("the window is the last four weeks, whole days, ending with today")
    func windowCoversFourWeeks() {
        let cal = Calendar.wellnessGregorian
        let w = RecentInsights.window(now: referenceNow, calendar: cal)
        #expect(w.endExclusive == at(2026, 3, 11, 0))
        #expect(w.start == at(2026, 2, 11, 0))
    }

    @Test("a week of low protein becomes a protein insight")
    func proteinShortfallSurfaces() throws {
        let meals = (0..<7).map { offset -> Meal in
            let day = Calendar.wellnessGregorian.date(byAdding: .day, value: -offset, to: referenceNow)!
            return Fixture.meal(id: "m\(offset)", date: DateHelpers.dateToInt(day),
                                items: [Fixture.mealItem(kcal: 2000, protein: 80)])
        }
        let snap = AnalyticsSnapshot(meals: meals, sessions: [], sleep: [], weighIns: [], exercises: [])
        let insights = RecentInsights.compute(
            snapshot: snap, targets: GoalTargets(calorieGoal: 2000, proteinGoal: 150),
            now: referenceNow, calendar: .wellnessGregorian)
        let protein = try #require(insights.first { $0.kind == .proteinShortfall })
        #expect(protein.values["actual"] == 80)
        #expect(protein.values["goal"] == 150)
    }
}
