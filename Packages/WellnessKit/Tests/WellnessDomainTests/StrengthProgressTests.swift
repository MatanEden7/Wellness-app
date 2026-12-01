import Testing
import Foundation
import WellnessModels
@testable import WellnessDomain

@Suite("StrengthProgress")
struct StrengthProgressTests {
    private let now = sundayMorning
    private var local: Calendar { localCalendar }

    @Test func e1rmComesFromTheBestSetNotTheHeaviest() {
        let day = local.startOfDay(for: now)
        let s = TrainingSession(id: "s", startedAt: day, duration: 3600, sets: [
            TrainingSet(exerciseId: "sq", reps: 1, weightKg: 100),
            TrainingSet(exerciseId: "sq", reps: 10, weightKg: 90),
        ])
        let p = buildExerciseProgress([s])["sq"]!
        let point = p.sessions[0]
        #expect(point.e1rm == estimatedOneRepMax(90, reps: 10)) // 120 > 100
        #expect(point.topWeightKg == 90)
        #expect(point.repsAtTopWeight == 10)
    }

    @Test func zeroRepSetsNeverCountAsTheTopSetOrAPersonalBest() {
        let d1 = local.startOfDay(for: now)
        let d2 = local.date(byAdding: .day, value: 7, to: d1)!
        let d3 = local.date(byAdding: .day, value: 14, to: d1)!
        let sessions = [
            TrainingSession(id: "1", startedAt: d1, duration: 60, sets: [TrainingSet(exerciseId: "b", reps: 5, weightKg: 80)]),
            TrainingSession(id: "2", startedAt: d2, duration: 60, sets: [TrainingSet(exerciseId: "b", reps: 5, weightKg: 82.5)]),
            TrainingSession(id: "3", startedAt: d3, duration: 60, sets: [
                TrainingSet(exerciseId: "b", reps: 0, weightKg: 300),
                TrainingSet(exerciseId: "b", reps: 4, weightKg: 70),
            ]),
        ]
        let progress = buildExerciseProgress(sessions)
        #expect(progress["b"]!.sessions.last!.topWeightKg == 70)
        let plateau = detectPlateaus(progress).first { $0.exerciseId == "b" }!
        #expect(!plateau.isPersonalBest)
    }

    @Test func plateauOrderIsDeterministicForTies() {
        let d = local.startOfDay(for: now)
        var sessions: [TrainingSession] = []
        for id in ["z", "a", "m"] {
            for i in 0..<3 {
                sessions.append(TrainingSession(
                    id: "\(id)\(i)", startedAt: local.date(byAdding: .day, value: i * 7, to: d)!, duration: 60,
                    sets: [TrainingSet(exerciseId: id, reps: 5, weightKg: 100)]
                ))
            }
        }
        for _ in 0..<20 {
            let order = detectPlateaus(buildExerciseProgress(sessions)).map(\.exerciseId)
            #expect(order == ["a", "m", "z"])
        }
    }
}
