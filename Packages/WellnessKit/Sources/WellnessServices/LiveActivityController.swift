import Foundation
import WellnessModels

/// What the workout Live Activity should show right now, derived from the open
/// session and its template. Pure and platform-independent so it is unit-testable;
/// the ActivityKit side (`LiveActivityController`) only maps it onto ContentState.
public struct WorkoutActivitySummary: Equatable, Sendable {
    public var sessionId: String
    /// Empty when the session has no template (the widget shows a localized default).
    public var templateName: String
    public var startedAt: Date
    public var exerciseName: String
    public var currentSet: Int
    public var totalSets: Int
    /// Only set while a rest is still running.
    public var restEndDate: Date?

    public init(
        sessionId: String, templateName: String, startedAt: Date, exerciseName: String,
        currentSet: Int, totalSets: Int, restEndDate: Date?
    ) {
        self.sessionId = sessionId; self.templateName = templateName; self.startedAt = startedAt
        self.exerciseName = exerciseName; self.currentSet = currentSet; self.totalSets = totalSets
        self.restEndDate = restEndDate
    }
}

public enum LiveActivityPlanner {
    /// - Parameters:
    ///   - restEndDate: the running rest's end date; ignored once it is in the past
    ///     (so the activity never shows a negative countdown).
    public static func workoutSummary(
        session: WorkoutSession,
        template: WorkoutTemplate?,
        exercises: [Exercise],
        restEndDate: Date?,
        now: Date
    ) -> WorkoutActivitySummary {
        let plan = (template?.exercises ?? []).filter { !$0.isRest }.sorted { $0.orderIndex < $1.orderIndex }
        let planned = plan.reduce(0) { $0 + max($1.defaultSets, 0) }
        let done = session.sets.count
        let total = planned > 0 ? max(planned, done) : done + 1
        let currentSet = min(done + 1, max(total, 1))

        // The first exercise that still has planned sets left; the last one once all are done.
        var loggedByExercise = Dictionary(grouping: session.sets, by: \.exerciseId).mapValues(\.count)
        var current = plan.last
        for item in plan {
            let logged = loggedByExercise[item.exerciseId] ?? 0
            if logged < item.defaultSets { current = item; break }
            loggedByExercise[item.exerciseId] = logged - item.defaultSets
        }
        let currentExerciseId = current?.exerciseId ?? session.sets.last?.exerciseId
        let name = currentExerciseId.flatMap { id in exercises.first { $0.id == id }?.name } ?? ""

        let rest = restEndDate.flatMap { $0 > now ? $0 : nil }
        return WorkoutActivitySummary(
            sessionId: session.id, templateName: template?.name ?? "", startedAt: session.startedAt,
            exerciseName: name, currentSet: currentSet, totalSets: total, restEndDate: rest)
    }
}

/// The running fast a Live Activity shows (Pro F5, §25).
public struct FastingActivitySummary: Equatable, Sendable {
    public var startedAt: Date
    public var targetMinutes: Int

    public init(startedAt: Date, targetMinutes: Int) {
        self.startedAt = startedAt
        self.targetMinutes = targetMinutes
    }

    public var targetEnd: Date { startedAt.addingTimeInterval(Double(targetMinutes) * 60) }
}

public extension LiveActivityPlanner {
    /// The fast to show: the store's running fast, with start / stop taps from a widget,
    /// a control or the Live Activity that the app hasn't written yet laid on top (in
    /// order), so stopping from the Lock Screen doesn't bring the activity back.
    static func fastingSummary(active: FastingActivitySummary?, pending: [WidgetAction]) -> FastingActivitySummary? {
        var fast = active
        for action in pending {
            switch action.kind {
            case .startFast(let minutes) where fast == nil:
                fast = FastingActivitySummary(startedAt: action.at, targetMinutes: minutes)
            case .stopFast:
                fast = nil
            default:
                break
            }
        }
        return fast
    }

    /// The fast as the widgets see it now (the snapshot with pending taps applied); nil
    /// when fasting is off, locked or hidden — the app leaves it out of the snapshot then.
    static func fastingSummary(snapshotAt now: Date, defaults: UserDefaults? = nil) -> FastingActivitySummary? {
        guard let active = WidgetSnapshotStore.loadResolved(at: now, defaults: defaults)?.fasting?.active
        else { return nil }
        return FastingActivitySummary(startedAt: active.startedAt, targetMinutes: active.targetMinutes)
    }
}

