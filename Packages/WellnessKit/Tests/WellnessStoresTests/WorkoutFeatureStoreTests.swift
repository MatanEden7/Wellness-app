import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessStores

@Suite("Workouts — WorkoutFeatureStore")
struct WorkoutStoreTests {

    @Test("load populates templates and sessions")
    @MainActor func loadPopulates() async throws {
        let h = try StoreHarness()
        try await h.data.insertWorkoutTemplate(Fixture.workoutTemplate(id: "t1"))
        try await h.data.insertWorkoutSession(Fixture.session(id: "s1", endedAt: at(2026, 3, 10, 13)))
        #expect(h.workouts.templates.isEmpty)       // nothing loaded until asked

        await h.workouts.load()

        #expect(h.workouts.templates.map(\.id) == ["t1"])
        #expect(h.workouts.recentSessions.map(\.id) == ["s1"])
        #expect(h.workouts.activeSession == nil)
    }

    @Test("load on an empty store leaves everything empty")
    @MainActor func loadEmpty() async throws {
        let store = try StoreHarness().workouts
        await store.load()
        #expect(store.templates.isEmpty)
        #expect(store.recentSessions.isEmpty)
    }

    @Test("startSession creates active session")
    @MainActor func startSession() async throws {
        let h = try StoreHarness(now: at(2026, 3, 10, 8))
        let session = try await h.workouts.startSession(templateId: nil)
        #expect(h.workouts.activeSession?.id == session.id)
        #expect(h.workouts.recentSessions.count == 1)
        #expect(session.startedAt == at(2026, 3, 10, 8))   // stamped from the injected clock
        #expect(session.endedAt == nil)
    }

    @Test("a second startSession while one is open returns the open session instead of starting another (WO-4)")
    @MainActor func secondStartReturnsOpenSession() async throws {
        let h = try StoreHarness()
        let first = try await h.workouts.startSession(templateId: "push")
        h.clock.advance(by: 60)
        let second = try await h.workouts.startSession(templateId: "pull")

        #expect(second.id == first.id)
        #expect(second.templateId == "push")
        #expect(h.workouts.recentSessions.count == 1)
        #expect(try await h.data.allWorkoutSessions().count == 1)
    }

    @Test("startSession records the template and the calendar event it came from")
    @MainActor func startSessionLinks() async throws {
        let h = try StoreHarness()
        let session = try await h.workouts.startSession(templateId: "t1", sourceEventId: "ev-1")
        let stored = try #require(try await h.data.workoutSession(byId: session.id))
        #expect(stored.templateId == "t1")
        #expect(stored.sourceEventId == "ev-1")
    }

    @Test("endSession clears active and sets endedAt")
    @MainActor func endSession() async throws {
        let store = try StoreHarness().workouts
        let session = try await store.startSession(templateId: nil)
        try await store.endSession(session.id)
        #expect(store.activeSession == nil)
        let ended = await store.session(byId: session.id)
        #expect(ended?.endedAt != nil)
    }

    @Test("endSession stamps the injected clock")
    @MainActor func endSessionStampsClock() async throws {
        let h = try StoreHarness(now: at(2026, 3, 10, 8))
        let session = try await h.workouts.startSession(templateId: nil)
        h.clock.advance(by: 3600)

        try await h.workouts.endSession(session.id)

        let ended = try #require(await h.workouts.session(byId: session.id))
        #expect(ended.endedAt == at(2026, 3, 10, 9))
        #expect(ended.duration == 3600)
        #expect(h.workouts.recentSessions.first?.isCompleted == true)
    }

    @Test("endSession tells onSessionFinished which session ended")
    @MainActor func endSessionNotifies() async throws {
        let h = try StoreHarness()
        var finished: [WorkoutSession] = []
        h.workouts.onSessionFinished = { finished.append($0) }
        let session = try await h.workouts.startSession(templateId: nil, sourceEventId: "ev-1")

        try await h.workouts.endSession(session.id)

        #expect(finished.map(\.id) == [session.id])
        #expect(finished.first?.sourceEventId == "ev-1")
        #expect(finished.first?.endedAt == h.clock.now)
    }

    @Test("deleteSession removes from recentSessions")
    @MainActor func deleteSession() async throws {
        let h = try StoreHarness()
        let session = try await h.workouts.startSession(templateId: nil)
        try await h.workouts.deleteSession(id: session.id)
        #expect(h.workouts.recentSessions.isEmpty)
        #expect(h.workouts.activeSession == nil)
        #expect(try await h.data.allWorkoutSessions().isEmpty)
    }

