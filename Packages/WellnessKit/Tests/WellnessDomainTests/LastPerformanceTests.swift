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

@Suite("Beginners start light (W-2)")
struct StartLightTests {
    private func set(_ i: Int, reps: Int, kg: Double?) -> SetEntry {
        Fixture.setEntry(id: "s\(i)", exerciseId: "squat", orderIndex: i, reps: reps, weight: kg)
    }

    @Test("a beginner with no weighted history starts light")
    func beginnerNoHistory() {
        #expect(LastPerformance.startsLight(experience: "beginner", isLoaded: true, previous: []))
        #expect(LastPerformance.startsLight(experience: nil, isLoaded: true, previous: []))
        #expect(LastPerformance.startsLight(experience: "beginner", isLoaded: true, previous: [set(0, reps: 10, kg: nil)]))
    }

    @Test("experience, a bodyweight exercise or any weighted set turn it off")
    func notStartLight() {
        #expect(!LastPerformance.startsLight(experience: "intermediate", isLoaded: true, previous: []))
        #expect(!LastPerformance.startsLight(experience: "advanced", isLoaded: true, previous: []))
        #expect(!LastPerformance.startsLight(experience: "beginner", isLoaded: false, previous: []))
        #expect(!LastPerformance.startsLight(experience: "beginner", isLoaded: true, previous: [set(0, reps: 8, kg: 20)]))
        #expect(!LastPerformance.startsLight(
            experience: "beginner", isLoaded: true, previous: [], loggedThisSession: [set(0, reps: 8, kg: 20)]))
    }

    @Test("the draft weight is empty while starting light, then follows what was logged")
    func draftWeight() {
        #expect(LastPerformance.draftWeight(
            lastThisSession: nil, previous: [], targetReps: 8, planWeight: 40, startLight: true) == 0)
        #expect(LastPerformance.draftWeight(
            lastThisSession: set(0, reps: 8, kg: 20), previous: [], targetReps: 8, planWeight: 40, startLight: false) == 20)
        #expect(LastPerformance.draftWeight(
            lastThisSession: nil, previous: [], targetReps: 8, planWeight: 40, startLight: false) == 40)
        let prev = [set(0, reps: 8, kg: 20), set(1, reps: 8, kg: 20)]
        #expect(LastPerformance.draftWeight(
            lastThisSession: nil, previous: prev, targetReps: 8, planWeight: 40, startLight: false) == 22.5)
    }

    @Test("with smart progression the plan's weight comes before last time's (W-7)")
    func draftWeightPlanFirst() {
        let prev = [set(0, reps: 8, kg: 20), set(1, reps: 8, kg: 20)]
        #expect(LastPerformance.draftWeight(
            lastThisSession: nil, previous: prev, targetReps: 8, planWeight: 25, startLight: false, planFirst: true) == 25)
        #expect(LastPerformance.draftWeight(
            lastThisSession: nil, previous: prev, targetReps: 8, planWeight: nil, startLight: false, planFirst: true) == 22.5)
        #expect(LastPerformance.draftWeight(
            lastThisSession: nil, previous: prev, targetReps: 8, planWeight: 25, startLight: true, planFirst: true) == 0)
        #expect(LastPerformance.draftWeight(
            lastThisSession: set(2, reps: 8, kg: 21), previous: prev, targetReps: 8, planWeight: 25, startLight: false,
            planFirst: true) == 21)
    }
}