/// The surface the stores talk to, so the sync logic is testable without ActivityKit.
@MainActor
public protocol LiveActivityPresenting: AnyObject {
    /// nil ends any workout activity.
    func syncWorkout(_ summary: WorkoutActivitySummary?) async
    /// nil ends any sleep activity.
    func syncSleep(startedAt: Date?) async
    /// nil ends any fasting activity.
    func syncFast(_ summary: FastingActivitySummary?) async
}

public extension LiveActivityPresenting {
    func syncFast(_ summary: FastingActivitySummary?) async {}
}

#if os(iOS) && canImport(ActivityKit)
import ActivityKit

/// Starts, updates and ends the workout, sleep and fasting Live Activities (WID-2).
///
/// `Activity.activities` is the source of truth, not a stored reference: activities
/// outlive the process, so after a relaunch the controller still finds (and can
/// end) the ones it started, and a nil sync ends every stale one. What to update, end
/// or start is `LiveActivityLifecycle.plan` (tested); this only applies it.
@MainActor
public final class LiveActivityController: LiveActivityPresenting {
    public static let shared = LiveActivityController()

    public init() {}

    nonisolated private static func phase(_ state: ActivityState) -> LiveActivityLifecycle.Phase {
        switch state {
        case .active, .pending: .live
        case .stale: .stale
        default: .ended
        }
    }

    /// Applies the plan for one activity type: ends, updates in place (only when the
    /// state changed), or starts.
    nonisolated private func apply<A: ActivityAttributes>(
        _ type: A.Type, key: @Sendable (A) -> Date, want: Date?,
        content: ActivityContent<A.ContentState>?, attributes: @Sendable () -> A?
    ) async where A: Sendable, A.ContentState: Sendable {
        let activities = Activity<A>.activities
        let plan = LiveActivityLifecycle.plan(
            existing: activities.map { .init(id: $0.id, key: key($0.attributes), phase: Self.phase($0.activityState)) },
            want: want)
        for activity in activities where plan.end.contains(activity.id) {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        guard let content else { return }
        if let id = plan.update, let activity = activities.first(where: { $0.id == id }) {
            if activity.content.state != content.state || activity.content.staleDate != content.staleDate {
                await activity.update(content)
            }
        }
        guard plan.request, ActivityAuthorizationInfo().areActivitiesEnabled, let attributes = attributes() else { return }
        _ = try? Activity.request(attributes: attributes, content: content, pushType: nil)
    }

    public func syncWorkout(_ summary: WorkoutActivitySummary?) async {
        let now = Date.now
        let content = summary.map { s in
            ActivityContent(
                state: WorkoutActivityAttributes.ContentState(
                    exerciseName: s.exerciseName, currentSet: s.currentSet, totalSets: s.totalSets,
                    restEndDate: s.restEndDate,
                    totalDurationSeconds: max(Int(now.timeIntervalSince(s.startedAt)), 0)),
                staleDate: LiveActivityLifecycle.workoutStaleDate(restEnd: s.restEndDate, now: now))
        }
        await apply(WorkoutActivityAttributes.self, key: \.startedAt, want: summary?.startedAt,
                    content: content, attributes: {
                        summary.map { WorkoutActivityAttributes(templateName: $0.templateName, startedAt: $0.startedAt) }
                    })
    }

    public func syncSleep(startedAt: Date?) async {
        let content = startedAt.map { start in
            ActivityContent(state: SleepActivityAttributes.ContentState(
                elapsedMinutes: max(Int(Date.now.timeIntervalSince(start) / 60), 0)), staleDate: nil)
        }
        await apply(SleepActivityAttributes.self, key: \.startedAt, want: startedAt,
                    content: content, attributes: { startedAt.map(SleepActivityAttributes.init(startedAt:)) })
    }

    public func syncFast(_ summary: FastingActivitySummary?) async {
        // Stale at the goal: redrawn as "Goal reached"; the clock keeps counting until stopped.
        let content = summary.map { s in
            ActivityContent(
                state: FastingActivityAttributes.ContentState(targetMinutes: s.targetMinutes, targetEnd: s.targetEnd),
                staleDate: LiveActivityLifecycle.fastStaleDate(targetEnd: s.targetEnd))
        }
        await apply(FastingActivityAttributes.self, key: \.startedAt, want: summary?.startedAt,
                    content: content, attributes: { summary.map { FastingActivityAttributes(startedAt: $0.startedAt) } })
    }
}
#endif
