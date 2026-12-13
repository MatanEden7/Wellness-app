import Testing
import Foundation
import WellnessDomain
import WellnessModels
import WellnessServices
import WellnessTestSupport
@testable import WellnessStores

@Suite("Workouts — smart progression wiring (W-7)")
struct WorkoutProgressionTests {
    private let bench = Fixture.exercise(id: "bench", name: "Bench", primaryMuscle: "chest",
                                         movementPattern: .horizontalPush, mechanic: .compound, loadClass: .benchPattern)

    @MainActor private func finishedSession(_ h: StoreHarness, reps: [Int], kg: Double) async throws -> String {
        let s = try await h.workouts.startSession(templateId: "t")
        for (i, r) in reps.enumerated() {
            try await h.workouts.addSet(Fixture.setEntry(id: "\(s.id)-\(i)", sessionId: s.id, exerciseId: "bench",
                                                         orderIndex: i, reps: r, weight: kg))
        }
        h.clock.advance(by: 3600)
        try await h.workouts.endSession(s.id)
        return s.id
    }

    @Test("a finished session raises the template's weight and remembers it")
    @MainActor func appliesAndSaves() async throws {
        let h = try StoreHarness(now: at(2026, 3, 10, 8))
        let progression = SmartProgressionStore(defaults: TestDefaults.make())
        try await h.workouts.insertExercise(bench)
        try await h.workouts.insertTemplate(Fixture.workoutTemplate(id: "t", origin: .generated, exercises: [
            Fixture.templateExercise(id: "r", templateId: "t", exerciseId: "bench", sets: 3, reps: 8, weight: 60),
        ]))
        let id = try await finishedSession(h, reps: [8, 8, 8], kg: 60)

        let lifter = Fixture.profile(trainingExperience: "intermediate")
        let changes = await h.workouts.applySmartProgression(sessionId: id, profile: lifter, store: progression)

        #expect(changes.map(\.reason) == [.hitAllReps])
        #expect(h.workouts.templates.first?.exercises.first?.defaultWeight == 62.5)
        #expect(progression.load().processedSessionIds == [id])
        #expect(progression.load().latestChanges(templateId: "t").count == 1)
        // Finishing the same session again changes nothing.
        #expect(await h.workouts.applySmartProgression(sessionId: id, profile: lifter, store: progression).isEmpty)
        #expect(h.workouts.templates.first?.exercises.first?.defaultWeight == 62.5)
    }

    @Test("a beginner's first time sets the plan to the weight they found (start light)")
    @MainActor func beginnerStartsLight() async throws {
        let h = try StoreHarness(now: at(2026, 3, 10, 8))
        let progression = SmartProgressionStore(defaults: TestDefaults.make())
        try await h.workouts.insertExercise(bench)
        try await h.workouts.insertTemplate(Fixture.workoutTemplate(id: "t", origin: .generated, exercises: [
            Fixture.templateExercise(id: "r", templateId: "t", exerciseId: "bench", sets: 3, reps: 8, weight: 40),
        ]))
        let id = try await finishedSession(h, reps: [8, 8, 8], kg: 20)
        let changes = await h.workouts.applySmartProgression(
            sessionId: id, profile: Fixture.profile(), store: progression)
        #expect(changes.map(\.reason) == [.foundYourWeight])
        #expect(h.workouts.templates.first?.exercises.first?.defaultWeight == 20)
    }

    @Test("a session without a template, or one still open, is ignored")
    @MainActor func ignored() async throws {
        let h = try StoreHarness()
        let progression = SmartProgressionStore(defaults: TestDefaults.make())
        let open = try await h.workouts.startSession(templateId: nil)
        #expect(await h.workouts.applySmartProgression(sessionId: open.id, profile: nil, store: progression).isEmpty)
        #expect(await h.workouts.applySmartProgression(sessionId: "missing", profile: nil, store: progression).isEmpty)
        #expect(progression.load() == .init())
    }

    @Test("no deload without a cycle; a stalled deload shows for the next session")
    @MainActor func deloadLookup() async throws {
        let h = try StoreHarness(now: at(2026, 3, 10, 8))
        let progression = SmartProgressionStore(defaults: TestDefaults.make())
        #expect(await h.workouts.smartDeload(at: at(2026, 3, 10, 9), excludingSessionId: nil, store: progression) == nil)
        progression.save(.init(stallDeloadStart: at(2026, 3, 9), stallDeloadEnd: at(2026, 3, 16)))
        let deload = await h.workouts.smartDeload(at: at(2026, 3, 10, 9), excludingSessionId: nil, store: progression)
        #expect(deload?.reason == .stalled)
    }
}