    @Test("template CRUD and favorites")
    @MainActor func templateCRUD() async throws {
        let store = try StoreHarness().workouts
        try await store.insertTemplate(Fixture.workoutTemplate(id: "t1", name: "Push Day", isFavorite: false))
        #expect(store.templates.count == 1)
        #expect(store.favoriteTemplates.isEmpty)
        try await store.toggleFavorite(id: "t1")
        #expect(store.favoriteTemplates.count == 1)
        try await store.deleteTemplate(id: "t1")
        #expect(store.templates.isEmpty)
    }

    @Test("exercise CRUD through feature store")
    @MainActor func exerciseCRUD() async throws {
        let store = try StoreHarness().workouts
        try await store.insertExercise(Fixture.exercise(id: "e1", name: "Squat", primaryMuscle: "quads"))
        #expect(store.exercise(byId: "e1")?.name == "Squat")
        try await store.deleteExercise(id: "e1")
        #expect(store.exercise(byId: "e1") == nil)
    }

    @Test("updateExercise rewrites the stored exercise and refreshes the loaded list")
    @MainActor func updateExercise() async throws {
        let h = try StoreHarness()
        try await h.workouts.insertExercise(Fixture.exercise(id: "e1", name: "Squat", primaryMuscle: "quads"))

        try await h.workouts.updateExercise(Fixture.exercise(id: "e1", name: "Front Squat", primaryMuscle: "quads"))

        #expect(h.workouts.exercise(byId: "e1")?.name == "Front Squat")
        #expect(h.workouts.allExercises.count == 1)
        #expect(try await h.data.exercise(byId: "e1")?.name == "Front Squat")
    }

    // MARK: Sets

    @Test("addSet, updateSet and deleteSet round-trip through storage and show in the active session")
    @MainActor func setLifecycle() async throws {
        let h = try StoreHarness()
        let session = try await h.workouts.startSession(templateId: nil)
        func set(_ id: String, order: Int, reps: Int, weight: Double? = nil) -> SetEntry {
            Fixture.setEntry(id: id, sessionId: session.id, orderIndex: order, reps: reps, weight: weight)
        }

        try await h.workouts.addSet(set("a", order: 0, reps: 10, weight: 60))
        try await h.workouts.addSet(set("b", order: 1, reps: 8, weight: 65))
        #expect(h.workouts.activeSession?.sets.map(\.id) == ["a", "b"])
        #expect(try await h.data.setEntries(bySessionId: session.id).map(\.id) == ["a", "b"])

        try await h.workouts.updateSet(set("a", order: 0, reps: 12, weight: 62.5))
        let updated = try #require(h.workouts.activeSession?.sets.first { $0.id == "a" })
        #expect(updated.reps == 12)
        #expect(updated.weight == 62.5)
        #expect(try await h.data.setEntries(bySessionId: session.id).first { $0.id == "a" }?.reps == 12)
        #expect(h.workouts.recentSessions.first?.sets.first { $0.id == "a" }?.reps == 12)

        try await h.workouts.deleteSet(id: "a")
        #expect(h.workouts.activeSession?.sets.map(\.id) == ["b"])
        #expect(try await h.data.setEntries(bySessionId: session.id).map(\.id) == ["b"])
    }

    @Test("adding a set reloads from storage, so an open session written directly becomes the active one")
    @MainActor func addSetReloadsActiveSession() async throws {
        let h = try StoreHarness()
        // Written behind the feature store's back, as a restore or another writer would.
        try await h.data.insertWorkoutSession(Fixture.session(id: "open", startedAt: at(2026, 3, 10, 7)))
        #expect(h.workouts.activeSession == nil)

        try await h.workouts.addSet(Fixture.setEntry(id: "a", sessionId: "open"))

        // reloadActiveSession only refreshes a known session, but it ends in `load()`.
        #expect(h.workouts.activeSession?.id == "open")
        #expect(h.workouts.activeSession?.sets.map(\.id) == ["a"])
    }

    @Test("reloading refreshes an active session whose sets were changed directly in storage")
    @MainActor func reloadRefreshesActiveSession() async throws {
        let h = try StoreHarness()
        let session = try await h.workouts.startSession(templateId: nil)
        try await h.data.insertSetEntry(Fixture.setEntry(id: "x", sessionId: session.id, reps: 5))
        #expect(h.workouts.activeSession?.sets.isEmpty == true)     // stale

        try await h.workouts.addSet(Fixture.setEntry(id: "y", sessionId: session.id, orderIndex: 1, reps: 6))

        #expect(h.workouts.activeSession?.sets.map(\.id) == ["x", "y"])
    }

    // MARK: Templates

