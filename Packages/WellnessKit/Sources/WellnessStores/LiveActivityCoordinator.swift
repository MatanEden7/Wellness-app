import Foundation
import WellnessModels
import WellnessServices

/// Keeps the workout and sleep Live Activities in step with the stores (WID-2).
///
/// It reconciles instead of reacting to individual events: whatever the stores say
/// now (open session, running rest, open sleep) is what the activities show, and
/// "nothing open" ends them. So a session ended, deleted or abandoned anywhere,
/// or a stale activity left by a killed app, cannot outlive its session.
@MainActor
public final class LiveActivityCoordinator {
    private let workouts: WorkoutFeatureStore
    private let sleep: SleepFeatureStore
    private let presenter: any LiveActivityPresenting
    private let now: @Sendable () -> Date
    /// The shown areas (L14): no Live Activity for a hidden Workouts or Sleep.
    private let areas: @MainActor () -> AreaChoices
    /// The running fast (Pro F5); nil = no fasting Live Activity.
    private let fasting: FastingFeatureStore?
    /// Fasting unlocked (`proFasting`) and shown under "What to show".
    private let fastingEnabled: @MainActor () -> Bool
    /// Start / stop taps from widgets, controls and the activity not yet written.
    private let pendingActions: @MainActor () -> [WidgetAction]
    private var started = false
    private var isReconciling = false
    private var dirty = false

    public init(
        workouts: WorkoutFeatureStore,
        sleep: SleepFeatureStore,
        presenter: any LiveActivityPresenting,
        now: @escaping @Sendable () -> Date = { Date() },
        areas: @escaping @MainActor () -> AreaChoices = { AreaChoices.effective(stored: Preferences().areaChoices) },
        fasting: FastingFeatureStore? = nil,
        fastingEnabled: @escaping @MainActor () -> Bool = { false },
        pendingActions: @escaping @MainActor () -> [WidgetAction] = { WidgetActionQueue().pending() }
    ) {
        self.workouts = workouts; self.sleep = sleep; self.presenter = presenter; self.now = now
        self.areas = areas
        self.fasting = fasting; self.fastingEnabled = fastingEnabled; self.pendingActions = pendingActions
    }

    /// Begins watching. Call after the first `loadAll`, so "no open session" means
    /// no open session rather than "not loaded yet". Idempotent.
    public func start() {
        guard !started else { return }
        started = true
        observeForever(
            track: { [weak self] in
                guard let self else { return }
                _ = self.workouts.activeSession
                _ = self.workouts.rest
                _ = self.workouts.templates
                _ = self.workouts.allExercises
                _ = self.sleep.activeSleep
                _ = self.fasting?.active
            },
            handler: { [weak self] in self?.scheduleReconcile() }
        )
        scheduleReconcile()
    }

    /// Requests a reconcile. Runs are serialized and coalesced: changes that arrive
    /// while one is in flight trigger exactly one more pass afterwards, so two
    /// passes never race to start the same activity.
    public func scheduleReconcile() {
        dirty = true
        guard !isReconciling else { return }
        isReconciling = true
        Task { [weak self] in
            while let self, self.dirty {
                self.dirty = false
                await self.reconcile()
            }
            self?.isReconciling = false
        }
    }

    /// Ends stale activities and starts/updates the ones that should exist.
    public func reconcile() async {
        if workouts.activeSession == nil, workouts.rest != nil { workouts.restEnded() }
        if workouts.activeSession != nil, workouts.allExercises.isEmpty { await workouts.loadExercises() }

        let areas = areas()
        await presenter.syncWorkout(areas.workoutLiveActivity ? workoutSummary() : nil)
        await presenter.syncSleep(startedAt: areas.sleepLiveActivity ? sleep.activeSleep?.startedAt : nil)
        await presenter.syncFast(fastingSummary())
    }

    func fastingSummary() -> FastingActivitySummary? {
        guard let fasting, fastingEnabled() else { return nil }
        let active = fasting.active.flatMap { $0.isActive ? $0 : nil }
            .map { FastingActivitySummary(startedAt: $0.startedAt, targetMinutes: $0.targetMinutes) }
        return LiveActivityPlanner.fastingSummary(active: active, pending: pendingActions())
    }

    func workoutSummary() -> WorkoutActivitySummary? {
        guard let session = workouts.activeSession, session.endedAt == nil else { return nil }
        let template = session.templateId.flatMap { id in workouts.templates.first { $0.id == id } }
        return LiveActivityPlanner.workoutSummary(
            session: session, template: template, exercises: workouts.allExercises,
            restEndDate: workouts.rest?.endDate, now: now())
    }
}
