import Testing
import Foundation
import WellnessModels
@testable import WellnessDomain

@Suite("GoalScoring")
struct GoalScoringTests {
    private let now = sundayMorning
    private var local: Calendar { localCalendar }

    @Test func nonSleepTrackersCanHaveAPerfectDay() {
        let targets = GoalTargets(calorieGoal: 2000, proteinGoal: 100, trainingDaysPerWeek: 3, tracksSleep: false)
        #expect(!targets.applicable.contains(.sleep))
        let day = local.startOfDay(for: now)
        let range = DateRange(day, local.date(byAdding: .day, value: 1, to: day)!)
        let nutrition = [DailyNutrition(dateInt: DateHelpers.dateToInt(day), kcal: 2000, protein: 110, carbs: 200, fat: 60, logged: true)]
        let session = TrainingSession(id: "t", startedAt: day, duration: 3600, sets: [])
        let days = GoalScoring.scoreGoalDays(range: range, targets: targets, nutrition: nutrition, sessions: [session], sleep: [])
        #expect(days.count == 1)
        #expect(days[0].isPerfect)
        #expect(!days[0].met.contains(.sleep))
    }

    @Test func sleepTrackersStillScoreSleep() {
        let targets = GoalTargets(sleepGoalHours: 8, tracksSleep: true)
        #expect(targets.applicable == [.sleep])
        let day = local.startOfDay(for: now)
        let range = DateRange(day, local.date(byAdding: .day, value: 1, to: day)!)
        let night = SleepNight(day: day, hours: 8, startedAt: day.addingTimeInterval(-3600))
        let days = GoalScoring.scoreGoalDays(range: range, targets: targets, nutrition: [], sessions: [], sleep: [night])
        #expect(days[0].isPerfect)
    }
}
