import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessDomain

private let cal = Calendar.wellnessGregorian

private func lift(_ id: String, _ day: Date, _ kg: Double, exercise: String = "squat") -> TrainingSession {
    TrainingSession(id: id, startedAt: day, duration: 3_000,
                    sets: [TrainingSet(exerciseId: exercise, reps: 1, weightKg: kg)])
}

private func food(_ y: Int, _ m: Int, _ d: Int, kcal: Double, protein: Double, meals: Int = 3) -> DailyNutrition {
    DailyNutrition(dateInt: dateInt(y, m, d), kcal: kcal, protein: protein, carbs: 0, fat: 0,
                   logged: true, mealCount: meals)
}

private func nightOf(_ m: Int, _ d: Int, _ hours: Double) -> SleepNight {
    let end = at(2026, m, d, 7)
    return SleepNight(day: end, hours: hours, startedAt: end.addingTimeInterval(-hours * 3_600))
}

@Suite("Monthly report (I-7)")
struct MonthlyReportTests {
    private let march = MonthlyReport.month(containing: at(2026, 3, 10), calendar: cal)

    @Test("months are whole calendar months, and the data range reaches back twelve weeks")
    func monthBounds() {
        #expect(march.start == at(2026, 3, 1, 0))
        #expect(march.endExclusive == at(2026, 4, 1, 0))
        let feb = MonthlyReport.previous(march, calendar: cal)
        #expect(feb.start == at(2026, 2, 1, 0))
        #expect(feb.endExclusive == march.start)
        let data = MonthlyReport.dataRange(for: march, calendar: cal)
        #expect(data.start <= feb.start)
        #expect(data.start <= cal.date(byAdding: .day, value: -84, to: march.endExclusive)!)
        #expect(data.endExclusive == march.endExclusive)
    }

    @Test("figures for the month: workouts, complete-day intake, sleep, weight")
    func monthFigures() {
        let snapshot = AnalyticsSnapshot(
            nutrition: [
                food(2026, 3, 2, kcal: 2_000, protein: 120),
                food(2026, 3, 3, kcal: 2_200, protein: 140),
                food(2026, 3, 4, kcal: 300, protein: 10, meals: 1),     // partly logged: left out
            ],
            sessions: [lift("m1", at(2026, 3, 2, 18), 100), lift("m2", at(2026, 3, 5, 18), 100)],
            sleep: [nightOf(3, 2, 7), nightOf(3, 3, 8)],
            weighIns: [WeighIn(day: at(2026, 3, 1, 7), kg: 80), WeighIn(day: at(2026, 3, 9, 7), kg: 79.4)])
        let report = MonthlyReport.compute(month: march, snapshot: snapshot, history: [],
                                           targets: GoalTargets(calorieGoal: 2_000), now: at(2026, 3, 10), calendar: cal)
        let m = report.current
        #expect(m.workouts == 2)
        #expect(m.trainingMinutes == 100)
        #expect(m.completeDays == 2)
        #expect(m.averageKcal == 2_100)
        #expect(m.averageProtein == 130)
        #expect(m.sleepNights == 2)
        #expect(m.averageSleepHours == 7.5)
        #expect(abs((m.weightChangeKg ?? 0) + 0.6) < 0.0001)
        #expect(m.latestWeightKg == 79.4)
        #expect(report.previous.isEmpty)
    }

    @Test("a record beats the best before the month; a first session is not one")
    func records() {
        let history = [lift("old", at(2025, 12, 1, 18), 100)]
        let snapshot = AnalyticsSnapshot(sessions: [
            lift("a", at(2026, 3, 2, 18), 105),
            lift("b", at(2026, 3, 3, 18), 60, exercise: "bench"),          // first ever
            lift("c", at(2026, 2, 3, 18), 90, exercise: "row"),
            lift("d", at(2026, 3, 4, 18), 85, exercise: "row"),            // below February
        ])
        let report = MonthlyReport.compute(month: march, snapshot: snapshot, history: history + snapshot.sessions,
                                           targets: GoalTargets(), now: at(2026, 3, 10), calendar: cal)
        #expect(report.current.recordExerciseIds == ["squat"])
        #expect(report.highlights.contains(.records(1)))
    }

