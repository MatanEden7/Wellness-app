import Foundation
import WellnessDomain
import WellnessModels
import WellnessServices

/// W-7 smart progression, wired to the stores. Called after a session ends, only
/// while `ProFeatures.smartProgression` is on; off, nothing here runs and the
/// session's "+2.5 kg" hint works as before.
extension WorkoutFeatureStore {
    /// Updates the finished session's template from what was logged and saves the
    /// engine's state. Returns the changes made (empty when nothing changed).
    @discardableResult
    public func applySmartProgression(
        sessionId: String,
        profile: UserProfile?,
        store: SmartProgressionStore,
        calendar: Calendar = .wellnessGregorian
    ) async -> [SmartProgression.Change] {
        guard let session = await session(byId: sessionId), session.isCompleted,
              let templateId = session.templateId,
              let template = templates.first(where: { $0.id == templateId }) else { return [] }
        if allExercises.isEmpty { await loadExercises() }
        let ids = Set(session.sets.map(\.exerciseId))
        let history = await history(forExercises: ids)
        let earlier = history.filter { $0.id != session.id && $0.isCompleted && $0.startedAt < session.startedAt }
        let lastTrained = lastTrainedBefore(session)
        let injuries = Set((profile?.injuries ?? []).compactMap(BodyPart.forProfileId))
        let pool = allExercises
        let outcome = SmartProgression.afterSession(
            session, template: template, state: store.load(),
            exercise: { id in pool.first { $0.id == id } },
            injuries: injuries,
            lastTrainedBefore: lastTrained,
            startedLight: { id in
                let isLoaded = pool.first { $0.id == id }.flatMap { ExerciseUnit(legacy: $0.unit)?.isLoaded } ?? true
                return LastPerformance.startsLight(
                    experience: profile?.trainingExperience, isLoaded: isLoaded,
                    previous: LastPerformance.previousSets(exerciseId: id, in: earlier))
            },
            harderVariation: { SmartProgression.harderVariation(for: $0, in: pool, profile: profile) },
            calendar: calendar)
        if outcome.templateChanged {
            let ok = await perform("smartProgression") { try await updateTemplate(outcome.template) }
            guard ok else { return [] }   // the state stays as it was, so the next session retries
        }
        store.save(outcome.state)
        return outcome.changes
    }

    /// The deload in force for a session starting at `date`, if any.
    public func smartDeload(
        at date: Date, excludingSessionId: String?, store: SmartProgressionStore,
        calendar: Calendar = .wellnessGregorian
    ) async -> SmartProgression.Deload? {
        let previous = recentSessions
            .filter { $0.id != excludingSessionId && $0.isCompleted && $0.startedAt < date }
            .map(\.startedAt).max()
        return SmartProgression.deload(at: date, state: store.load(), lastTrainedBefore: previous, calendar: calendar)
    }

    private func lastTrainedBefore(_ session: WorkoutSession) -> Date? {
        recentSessions
            .filter { $0.id != session.id && $0.isCompleted && $0.startedAt < session.startedAt }
            .map(\.startedAt).max()
    }
}
