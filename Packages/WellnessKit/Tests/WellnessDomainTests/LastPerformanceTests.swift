import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessDomain

@Suite("Last performance and next weight")
struct LastPerformanceTests {
    private func set(_ i: Int, _ ex: String = "squat", reps: Int, kg: Double?) -> SetEntry {
        Fixture.setEntry(id: "\(ex)\(i)", exerciseId: ex, orderIndex: i, reps: reps, weight: kg)
    }

    @Test("previous sets come from the latest finished session with that exercise")
    func latestFinishedSession() {
        let older = Fixture.session(id: "old", startedAt: at(2026, 3, 1, 18), endedAt: at(2026, 3, 1, 19),
                                    sets: [set(0, reps: 5, kg: 90)])
        let newer = Fixture.session(id: "new", startedAt: at(2026, 3, 5, 18), endedAt: at(2026, 3, 5, 19),
                                    sets: [set(1, reps: 5, kg: 100), set(0, reps: 6, kg: 100), set(2, "bench", reps: 8, kg: 60)])
        let unfinished = Fixture.session(id: "open", startedAt: at(2026, 3, 8, 18), sets: [set(0, reps: 1, kg: 200)])
        let current = Fixture.session(id: "now", startedAt: at(2026, 3, 9, 18), endedAt: at(2026, 3, 9, 19),
                                      sets: [set(0, reps: 3, kg: 110)])
        let prev = LastPerformance.previousSets(
            exerciseId: "squat", in: [older, newer, unfinished, current], excludingSessionId: "now")
        #expect(prev.map(\.reps) == [6, 5])
        #expect(LastPerformance.previousSets(exerciseId: "deadlift", in: [newer]).isEmpty)
    }

    @Test("every rep at one weight earns the increment")
    func progressionWhenAllRepsHit() {
        let prev = [set(0, reps: 8, kg: 60), set(1, reps: 8, kg: 60), set(2, reps: 9, kg: 60)]
        #expect(LastPerformance.suggestedWeight(previous: prev, targetReps: 8) == 62.5)
    }

    @Test("a missed rep, mixed weights or no target keep the weight", arguments: [
        ([8, 7, 8], [60.0, 60, 60], Optional(8)),
        ([8, 8, 8], [60.0, 57.5, 60], Optional(8)),
        ([8, 8, 8], [60.0, 60, 60], nil),
    ])
    func noProgression(reps: [Int], kg: [Double], target: Int?) {
        let prev = zip(reps, kg).enumerated().map { set($0.offset, reps: $0.element.0, kg: $0.element.1) }
        #expect(LastPerformance.suggestedWeight(previous: prev, targetReps: target) == 60)
    }

    @Test("no loaded history means no suggestion")
    func noLoad() {
        #expect(LastPerformance.suggestedWeight(previous: [], targetReps: 8) == nil)
        #expect(LastPerformance.suggestedWeight(previous: [set(0, reps: 12, kg: nil)], targetReps: 10) == nil)
    }

    @Test("a set past last time's count compares with the last one")
    func comparableClamps() {
        let prev = [set(0, reps: 8, kg: 60), set(1, reps: 6, kg: 60)]
        #expect(LastPerformance.comparable(prev, at: 0)?.reps == 8)
        #expect(LastPerformance.comparable(prev, at: 5)?.reps == 6)
        #expect(LastPerformance.comparable([], at: 0) == nil)
    }
}