    @Test("highlights: only good news, compared to the previous month")
    func highlights() {
        let snapshot = AnalyticsSnapshot(
            nutrition: [food(2026, 2, 5, kcal: 2_000, protein: 100),
                        food(2026, 3, 5, kcal: 2_000, protein: 100), food(2026, 3, 6, kcal: 2_000, protein: 100)],
            sessions: [lift("f", at(2026, 2, 5, 18), 100),
                       lift("m1", at(2026, 3, 5, 18), 100), lift("m2", at(2026, 3, 7, 18), 100),
                       lift("m3", at(2026, 3, 9, 18), 100)],
            sleep: [nightOf(2, 5, 6), nightOf(3, 5, 7.5)],
            weighIns: [WeighIn(day: at(2026, 3, 1, 7), kg: 80), WeighIn(day: at(2026, 3, 28, 7), kg: 78.5)])
        let report = MonthlyReport.compute(month: march, snapshot: snapshot, history: snapshot.sessions,
                                           targets: GoalTargets(profileGoal: "fat_loss"), now: at(2026, 3, 30), calendar: cal)
        #expect(report.highlights.contains(.moreWorkouts(2)))
        #expect(report.highlights.contains(.moreCompleteDays(1)))
        #expect(report.highlights.contains(.moreSleep(1.5)))
        #expect(report.highlights.contains(.weightTowardGoal(-1.5)))
    }

    @Test("never praises fast loss or eating less")
    func noPraiseForUnderEating() {
        let snapshot = AnalyticsSnapshot(
            nutrition: [food(2026, 2, 5, kcal: 2_400, protein: 100), food(2026, 3, 5, kcal: 1_200, protein: 60)],
            weighIns: [WeighIn(day: at(2026, 3, 1, 7), kg: 80), WeighIn(day: at(2026, 3, 28, 7), kg: 73)])
        let report = MonthlyReport.compute(month: march, snapshot: snapshot, history: [],
                                           targets: GoalTargets(profileGoal: "fat_loss"), now: at(2026, 3, 30), calendar: cal)
        #expect(report.highlights.isEmpty)
    }

    @Test("maintenance: holding within a kilo is a highlight")
    func maintenanceSteady() {
        let snapshot = AnalyticsSnapshot(
            weighIns: [WeighIn(day: at(2026, 3, 1, 7), kg: 70), WeighIn(day: at(2026, 3, 28, 7), kg: 70.4)])
        let report = MonthlyReport.compute(month: march, snapshot: snapshot, history: [],
                                           targets: GoalTargets(), now: at(2026, 3, 30), calendar: cal)
        #expect(report.highlights == [.weightSteady])
    }

    @Test("deep insights in the report cover the twelve weeks ending with the month")
    func reportInsights() {
        var sessions: [TrainingSession] = []
        var nights: [SleepNight] = []
        let end = at(2026, 3, 28, 18)
        for i in 0..<16 {
            let day = cal.date(byAdding: .day, value: -(80 - i * 5), to: end)!
            sessions.append(lift("s\(i)", day, i % 2 == 0 ? 110 : 100))
            let wake = cal.date(bySettingHour: 7, minute: 0, second: 0, of: day)!
            let hours = i % 2 == 0 ? 8.0 : 5.0
            nights.append(SleepNight(day: wake, hours: hours, startedAt: wake.addingTimeInterval(-hours * 3_600)))
        }
        let snapshot = AnalyticsSnapshot(sessions: sessions, sleep: nights)
        // Viewed in May: the window still ends with March.
        let report = MonthlyReport.compute(month: march, snapshot: snapshot, history: sessions,
                                           targets: GoalTargets(), now: at(2026, 5, 10), calendar: cal)
        #expect(report.insights.map(\.kind).contains(.sleepPerformance))
    }
}
