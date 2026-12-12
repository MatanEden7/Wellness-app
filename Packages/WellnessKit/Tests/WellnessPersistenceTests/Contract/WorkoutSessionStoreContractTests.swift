import Testing
import Foundation
import WellnessModels
import WellnessPersistence
import WellnessTestSupport

@Suite("WorkoutSessionStore contract")
struct WorkoutSessionStoreContractTests {

    private func set(_ id: String, session: String = "s", order: Int = 0, reps: Int = 10, weight: Double? = nil) -> SetEntry {
        Fixture.setEntry(id: id, sessionId: session, orderIndex: order, reps: reps, weight: weight)
    }

    @Test("insert stores the session with its sets", arguments: StoreBackend.allCases)
    func insertRoundTrips(backend: StoreBackend) async throws {
        let sessions = try backend.makeStores().sessions
        let session = Fixture.session(
            id: "s", templateId: "wt", startedAt: at(2026, 3, 1, 9), endedAt: at(2026, 3, 1, 10),
            note: "good", sourceEventId: "ev", sets: [set("a", weight: 80)])
        try await sessions.insertWorkoutSession(session)

        #expect(try await sessions.workoutSession(byId: "s") == session)
        #expect(try await sessions.allWorkoutSessions() == [session])
        #expect(try await sessions.recentWorkoutSessions(limit: 5) == [session])
        #expect(try await sessions.workoutSession(byId: "missing") == nil)
    }

    @Test("sets come back in orderIndex order whatever order they were inserted in", arguments: StoreBackend.allCases)
    func setsAreOrdered(backend: StoreBackend) async throws {
        let sessions = try backend.makeStores().sessions
        try await sessions.insertWorkoutSession(Fixture.session(
            id: "s", sets: [set("c", order: 2), set("a", order: 0), set("b", order: 1)]))

        #expect(try await sessions.setEntries(bySessionId: "s").map(\.id) == ["a", "b", "c"])
        #expect(try await sessions.workoutSession(byId: "s")?.sets.map(\.id) == ["a", "b", "c"])
        #expect(try await sessions.allWorkoutSessions().first?.sets.map(\.id) == ["a", "b", "c"])
    }

    @Test("insert of an existing id upserts instead of duplicating", arguments: StoreBackend.allCases)
    func insertUpserts(backend: StoreBackend) async throws {
        let sessions = try backend.makeStores().sessions
        try await sessions.insertWorkoutSession(Fixture.session(id: "s", note: "old", sets: [set("a")]))
        try await sessions.insertWorkoutSession(Fixture.session(id: "s", note: "new", sets: [set("a")]))

        let all = try await sessions.allWorkoutSessions()
        #expect(all.count == 1)
        #expect(all.first?.note == "new")
        #expect(try await sessions.setEntries(bySessionId: "s").count == 1)
    }

    @Test("update rewrites template, times and note; the sets are untouched", arguments: StoreBackend.allCases)
    func updateRewrites(backend: StoreBackend) async throws {
        let sessions = try backend.makeStores().sessions
        let start = at(2026, 3, 1, 9)
        try await sessions.insertWorkoutSession(Fixture.session(id: "s", startedAt: start, sets: [set("a")]))

        try await sessions.updateWorkoutSession(Fixture.session(
            id: "s", templateId: "wt", startedAt: start, endedAt: at(2026, 3, 1, 10), note: "done"))

        let stored = try #require(try await sessions.workoutSession(byId: "s"))
        #expect(stored.templateId == "wt")
        #expect(stored.endedAt == at(2026, 3, 1, 10))
        #expect(stored.note == "done")
        #expect(stored.isCompleted)
        #expect(stored.sets.map(\.id) == ["a"])
    }

    @Test("update of an id that does not exist stores nothing", arguments: StoreBackend.allCases)
    func updateOfMissingIsNoOp(backend: StoreBackend) async throws {
        let sessions = try backend.makeStores().sessions
        try await sessions.updateWorkoutSession(Fixture.session(id: "ghost"))
        #expect(try await sessions.allWorkoutSessions().isEmpty)
    }

    @Test("delete hides the session from every read method and removes its sets", arguments: StoreBackend.allCases)
    func deleteHidesSessionAndChildren(backend: StoreBackend) async throws {
        let sessions = try backend.makeStores().sessions
        let start = at(2026, 3, 1, 9)
        try await sessions.insertWorkoutSession(Fixture.session(id: "gone", startedAt: start, sets: [set("ga", session: "gone")]))
        try await sessions.insertWorkoutSession(Fixture.session(id: "kept", startedAt: start, sets: [set("ka", session: "kept")]))

        try await sessions.deleteWorkoutSession(id: "gone")

        #expect(try await sessions.workoutSession(byId: "gone") == nil)
        #expect(try await sessions.allWorkoutSessions().map(\.id) == ["kept"])
        #expect(try await sessions.recentWorkoutSessions(limit: 10).map(\.id) == ["kept"])
        #expect(try await sessions.workoutSessionsInRange(start: at(2026, 3, 1, 0), end: at(2026, 3, 2, 0)).map(\.id) == ["kept"])
        #expect(try await sessions.setEntries(bySessionId: "gone").isEmpty)
        #expect(try await sessions.setEntries(bySessionId: "kept").map(\.id) == ["ka"])
    }

