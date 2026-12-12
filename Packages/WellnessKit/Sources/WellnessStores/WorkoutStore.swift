import Foundation
import Observation
import os
import SwiftUI
import WellnessModels
import WellnessPersistence
import WellnessDomain

@MainActor @Observable
public final class WorkoutFeatureStore {
    public private(set) var templates: [WorkoutTemplate] = []
    public private(set) var recentSessions: [WorkoutSession] = []
    public private(set) var activeSession: WorkoutSession?
    public private(set) var allExercises: [Exercise] = []
    public private(set) var isLoading = false

    /// Set when a load or save fails so screens can show it (ARC-7); cleared by
    /// `clearError()`. Failures are also written to the unified log.
    public private(set) var lastError: String?

    /// Called after a session is ended, so the app can complete the calendar event
    /// that the session was started from (`WorkoutSession.sourceEventId`).
    public var onSessionFinished: (@MainActor (WorkoutSession) async -> Void)?

    /// A rest in progress, mirrored from the session screen's timer so the Live
    /// Activity can show the countdown (WID-2). The screen calls `restStarted` /
    /// `restEnded`.
    public struct RestState: Equatable, Sendable {
        public var endDate: Date
        public var exerciseName: String
        public init(endDate: Date, exerciseName: String) {
            self.endDate = endDate; self.exerciseName = exerciseName
        }
    }
    public private(set) var rest: RestState?
    public func restStarted(endDate: Date, exerciseName: String) {
        rest = RestState(endDate: endDate, exerciseName: exerciseName)
    }
    public func restEnded() { rest = nil }

    private static let log = Logger(subsystem: "com.matan.wellnessx", category: "WorkoutStore")

    private let templateStore: any WorkoutTemplateStore
    private let sessionStore: any WorkoutSessionStore
    private let exerciseStore: any ExerciseStore
    private let now: @Sendable () -> Date

    public init(
        templateStore: any WorkoutTemplateStore,
        sessionStore: any WorkoutSessionStore,
        exerciseStore: any ExerciseStore,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.templateStore = templateStore
        self.sessionStore = sessionStore
        self.exerciseStore = exerciseStore
        self.now = now
    }

