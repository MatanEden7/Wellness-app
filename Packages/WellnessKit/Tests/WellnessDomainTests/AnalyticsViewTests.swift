import Testing
import Foundation
import WellnessModels
@testable import WellnessDomain

@Suite("AnalyticsView")
struct AnalyticsViewTests {
    private let now = sundayMorning
    private var local: Calendar { localCalendar }

    @Test func sleepQualityIsKeyedByStartOfDay() {
        let day = local.startOfDay(for: now)
        // Timestamped mid-afternoon rather than at midnight.
        let night = SleepNight(day: day.addingTimeInterval(15 * 3600), hours: 7, startedAt: day, quality: 4)
        let view = snapshotView(AnalyticsSnapshot(sleep: [night]))
        #expect(view.sleepQuality.latest == 4)
    }

    private func nutritionDay(_ offset: Int) -> DailyNutrition {
        let day = local.date(byAdding: .day, value: -offset, to: local.startOfDay(for: now))!
        return DailyNutrition(dateInt: DateHelpers.dateToInt(day), kcal: 2000, protein: 100, carbs: 200, fat: 60, logged: true)
    }

    private func session(_ id: String, daysAgo: Int, exercise: String) -> TrainingSession {
        TrainingSession(
            id: id, startedAt: local.date(byAdding: .day, value: -daysAgo, to: local.startOfDay(for: now))!,
            duration: 3600, sets: [TrainingSet(exerciseId: exercise, reps: 5, weightKg: 100)])
    }

    @Test("a view with nothing logged has no data")
    func emptySnapshotHasNoData() {
        let view = snapshotView(AnalyticsSnapshot())
        #expect(view.hasNoData)
        #expect(view.defaultStrengthExerciseId == nil)
    }

    @Test("any one kind of record is enough to have data", arguments: [
        "nutrition", "sleep", "weight", "strength",
    ])
    func anyRecordMeansData(_ kind: String) {
        let day = local.startOfDay(for: now)
        let snapshot = switch kind {
        case "nutrition": AnalyticsSnapshot(nutrition: [nutritionDay(0)])
        case "sleep": AnalyticsSnapshot(sleep: [SleepNight(day: day, hours: 7, startedAt: day.addingTimeInterval(-3600))])
        case "weight": AnalyticsSnapshot(weighIns: [WeighIn(day: day, kg: 80)])
        default: AnalyticsSnapshot(sessions: [session("s", daysAgo: 0, exercise: "bench")])
        }
        #expect(!snapshotView(snapshot).hasNoData, "\(kind) alone is data")
    }

    @Test("an unlogged nutrition day is not data")
    func unloggedNutritionIsNotData() {
        var row = nutritionDay(0)
        row.logged = false
        #expect(snapshotView(AnalyticsSnapshot(nutrition: [row])).hasNoData)
    }

    @Test("the default strength exercise is the one trained on the most days")
    func defaultStrengthExerciseIsTheMostTrained() {
        let sessions = [
            session("b1", daysAgo: 6, exercise: "bench"), session("b2", daysAgo: 3, exercise: "bench"),
            session("b3", daysAgo: 0, exercise: "bench"), session("s1", daysAgo: 1, exercise: "squat"),
        ]
        #expect(snapshotView(AnalyticsSnapshot(sessions: sessions)).defaultStrengthExerciseId == "bench")
    }
}