    @Test("updateTemplate persists content edits and exercise adds, removals and changes, and keeps favorite and origin")
    @MainActor func updateTemplatePersists() async throws {
        let h = try StoreHarness()
        func ex(_ id: String, order: Int, weight: Double? = nil) -> TemplateExercise {
            Fixture.templateExercise(id: id, templateId: "t", orderIndex: order, weight: weight)
        }
        try await h.workouts.insertTemplate(Fixture.workoutTemplate(
            id: "t", name: "Push", origin: .generated, customRest: true, isFavorite: true,
            exercises: [ex("a", order: 0, weight: 40), ex("b", order: 1)]))

        // Edit like the editor: same id, fresh model with defaults for the protected fields.
        try await h.workouts.updateTemplate(Fixture.workoutTemplate(
            id: "t", name: "Push v2", notes: "heavier", exercises: [
                ex("a", order: 0, weight: 50),     // re-weighted
                ex("c", order: 1),                 // added
            ]))                                    // b removed

        let saved = try #require(h.workouts.templates.first { $0.id == "t" })
        #expect(saved.name == "Push v2")
        #expect(saved.notes == "heavier")
        #expect(saved.exercises.map(\.id) == ["a", "c"])
        #expect(saved.exercises.first { $0.id == "a" }?.defaultWeight == 50)
        #expect(saved.isFavorite)
        #expect(saved.customRest)
        #expect(saved.origin == .generated)
        #expect(try await h.data.templateExercises(byTemplateId: "t").map(\.id) == ["a", "c"])
    }

    // MARK: Ranges

    @Test("sessionsInRange includes a session starting at the range start and excludes one starting at its end")
    @MainActor func sessionsInRangeBoundaries() async throws {
        let h = try StoreHarness()
        let start = at(2026, 3, 9, 0), end = at(2026, 3, 10, 0)
        for (id, when) in [("before", start.addingTimeInterval(-1)), ("atStart", start),
                           ("inside", at(2026, 3, 9, 18)), ("atEnd", end)] {
            try await h.data.insertWorkoutSession(Fixture.session(id: id, startedAt: when))
        }

        let found = await h.workouts.sessionsInRange(start: start, end: end)

        #expect(Set(found.map(\.id)) == ["atStart", "inside"])
    }

    @Test("history returns more than the 20 recent sessions")
    @MainActor func historyIsNotCapped() async throws {
        let h = try StoreHarness()
        for n in 0..<25 {
            try await h.data.insertWorkoutSession(Fixture.session(
                id: "s\(n)", startedAt: at(2026, 3, 1).addingTimeInterval(Double(n) * 60), endedAt: at(2026, 3, 2)))
        }
        await h.workouts.load()
        #expect(h.workouts.recentSessions.count == 20)
        #expect(await h.workouts.history().count == 25)
        #expect(await h.workouts.history(limit: 3).map(\.id) == ["s24", "s23", "s22"])
    }

    // MARK: Errors

    @Test("perform reports a failure through lastError and returns false; clearError resets it")
    @MainActor func performAndClearError() async throws {
        let store = try StoreHarness().workouts
        #expect(await store.perform("save") { } == true)
        #expect(store.lastError == nil)

        #expect(await store.perform("save") { throw InjectedFailure() } == false)
        #expect(store.lastError == "save")

        store.clearError()
        #expect(store.lastError == nil)
    }

    @Test("a failed load sets lastError and keeps what was already loaded")
    @MainActor func failedLoadKeepsState() async throws {
        let h = try StoreHarness()
        let store = h.flakyWorkouts()
        try await store.insertTemplate(Fixture.workoutTemplate(id: "t"))
        let session = try await store.startSession(templateId: nil)

        h.flaky.failing = true
        await store.load()

        #expect(store.lastError == "load")
        #expect(store.templates.map(\.id) == ["t"])
        #expect(store.activeSession?.id == session.id)
        #expect(store.isLoading == false)
    }

    @Test("failed history and exercise loads set lastError and return or keep nothing new")
    @MainActor func failedSecondaryLoads() async throws {
        let h = try StoreHarness()
        let store = h.flakyWorkouts()
        try await store.insertExercise(Fixture.exercise(id: "e"))

        h.flaky.failing = true
        #expect(await store.history().isEmpty)
        #expect(store.lastError == "history")
        store.clearError()
        await store.loadExercises()
        #expect(store.lastError == "loadExercises")
        #expect(store.allExercises.map(\.id) == ["e"])        // unchanged
        #expect(await store.sessionsInRange(start: at(2026, 3, 1, 0), end: at(2026, 3, 11, 0)).isEmpty)
    }