    public func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            templates = try await templateStore.allWorkoutTemplates()
            recentSessions = try await sessionStore.recentWorkoutSessions(limit: 20)
            activeSession = recentSessions.first { $0.endedAt == nil }
        } catch {
            report(error, "load")
        }
    }

    public func clearError() { lastError = nil }

    /// Runs a write, logging and surfacing a failure instead of swallowing it.
    /// Returns whether it succeeded so callers only dismiss on success.
    @discardableResult
    public func perform(_ what: String, _ op: () async throws -> Void) async -> Bool {
        do {
            try await op()
            return true
        } catch {
            report(error, what)
            return false
        }
    }

    private func report(_ error: Error, _ what: String) {
        Self.log.error("\(what, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
        lastError = what
    }

    /// Older sessions for the history browser (`recentSessions` is capped at 20).
    public func history(limit: Int = 500) async -> [WorkoutSession] {
        do {
            return try await sessionStore.recentWorkoutSessions(limit: limit)
        } catch {
            report(error, "history")
            return []
        }
    }

    public func loadExercises() async {
        do {
            allExercises = try await exerciseStore.allExercises()
        } catch {
            report(error, "loadExercises")
        }
    }

    // MARK: - Sessions

    /// Starts a session, or returns the one already open: a second concurrent open
    /// session would be invisible and never end (WO-4).
    @discardableResult
    public func startSession(templateId: String?, sourceEventId: String? = nil) async throws -> WorkoutSession {
        await load()
        if let open = activeSession, open.endedAt == nil { return open }
        let session = WorkoutSession(
            id: UUID().uuidString, templateId: templateId, startedAt: now(), sourceEventId: sourceEventId
        )
        try await sessionStore.insertWorkoutSession(session)
        activeSession = session
        await load()
        return session
    }

    public func endSession(_ id: String) async throws {
        guard var session = try await sessionStore.workoutSession(byId: id) else { return }
        session.endedAt = now()
        try await sessionStore.updateWorkoutSession(session)
        activeSession = nil
        await load()
        if let onSessionFinished { await onSessionFinished(session) }
    }

    public func deleteSession(id: String) async throws {
        let snapshot = (recent: recentSessions, active: activeSession)
        withAnimation { recentSessions.removeAll { $0.id == id } }
        if activeSession?.id == id { activeSession = nil }
        do {
            try await sessionStore.deleteWorkoutSession(id: id)
        } catch {
            // Still stored: put the row back, as the meal store does (DATA-11, TS-1).
            recentSessions = snapshot.recent
            activeSession = snapshot.active
            throw error
        }
    }

    public func addSet(_ entry: SetEntry) async throws {
        try await sessionStore.insertSetEntry(entry)
        await reloadActiveSession()
    }

    public func updateSet(_ entry: SetEntry) async throws {
        try await sessionStore.updateSetEntry(entry)
        await reloadActiveSession()
    }

    public func deleteSet(id: String) async throws {
        try await sessionStore.deleteSetEntry(id: id)
        await reloadActiveSession()
    }

    public func session(byId id: String) async -> WorkoutSession? {
        try? await sessionStore.workoutSession(byId: id)
    }

    private func reloadActiveSession() async {
        if let id = activeSession?.id {
            activeSession = try? await sessionStore.workoutSession(byId: id)
        }
        await load()
    }

    // MARK: - Templates

    public func insertTemplate(_ template: WorkoutTemplate) async throws {
        try await templateStore.insertWorkoutTemplate(template)
        for ex in template.exercises {
            try await templateStore.insertTemplateExercise(ex)
        }
        await load()
    }

    public func updateTemplate(_ template: WorkoutTemplate) async throws {
        try await templateStore.updateWorkoutTemplate(template)
        let existing = try await templateStore.templateExercises(byTemplateId: template.id)
        let existingIds = Set(existing.map(\.id))
        let newIds = Set(template.exercises.map(\.id))
        for old in existing where !newIds.contains(old.id) {
            try await templateStore.deleteTemplateExercise(id: old.id)
        }
        for ex in template.exercises {
            if existingIds.contains(ex.id) {
                try await templateStore.updateTemplateExercise(ex)
            } else {
                try await templateStore.insertTemplateExercise(ex)
            }
        }
        await load()
    }

    public func deleteTemplate(id: String) async throws {
        let snapshot = templates
        withAnimation { templates.removeAll { $0.id == id } }
        do {
            try await templateStore.deleteWorkoutTemplate(id: id)
        } catch {
            templates = snapshot   // still stored (TS-2)
            throw error
        }
    }

    public func toggleFavorite(id: String) async throws {
        guard let idx = templates.firstIndex(where: { $0.id == id }) else { return }
        let newValue = !templates[idx].isFavorite
        withAnimation { templates[idx].isFavorite = newValue }
        do {
            // updateWorkoutTemplate is content-only and ignores isFavorite (DATA-3).
            try await templateStore.setWorkoutTemplateFavorite(id: id, isFavorite: newValue)
        } catch {
            withAnimation { templates[idx].isFavorite = !newValue }
            throw error
        }
    }

    public var favoriteTemplates: [WorkoutTemplate] {
        templates.filter(\.isFavorite)
    }

    // MARK: - Exercises

    public func exercise(byId id: String) -> Exercise? {
        allExercises.first { $0.id == id }
    }

    public func insertExercise(_ exercise: Exercise) async throws {
        try await exerciseStore.insertExercise(exercise)
        await loadExercises()
    }

    public func updateExercise(_ exercise: Exercise) async throws {
        try await exerciseStore.updateExercise(exercise)
        await loadExercises()
    }

    public func deleteExercise(id: String) async throws {
        try await exerciseStore.deleteExercise(id: id)
        await loadExercises()
    }

    /// Every stored session, for comparing a set against last time. Empty on failure:
    /// the comparison is a hint, not something the user entered.
    public func allSessions() async -> [WorkoutSession] {
        (try? await sessionStore.allWorkoutSessions()) ?? []
    }

    /// Past sessions trimmed to `exerciseIds` — what "last time" and the next-weight
    /// hint need, without every set ever (PERF-2). Empty on failure, like `allSessions`.
    public func history(forExercises exerciseIds: Set<String>) async -> [WorkoutSession] {
        (try? await sessionStore.workoutSessions(containingExercises: exerciseIds)) ?? []
    }

    public func sessionsInRange(start: Date, end: Date) async -> [WorkoutSession] {
        (try? await sessionStore.workoutSessionsInRange(start: start, end: end)) ?? []
    }

    @available(*, deprecated, renamed: "allExercises")
    public func exercises() async throws -> [Exercise] {
        try await exerciseStore.allExercises()
    }
}
