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

/// The surface the stores talk to, so the sync logic is testable without ActivityKit.
@MainActor
public protocol LiveActivityPresenting: AnyObject {
    /// nil ends any workout activity.
    func syncWorkout(_ summary: WorkoutActivitySummary?) async
    /// nil ends any sleep activity.
    func syncSleep(startedAt: Date?) async
}

#if os(iOS) && canImport(ActivityKit)
import ActivityKit

/// Starts, updates and ends the workout and sleep Live Activities (WID-2).
///
/// `Activity.activities` is the source of truth, not a stored reference: activities
/// outlive the process, so after a relaunch the controller still finds (and can
/// end) the ones it started, and a nil sync ends every stale one.
@MainActor
public final class LiveActivityController: LiveActivityPresenting {
    public static let shared = LiveActivityController()

    public init() {}

    public func syncWorkout(_ summary: WorkoutActivitySummary?) async {
        let existing = Activity<WorkoutActivityAttributes>.activities
        guard let summary else {
            for activity in existing { await activity.end(nil, dismissalPolicy: .immediate) }
            return
        }
        let attributes = WorkoutActivityAttributes(templateName: summary.templateName, startedAt: summary.startedAt)
        let state = WorkoutActivityAttributes.ContentState(
            exerciseName: summary.exerciseName, currentSet: summary.currentSet, totalSets: summary.totalSets,
            restEndDate: summary.restEndDate,
            totalDurationSeconds: max(Int(Date.now.timeIntervalSince(summary.startedAt)), 0))
        let content = ActivityContent(state: state, staleDate: summary.restEndDate)

        // Reuse the activity for this session; end any other (a leftover from an earlier one).
        var reused = false
        for activity in existing {
            if !reused, activity.attributes.startedAt == summary.startedAt {
                await activity.update(content)
                reused = true
            } else {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
        guard !reused, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        _ = try? Activity.request(attributes: attributes, content: content, pushType: nil)
    }

    public func syncSleep(startedAt: Date?) async {
        let existing = Activity<SleepActivityAttributes>.activities
        guard let startedAt else {
            for activity in existing { await activity.end(nil, dismissalPolicy: .immediate) }
            return
        }
        let elapsed = max(Int(Date.now.timeIntervalSince(startedAt) / 60), 0)
        let content = ActivityContent(state: SleepActivityAttributes.ContentState(elapsedMinutes: elapsed), staleDate: nil)
        var reused = false
        for activity in existing {
            if !reused, activity.attributes.startedAt == startedAt {
                await activity.update(content)
                reused = true
            } else {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
        guard !reused, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        _ = try? Activity.request(attributes: SleepActivityAttributes(startedAt: startedAt), content: content, pushType: nil)
    }
}
#endif