    @Test("a failed startSession throws and leaves no active session")
    @MainActor func failedStartLeavesNothing() async throws {
        let h = try StoreHarness()
        let store = h.flakyWorkouts()

        h.flaky.failing = true
        await #expect(throws: InjectedFailure.self) { try await store.startSession(templateId: nil) }

        #expect(store.activeSession == nil)
        #expect(store.recentSessions.isEmpty)
        h.flaky.failing = false
        #expect(try await h.data.allWorkoutSessions().isEmpty)
    }

    @Test("a failed endSession throws and the session stays active and open")
    @MainActor func failedEndKeepsSessionOpen() async throws {
        let h = try StoreHarness()
        let store = h.flakyWorkouts()
        let session = try await store.startSession(templateId: nil)
        var finished = 0
        store.onSessionFinished = { _ in finished += 1 }

        h.flaky.failing = true
        await #expect(throws: InjectedFailure.self) { try await store.endSession(session.id) }

        #expect(store.activeSession?.id == session.id)
        #expect(store.activeSession?.endedAt == nil)
        #expect(finished == 0)
        h.flaky.failing = false
        #expect(try await h.data.workoutSession(byId: session.id)?.endedAt == nil)
    }

    @Test("a failed addSet throws and the active session keeps its sets")
    @MainActor func failedAddSetKeepsSets() async throws {
        let h = try StoreHarness()
        let store = h.flakyWorkouts()
        let session = try await store.startSession(templateId: nil)
        try await store.addSet(Fixture.setEntry(id: "a", sessionId: session.id))

        h.flaky.failing = true
        await #expect(throws: InjectedFailure.self) {
            try await store.addSet(Fixture.setEntry(id: "b", sessionId: session.id, orderIndex: 1))
        }

        #expect(store.activeSession?.sets.map(\.id) == ["a"])
        h.flaky.failing = false
        #expect(try await h.data.setEntries(bySessionId: session.id).map(\.id) == ["a"])
    }

    @Test("toggleFavorite persists the new value")
    @MainActor func favoritePersists() async throws {
        let h = try StoreHarness()
        try await h.workouts.insertTemplate(Fixture.workoutTemplate(id: "t"))
        try await h.workouts.toggleFavorite(id: "t")
        #expect(try await h.data.workoutTemplate(byId: "t")?.isFavorite == true)
        try await h.workouts.toggleFavorite(id: "t")
        #expect(try await h.data.workoutTemplate(byId: "t")?.isFavorite == false)
    }

    @Test("toggleFavorite rolls the UI back when the save fails")
    @MainActor func favoriteRollsBackOnFailure() async throws {
        let h = try StoreHarness()
        let store = h.flakyWorkouts()
        try await store.insertTemplate(Fixture.workoutTemplate(id: "t"))

        h.flaky.failing = true
        await #expect(throws: InjectedFailure.self) { try await store.toggleFavorite(id: "t") }

        #expect(store.templates.first?.isFavorite == false)   // the optimistic flip was undone
        #expect(store.favoriteTemplates.isEmpty)
        h.flaky.failing = false
        #expect(try await h.data.workoutTemplate(byId: "t")?.isFavorite == false)
    }

    @Test("a failed deleteSession leaves the session listed, as the meal store does (DATA-11)")
    @MainActor func failedDeleteSessionKeepsRow() async throws {
        let h = try StoreHarness()
        let store = h.flakyWorkouts()
        try await h.data.insertWorkoutSession(Fixture.session(id: "s", endedAt: at(2026, 3, 10, 13)))
        await store.load()

        h.flaky.failing = true
        await #expect(throws: InjectedFailure.self) { try await store.deleteSession(id: "s") }

        h.flaky.failing = false
        #expect(try await h.data.allWorkoutSessions().map(\.id) == ["s"])   // still stored
        withKnownIssue("WorkoutFeatureStore.deleteSession removes the row before the delete and never puts it back when it throws") {
            #expect(store.recentSessions.map(\.id) == ["s"])
        }
    }

    @Test("a failed deleteTemplate leaves the template listed, as the meal store does (DATA-11)")
    @MainActor func failedDeleteTemplateKeepsRow() async throws {
        let h = try StoreHarness()
        let store = h.flakyWorkouts()
        try await store.insertTemplate(Fixture.workoutTemplate(id: "t"))

        h.flaky.failing = true
        await #expect(throws: InjectedFailure.self) { try await store.deleteTemplate(id: "t") }

        h.flaky.failing = false
        #expect(try await h.data.allWorkoutTemplates().map(\.id) == ["t"])   // still stored
        withKnownIssue("WorkoutFeatureStore.deleteTemplate removes the row before the delete and never puts it back when it throws") {
            #expect(store.templates.map(\.id) == ["t"])
        }
    }
}
