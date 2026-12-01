import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessServices

// The Live Activity summary (WID-2), against a fixed `now`.

private let now = at(2026, 9, 30, 12, 0)

@Suite("LiveActivityPlanner")
struct LiveActivityPlannerTests {
    private let squat = Exercise(id: "sq", name: "Squat")
    private let bench = Exercise(id: "bp", name: "Bench")
    private func template() -> WorkoutTemplate {
        WorkoutTemplate(id: "t", name: "Push/Legs", exercises: [
            TemplateExercise(id: "1", templateId: "t", exerciseId: "sq", orderIndex: 0, defaultSets: 3),
            TemplateExercise(id: "r", templateId: "t", exerciseId: "rest", orderIndex: 1, isRest: true),
            TemplateExercise(id: "2", templateId: "t", exerciseId: "bp", orderIndex: 2, defaultSets: 2),
        ])
    }
    private func sets(_ ids: [String]) -> [SetEntry] {
        ids.enumerated().map { SetEntry(id: "s\($0.offset)", sessionId: "x", exerciseId: $0.element, orderIndex: $0.offset, reps: 5) }
    }

    @Test func startsOnTheFirstExerciseAndCountsRestRowsOut() {
        let s = LiveActivityPlanner.workoutSummary(
            session: WorkoutSession(id: "x", templateId: "t", startedAt: now), template: template(),
            exercises: [squat, bench], restEndDate: nil, now: now)
        #expect(s.exerciseName == "Squat" && s.currentSet == 1 && s.totalSets == 5)
        #expect(s.templateName == "Push/Legs" && s.restEndDate == nil)
    }

    @Test func advancesToTheNextExerciseAfterItsSetsAreDone() {
        let session = WorkoutSession(id: "x", templateId: "t", startedAt: now, sets: sets(["sq", "sq", "sq", "bp"]))
        let s = LiveActivityPlanner.workoutSummary(
            session: session, template: template(), exercises: [squat, bench], restEndDate: nil, now: now)
        #expect(s.exerciseName == "Bench" && s.currentSet == 5 && s.totalSets == 5)
    }

    @Test func aRunningRestIsKeptAndAFinishedOneIsDropped() {
        let session = WorkoutSession(id: "x", templateId: "t", startedAt: now)
        let running = LiveActivityPlanner.workoutSummary(
            session: session, template: template(), exercises: [squat], restEndDate: now.addingTimeInterval(45), now: now)
        #expect(running.restEndDate == now.addingTimeInterval(45))
        let over = LiveActivityPlanner.workoutSummary(
            session: session, template: template(), exercises: [squat], restEndDate: now.addingTimeInterval(-1), now: now)
        #expect(over.restEndDate == nil)                              // never a negative countdown
    }

    @Test func aSessionWithoutATemplateStillProducesASummary() {
        let session = WorkoutSession(id: "x", startedAt: now, sets: sets(["sq"]))
        let s = LiveActivityPlanner.workoutSummary(session: session, template: nil, exercises: [squat], restEndDate: nil, now: now)
        #expect(s.templateName == "" && s.exerciseName == "Squat" && s.currentSet == 2 && s.totalSets == 2)
    }
}
