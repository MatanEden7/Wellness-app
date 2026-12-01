import Testing
import Foundation
import WellnessModels
@testable import WellnessDomain

@Suite("WorkoutProgramming")
struct WorkoutProgrammingTests {
    @Test("weekly sets per muscle grow with experience",
          arguments: [
            ("muscle_gain", "beginner", 10), ("muscle_gain", "intermediate", 14), ("muscle_gain", "advanced", 18),
            ("fat_loss", "beginner", 8), ("fat_loss", "intermediate", 12), ("fat_loss", "advanced", 16),
            ("maintenance", "beginner", 6), ("maintenance", "intermediate", 10), ("maintenance", "advanced", 14),
          ])
    func weeklySetsGrowWithExperience(goal: String, experience: String, expected: Int) {
        #expect(WorkoutProgramming.weeklySetsPerMuscle(goal: goal, experience: experience) == expected)
    }

    @Test("rehab volume is capped at six sets however experienced the client is",
          arguments: [("beginner", 4), ("intermediate", 6), ("advanced", 6)])
    func rehabVolumeIsCapped(experience: String, expected: Int) {
        #expect(WorkoutProgramming.weeklySetsPerMuscle(goal: "mobility_rehab", experience: experience) == expected)
    }

    @Test("an unknown goal or experience falls back to the maintenance beginner baseline")
    func unknownGoalAndExperienceFallBack() {
        #expect(WorkoutProgramming.weeklySetsPerMuscle(goal: "something_else", experience: "beginner") == 6)
        #expect(WorkoutProgramming.weeklySetsPerMuscle(goal: "maintenance", experience: "expert") == 6)
        #expect(WorkoutProgramming.weeklySetsPerMuscle(goal: "muscle_gain", experience: "") == 10)
    }

    @Test("a compound lift is timed as work, rest between sets, and two warm-up ramps")
    func compoundDuration() {
        // 3 sets of 10 at 3 s/rep = 30 s each; 2 rests of 60 s; plus 2 x 45 s of ramp.
        #expect(WorkoutProgramming.exerciseDurationSeconds(sets: 3, reps: 10, restSeconds: 60, isCompound: true)
                == 3 * 30 + 2 * 60 + 90)
    }

    @Test("an isolation lift has no warm-up ramp, and high reps move faster (2.5 s a rep)")
    func isolationDuration() {
        #expect(WorkoutProgramming.exerciseDurationSeconds(sets: 3, reps: 10, restSeconds: 60, isCompound: false) == 210)
        // 2 sets of 14 at 2.5 s/rep = 35 s each; one 45 s rest.
        #expect(WorkoutProgramming.exerciseDurationSeconds(sets: 2, reps: 14, restSeconds: 45, isCompound: false) == 115)
        #expect(WorkoutProgramming.secondsPerRep(12) == 3 && WorkoutProgramming.secondsPerRep(13) == 2.5)
    }

    @Test("a session is the warm-up plus every exercise")
    func sessionDuration() {
        let compound = Prescription(sets: 3, reps: 10, restSeconds: 60, isCompound: true)       // 300 s
        let isolation = Prescription(sets: 3, reps: 10, restSeconds: 60, isCompound: false)     // 210 s
        #expect(WorkoutProgramming.sessionDurationSeconds([]) == WorkoutProgramming.warmupSeconds)
        #expect(WorkoutProgramming.sessionDurationSeconds([compound, isolation]) == 300 + 300 + 210)
    }

    @Test("a prescription carries its load only when it has one")
    func prescriptionLoad() {
        #expect(Prescription(sets: 3, reps: 8, restSeconds: 90, isCompound: true).weightKg == nil)
        let loaded = Prescription(sets: 4, reps: 5, restSeconds: 180, isCompound: true, weightKg: 82.5)
        #expect(loaded.weightKg == 82.5 && loaded.sets == 4 && loaded.reps == 5)
        #expect(loaded.restSeconds == 180 && loaded.isCompound)
    }
}