    @Test("re-inserting a deleted session id revives it", arguments: StoreBackend.allCases)
    func reinsertRevives(backend: StoreBackend) async throws {
        let sessions = try backend.makeStores().sessions
        try await sessions.insertWorkoutSession(Fixture.session(id: "s", note: "A"))
        try await sessions.deleteWorkoutSession(id: "s")
        try await sessions.insertWorkoutSession(Fixture.session(id: "s", note: "B"))

        #expect(try await sessions.allWorkoutSessions().map(\.note) == ["B"])
    }

    @Test("recentWorkoutSessions returns `limit` live sessions newest first, even when the newest are deleted",
          arguments: StoreBackend.allCases)
    func recentFiltersBeforeLimit(backend: StoreBackend) async throws {
        let sessions = try backend.makeStores().sessions
        for n in 0..<6 {
            try await sessions.insertWorkoutSession(Fixture.session(
                id: "w\(n)", startedAt: at(2026, 3, 1).addingTimeInterval(Double(n))))
        }
        try await sessions.deleteWorkoutSession(id: "w5")
        try await sessions.deleteWorkoutSession(id: "w4")

        #expect(try await sessions.recentWorkoutSessions(limit: 3).map(\.id) == ["w3", "w2", "w1"])
        #expect(try await sessions.recentWorkoutSessions(limit: 1).map(\.id) == ["w3"])
    }

    @Test("set methods add, rewrite and remove one set; the session carries the result", arguments: StoreBackend.allCases)
    func setLifecycle(backend: StoreBackend) async throws {
        let sessions = try backend.makeStores().sessions
        try await sessions.insertWorkoutSession(Fixture.session(id: "s", sets: [set("a", order: 0)]))
        try await sessions.insertWorkoutSession(Fixture.session(id: "other", sets: [set("o", session: "other")]))

        try await sessions.insertSetEntry(set("b", order: 1))
        #expect(try await sessions.setEntries(bySessionId: "s").map(\.id) == ["a", "b"])

        try await sessions.updateSetEntry(set("a", order: 0, reps: 12, weight: 82.5))
        let rewritten = try await sessions.setEntries(bySessionId: "s")
        #expect(rewritten.first { $0.id == "a" }?.reps == 12)
        #expect(rewritten.first { $0.id == "a" }?.weight == 82.5)
        #expect(rewritten.first { $0.id == "b" }?.reps == 10)

        try await sessions.deleteSetEntry(id: "a")
        #expect(try await sessions.setEntries(bySessionId: "s").map(\.id) == ["b"])
        #expect(try await sessions.workoutSession(byId: "s")?.sets.map(\.id) == ["b"])
        #expect(try await sessions.setEntries(bySessionId: "other").map(\.id) == ["o"])
    }

    @Test("insertSetEntry of an existing id upserts; updating a missing set stores nothing", arguments: StoreBackend.allCases)
    func setUpsertAndMissingUpdate(backend: StoreBackend) async throws {
        let sessions = try backend.makeStores().sessions
        try await sessions.insertWorkoutSession(Fixture.session(id: "s", sets: [set("a", reps: 5)]))
        try await sessions.insertSetEntry(set("a", reps: 6))
        try await sessions.updateSetEntry(set("ghost"))

        let sets = try await sessions.setEntries(bySessionId: "s")
        #expect(sets.map(\.id) == ["a"])
        #expect(sets.first?.reps == 6)
    }

    @Test("workoutSessionsInRange includes startedAt == start and excludes startedAt == end",
          arguments: StoreBackend.allCases)
    func rangeBoundaries(backend: StoreBackend) async throws {
        let sessions = try backend.makeStores().sessions
        let start = at(2026, 3, 2, 0), end = at(2026, 3, 3, 0)
        for (id, when) in [("before", start.addingTimeInterval(-1)), ("atStart", start),
                           ("inside", at(2026, 3, 2, 12)), ("justBeforeEnd", end.addingTimeInterval(-1)),
                           ("atEnd", end)] {
            try await sessions.insertWorkoutSession(Fixture.session(id: id, startedAt: when, sets: [set("\(id)-s", session: id)]))
        }

        let found = try await sessions.workoutSessionsInRange(start: start, end: end)
        #expect(Set(found.map(\.id)) == ["atStart", "inside", "justBeforeEnd"])
        #expect(found.first { $0.id == "inside" }?.sets.map(\.id) == ["inside-s"])
    }

    @Test("workoutSessions(containingExercises:) returns only sessions with those exercises, trimmed to their sets (PERF-2)",
          arguments: StoreBackend.allCases)
    func sessionsContainingExercises(backend: StoreBackend) async throws {
        let sessions = try backend.makeStores().sessions
        func s(_ id: String, _ sets: [(String, String)]) -> WorkoutSession {
            Fixture.session(id: id, startedAt: at(2026, 3, 1, 9), endedAt: at(2026, 3, 1, 10),
                            sets: sets.enumerated().map { i, p in
                                Fixture.setEntry(id: p.0, sessionId: id, exerciseId: p.1, orderIndex: i) })
        }
        try await sessions.insertWorkoutSession(s("x", [("x1", "bench"), ("x2", "squat")]))
        try await sessions.insertWorkoutSession(s("y", [("y1", "row")]))
        try await sessions.insertWorkoutSession(s("z", [("z1", "bench")]))
        try await sessions.deleteWorkoutSession(id: "z")

        let found = try await sessions.workoutSessions(containingExercises: ["bench"])
        #expect(found.map(\.id) == ["x"])
        #expect(found.first?.sets.map(\.id) == ["x1"])
        #expect(found.first?.endedAt == at(2026, 3, 1, 10))
        #expect(try await sessions.workoutSessions(containingExercises: []).isEmpty)
    }
}
