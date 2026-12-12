import Testing
import Foundation
import WellnessModels
@testable import WellnessDomain

/// W-1: 30 / 45 / 60-minute sessions change how much fits in a template.
@Suite("Session length (W-1)")
struct SessionLengthTests {
    private func exercisesPerTemplate(minutes: Int, goal: String = "muscle_gain") -> [Int] {
        var n = 0
        let profile = generatorProfile(equipment: ["bodyweight", "dumbbells", "barbell_rack", "machines", "cable"], goal: goal)
        return WorkoutTemplateGenerator(profile: profile, language: .english, sessionSeconds: minutes * 60)
            .generateTemplates(allExercises: catalogExercisesEn) { n += 1; return "id\(n)" }
            .filter { $0.template.kind != .physio }
            .map(\.exercises.count)
    }

    @Test("the default is the 45-minute budget the generator always used")
    func defaultIsFortyFive() {
        var a = 0, b = 0
        let profile = generatorProfile()
        let implicit = WorkoutTemplateGenerator(profile: profile, language: .english)
            .generateTemplates(allExercises: catalogExercisesEn) { a += 1; return "id\(a)" }
        let explicit = WorkoutTemplateGenerator(profile: profile, language: .english, sessionSeconds: 45 * 60)
            .generateTemplates(allExercises: catalogExercisesEn) { b += 1; return "id\(b)" }
        #expect(implicit.map(\.exercises.count) == explicit.map(\.exercises.count))
        #expect(WorkoutTemplateGenerator(profile: profile, language: .english).sessionSeconds
                == WorkoutProgramming.targetSessionSeconds)
    }

    @Test("shorter sessions get fewer exercises, longer ones more", arguments: ["muscle_gain", "fat_loss", "maintenance"])
    func budgetScalesWithLength(goal: String) {
        let short = exercisesPerTemplate(minutes: 30, goal: goal)
        let normal = exercisesPerTemplate(minutes: 45, goal: goal)
        let long = exercisesPerTemplate(minutes: 60, goal: goal)
        #expect(!short.isEmpty && short.count == normal.count && normal.count == long.count)
        #expect(short.reduce(0, +) < normal.reduce(0, +))
        #expect(normal.reduce(0, +) < long.reduce(0, +))
    }

    @Test("budget per length matches WorkoutProgramming.exerciseBudget")
    func budgetMatchesProgramming() {
        let scheme = WorkoutProgramming.schemeFor("muscle_gain")
        let budgets = [30, 45, 60].map { WorkoutProgramming.exerciseBudget(scheme, budgetSeconds: $0 * 60) }
        #expect(budgets == budgets.sorted())
        #expect(Set(budgets).count == 3)
        for count in exercisesPerTemplate(minutes: 30) {
            #expect(count <= budgets[0])
        }
    }
}

@Suite("Workout weekdays")
struct WorkoutWeekdaysTests {
    @Test func spreadMatchesTheSchedule() {
        #expect(CalendarScheduleGenerator.workoutWeekdays(trainingDays: 3) == [1, 3, 5])
        #expect(CalendarScheduleGenerator.workoutWeekdays(trainingDays: 0) == [1])
        #expect(CalendarScheduleGenerator.workoutWeekdays(trainingDays: 9).count == 7)
        for days in 1...7 {
            #expect(CalendarScheduleGenerator.workoutWeekdays(trainingDays: days).count == days)
        }
    }
}
