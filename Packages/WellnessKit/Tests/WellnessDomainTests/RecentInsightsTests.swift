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

    // MARK: - BR-1: partly logged days never read as eating too little

    private let targets = GoalTargets(calorieGoal: 2000, proteinGoal: 150)

    /// One meal per item list on each of the last seven days.
    private func week(_ meals: [(kcal: Double, protein: Double)]) -> [Meal] {
        (0..<7).flatMap { offset -> [Meal] in
            let day = Calendar.wellnessGregorian.date(byAdding: .day, value: -offset, to: referenceNow)!
            return meals.enumerated().map { i, m in
                Fixture.meal(id: "m\(offset)-\(i)", date: DateHelpers.dateToInt(day),
                             items: [Fixture.mealItem(kcal: m.kcal, protein: m.protein)])
            }
        }
    }

    private func insights(_ meals: [Meal]) -> [Insight] {
        let snap = AnalyticsSnapshot(meals: meals, sessions: [], sleep: [], weighIns: [], exercises: [])
        return RecentInsights.compute(snapshot: snap, targets: targets, now: referenceNow, calendar: .wellnessGregorian)
    }

    @Test("a week with only breakfast logged gives no calorie or protein warning")
    func breakfastOnlyWeekIsQuiet() {
        let found = insights(week([(kcal: 400, protein: 20)])).map(\.kind)
        #expect(!found.contains(.calorieDrift))
        #expect(!found.contains(.proteinShortfall))
    }

    @Test("a genuinely low week (several meals a day) still gets both nudges")
    func genuinelyLowWeekStillWarns() throws {
        let found = insights(week([(kcal: 400, protein: 20), (kcal: 500, protein: 25), (kcal: 300, protein: 15)]))
        let calories = try #require(found.first { $0.kind == .calorieDrift })
        #expect(calories.values["actual"] == 1200 && calories.values["direction"] == -1)
        let protein = try #require(found.first { $0.kind == .proteinShortfall })
        #expect(protein.values["actual"] == 60)
    }

    @Test("one big meal worth half the target counts as a complete day")
    func oneBigMealIsComplete() throws {
        let found = insights(week([(kcal: 1100, protein: 60)]))
        #expect(found.contains { $0.kind == .calorieDrift })
        #expect(found.contains { $0.kind == .proteinShortfall })
    }

    @Test("partial days are left out of the average, complete ones still count")
    func partialDaysAreSkipped() throws {
        // Four complete on-target days plus three breakfast-only days.
        var meals = week([(kcal: 1000, protein: 75), (kcal: 1000, protein: 75)])
        let breakfastDays = Set((0..<3).map { offset in
            DateHelpers.dateToInt(Calendar.wellnessGregorian.date(byAdding: .day, value: -offset, to: referenceNow)!)
        })
        meals.removeAll { breakfastDays.contains($0.date) && $0.id.hasSuffix("-1") }
        meals = meals.map { m in
            guard breakfastDays.contains(m.date) else { return m }
            return Fixture.meal(id: m.id, date: m.date, items: [Fixture.mealItem(kcal: 300, protein: 15)])
        }
        let found = insights(meals).map(\.kind)
        #expect(!found.contains(.calorieDrift))
        #expect(!found.contains(.proteinShortfall))
    }

    @Test("the snapshot counts meals per day")
    func snapshotCountsMeals() {
        let snap = AnalyticsSnapshot(meals: week([(kcal: 1, protein: 1), (kcal: 1, protein: 1)]),
                                     sessions: [], sleep: [], weighIns: [], exercises: [])
        #expect(snap.nutrition.allSatisfy { $0.mealCount == 2 })
    }

    @Test("complete day rule", arguments: [
        (1, 999.0, false), (1, 1000.0, true), (2, 100.0, true), (0, 0.0, false),
    ])
    func completeDayRule(meals: Int, kcal: Double, complete: Bool) {
        let day = DailyNutrition(dateInt: 1, kcal: kcal, protein: 0, carbs: 0, fat: 0, logged: true, mealCount: meals)
        #expect(day.isComplete(calorieGoal: 2000) == complete)
    }

    @Test("without a calorie target one meal is not a complete day; unknown counts are trusted")
    func completeDayEdgeCases() {
        let one = DailyNutrition(dateInt: 1, kcal: 3000, protein: 0, carbs: 0, fat: 0, logged: true, mealCount: 1)
        #expect(!one.isComplete(calorieGoal: nil))
        let unknown = DailyNutrition(dateInt: 1, kcal: 10, protein: 0, carbs: 0, fat: 0, logged: true)
        #expect(unknown.isComplete(calorieGoal: 2000))
        let notLogged = DailyNutrition(dateInt: 1, kcal: 0, protein: 0, carbs: 0, fat: 0, logged: false, mealCount: 3)
        #expect(!notLogged.isComplete(calorieGoal: 2000))
    }

    // MARK: - I-3: readiness for new users

    private func readiness(_ snap: AnalyticsSnapshot) -> InsightReadiness {
        RecentInsights.readiness(snapshot: snap, targets: targets, now: referenceNow, calendar: .wellnessGregorian)
    }

    @Test("the first insight needs the rules' minimum: three logged days")
    func firstInsightDaysFromRules() {
        #expect(InsightRules.firstInsightDays == 3)
        #expect(InsightRules.firstInsightDays >= InsightRules.calorieMinDays)
        #expect(InsightRules.firstInsightDays >= InsightRules.volumeMinBuckets)
    }

    @Test("a brand new user is three days away")
    func emptyIsLearning() {
        let r = readiness(AnalyticsSnapshot())
        #expect(r.loggedDays == 0 && r.remainingDays == 3 && r.isLearning)
    }

    @Test("complete meal days, workouts and sleep each count once per day")
    func daysCountOncePerDay() {
        let day0 = DateHelpers.dateToInt(referenceNow)
        let meals = [
            Fixture.meal(id: "a", date: day0, items: [Fixture.mealItem(kcal: 600, protein: 30)]),
            Fixture.meal(id: "b", date: day0, items: [Fixture.mealItem(kcal: 600, protein: 30)]),
        ]
        let yesterday = Calendar.wellnessGregorian.date(byAdding: .day, value: -1, to: referenceNow)!
        let session = Fixture.session(id: "s", startedAt: yesterday, endedAt: yesterday.addingTimeInterval(3600))
        let night = Fixture.sleep(id: "n", startedAt: referenceNow.addingTimeInterval(-8 * 3600), endedAt: referenceNow)
        let snap = AnalyticsSnapshot(meals: meals, sessions: [session], sleep: [night], weighIns: [], exercises: [])
        let r = readiness(snap)
        #expect(r.loggedDays == 2)
        #expect(r.remainingDays == 1 && r.isLearning)
    }

    @Test("breakfast-only days don't count toward readiness")
    func partialDaysDontCount() {
        let r = readiness(AnalyticsSnapshot(meals: week([(kcal: 300, protein: 10)]), sessions: [], sleep: [],
                                            weighIns: [], exercises: []))
        #expect(r.loggedDays == 0)
    }

    @Test("a week of complete days has the minimum data but is still learning")
    func weekHasMinimumButStillLearning() {
        let r = readiness(AnalyticsSnapshot(meals: week([(kcal: 1000, protein: 50), (kcal: 1000, protein: 50)]),
                                            sessions: [], sleep: [], weighIns: [], exercises: []))
        #expect(r.loggedDays == 7 && r.remainingDays == 0 && r.isLearning)
    }

    @Test("learning ends at fourteen logged days")
    func learningEndsAtTwoWeeks() {
        #expect(InsightRules.learningDays == 14)
        #expect(InsightReadiness(loggedDays: 13, neededDays: 3).isLearning)
        #expect(!InsightReadiness(loggedDays: 14, neededDays: 3).isLearning)
        let meals = (0..<14).flatMap { offset -> [Meal] in
            let day = Calendar.wellnessGregorian.date(byAdding: .day, value: -offset, to: referenceNow)!
            return (0..<2).map { Fixture.meal(id: "f\(offset)-\($0)", date: DateHelpers.dateToInt(day),
                                              items: [Fixture.mealItem(kcal: 1000, protein: 75)]) }
        }
        let r = readiness(AnalyticsSnapshot(meals: meals, sessions: [], sleep: [], weighIns: [], exercises: []))
        #expect(r.loggedDays == 14 && !r.isLearning)
    }

    @Test("days before the four-week window don't count")
    func oldDaysDontCount() {
        let old = Calendar.wellnessGregorian.date(byAdding: .day, value: -40, to: referenceNow)!
        let meals = [Fixture.meal(id: "o", date: DateHelpers.dateToInt(old), items: [Fixture.mealItem(kcal: 2000, protein: 100)])]
        #expect(readiness(AnalyticsSnapshot(meals: meals, sessions: [], sleep: [], weighIns: [], exercises: [])).loggedDays == 0)
    }
}
