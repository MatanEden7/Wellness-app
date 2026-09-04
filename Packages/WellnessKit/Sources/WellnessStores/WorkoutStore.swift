import Foundation
import Observation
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

    private let templateStore: any WorkoutTemplateStore
    private let sessionStore: any WorkoutSessionStore
    private let exerciseStore: any ExerciseStore

    public init(
        templateStore: any WorkoutTemplateStore,
        sessionStore: any WorkoutSessionStore,
        exerciseStore: any ExerciseStore
    ) {
        self.templateStore = templateStore
        self.sessionStore = sessionStore
        self.exerciseStore = exerciseStore
    }

    public func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            templates = try await templateStore.allWorkoutTemplates()
            recentSessions = try await sessionStore.recentWorkoutSessions(limit: 20)
            activeSession = recentSessions.first { $0.endedAt == nil }
        } catch {}
    }

    public func loadExercises() async {
        allExercises = (try? await exerciseStore.allExercises()) ?? []
    }

    // MARK: - Sessions

    public func startSession(templateId: String?) async throws -> WorkoutSession {
        let session = WorkoutSession(id: UUID().uuidString, templateId: templateId)
        try await sessionStore.insertWorkoutSession(session)
        activeSession = session
        await load()
        return session
    }

    public func endSession(_ id: String) async throws {
        guard var session = try await sessionStore.workoutSession(byId: id) else { return }
        session.endedAt = .now
        try await sessionStore.updateWorkoutSession(session)
        activeSession = nil
        await load()
    }

    public func deleteSession(id: String) async throws {
        withAnimation { recentSessions.removeAll { $0.id == id } }
        if activeSession?.id == id { activeSession = nil }
        try await sessionStore.deleteWorkoutSession(id: id)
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
        withAnimation { templates.removeAll { $0.id == id } }
        try await templateStore.deleteWorkoutTemplate(id: id)
    }

    public func toggleFavorite(id: String) async throws {
        guard let idx = templates.firstIndex(where: { $0.id == id }) else { return }
        withAnimation { templates[idx].isFavorite.toggle() }
        try await templateStore.updateWorkoutTemplate(templates[idx])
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

    public func sessionsInRange(start: Date, end: Date) async -> [WorkoutSession] {
        (try? await sessionStore.workoutSessionsInRange(start: start, end: end)) ?? []
    }

    @available(*, deprecated, renamed: "allExercises")
    public func exercises() async throws -> [Exercise] {
        try await exerciseStore.allExercises()
    }
}
