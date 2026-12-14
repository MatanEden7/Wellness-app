import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessStores
@testable import WellnessServices

// WID-2: the Live Activity coordinator's wiring against real in-memory SwiftData and a fixed
// clock. The presenter is the one fake: ActivityKit is a system edge.

private let now = at(2026, 9, 30)

@MainActor
private final class FakePresenter: LiveActivityPresenting {
    var workoutCalls: [WorkoutActivitySummary?] = []
    var sleepCalls: [Date?] = []
    func syncWorkout(_ summary: WorkoutActivitySummary?) async { workoutCalls.append(summary) }
    func syncSleep(startedAt: Date?) async { sleepCalls.append(startedAt) }
    var fastCalls: [FastingActivitySummary?] = []
    func syncFast(_ summary: FastingActivitySummary?) async { fastCalls.append(summary) }
}

@Suite("LiveActivityCoordinator")
@MainActor
struct LiveActivityCoordinatorTests {
    private func makeCoordinator(_ h: StoreHarness) -> (LiveActivityCoordinator, FakePresenter) {
        let presenter = FakePresenter()
        let coordinator = LiveActivityCoordinator(
            workouts: h.workouts, sleep: h.sleep, presenter: presenter, now: h.clock.read)
        return (coordinator, presenter)
    }

    @Test func noOpenSessionOrSleepEndsEverythingOnLaunch() async throws {
        let h = try StoreHarness(now: now)
        await h.workouts.load(); await h.sleep.load()
        let (coordinator, presenter) = makeCoordinator(h)
        await coordinator.reconcile()
        #expect(presenter.workoutCalls.count == 1 && presenter.workoutCalls[0] == nil)   // ends stale ones
        #expect(presenter.sleepCalls.count == 1 && presenter.sleepCalls[0] == nil)
    }

    @Test func startingUpdatingAndEndingASessionFollowsTheStore() async throws {
        let h = try StoreHarness(now: now)
        let (coordinator, presenter) = makeCoordinator(h)

        let session = try await h.workouts.startSession(templateId: nil)
        await coordinator.reconcile()
        #expect(presenter.workoutCalls.last??.sessionId == session.id)
        #expect(presenter.workoutCalls.last??.restEndDate == nil)

        h.workouts.restStarted(endDate: now.addingTimeInterval(60), exerciseName: "Squat")
        await coordinator.reconcile()
        #expect(presenter.workoutCalls.last??.restEndDate == now.addingTimeInterval(60))

        h.workouts.restEnded()
        await coordinator.reconcile()
        #expect(presenter.workoutCalls.last??.restEndDate == nil)

        try await h.workouts.endSession(session.id)
        await coordinator.reconcile()
        #expect(presenter.workoutCalls.last! == nil)                  // finished: activity ended
    }

    @Test func aRestLeftBehindByAClosedSessionIsClearedAndNotShown() async throws {
        let h = try StoreHarness(now: now)
        let (coordinator, presenter) = makeCoordinator(h)
        let session = try await h.workouts.startSession(templateId: nil)
        h.workouts.restStarted(endDate: now.addingTimeInterval(60), exerciseName: "x")
        try await h.workouts.endSession(session.id)
        await coordinator.reconcile()
        #expect(h.workouts.rest == nil)
        #expect(presenter.workoutCalls.last! == nil)
    }

    @Test func sleepActivityFollowsStartAndStop() async throws {
        let h = try StoreHarness(now: now)
        let (coordinator, presenter) = makeCoordinator(h)
        let entry = try await h.sleep.startSleep()
        await coordinator.reconcile()
        #expect(presenter.sleepCalls.last! == entry.startedAt)
        #expect(entry.startedAt == now)
        try await h.sleep.stopSleep(entry.id)
        await coordinator.reconcile()
        #expect(presenter.sleepCalls.last! == nil)
    }

    @Test func startWatchingReconcilesOnStoreChanges() async throws {
        let h = try StoreHarness(now: now)
        let (coordinator, presenter) = makeCoordinator(h)
        coordinator.start()
        #expect(await eventually { presenter.workoutCalls.count >= 1 })
        let baseline = presenter.workoutCalls.count
        #expect(baseline >= 1)

        _ = try await h.workouts.startSession(templateId: nil)

        #expect(await eventually { presenter.workoutCalls.count > baseline && presenter.workoutCalls.last! != nil })
    }
}

@Suite("LiveActivityCoordinator: fasting (Pro F5)")
@MainActor
struct FastingLiveActivityTests {
    private func make(_ h: StoreHarness, enabled: Bool = true, pending: [WidgetAction] = [])
        -> (LiveActivityCoordinator, FakePresenter) {
        let presenter = FakePresenter()
        let coordinator = LiveActivityCoordinator(
            workouts: h.workouts, sleep: h.sleep, presenter: presenter, now: h.clock.read,
            fasting: h.fasting, fastingEnabled: { enabled }, pendingActions: { pending })
        return (coordinator, presenter)
    }

    @Test func followsTheRunningFast() async throws {
        let h = try StoreHarness(now: now)
        let (coordinator, presenter) = make(h)
        await coordinator.reconcile()
        #expect(presenter.fastCalls == [nil])                       // ends a stale one on launch
        #expect(await h.fasting.start(preset: .sixteenEight))
        await coordinator.reconcile()
        let shown = try #require(presenter.fastCalls.last ?? nil)
        #expect(shown.startedAt == h.fasting.active?.startedAt)
        #expect(shown.targetMinutes == 16 * 60)
        #expect(shown.targetEnd == shown.startedAt.addingTimeInterval(16 * 3600))
        #expect(await h.fasting.stop())
        await coordinator.reconcile()
        #expect(presenter.fastCalls.last == .some(nil))
    }

    @Test func lockedOrHiddenFastingShowsNoActivity() async throws {
        let h = try StoreHarness(now: now)
        #expect(await h.fasting.start(preset: .sixteenEight))
        let (coordinator, presenter) = make(h, enabled: false)
        await coordinator.reconcile()
        #expect(presenter.fastCalls == [nil])
    }

    @Test func aStopTappedOnTheLockScreenIsntUndoneBeforeTheAppWritesIt() async throws {
        let h = try StoreHarness(now: now)
        #expect(await h.fasting.start(preset: .sixteenEight))
        let stop = WidgetAction(kind: .stopFast, day: LocalDate(now, calendar: .wellnessGregorian), at: now)
        let (coordinator, presenter) = make(h, pending: [stop])
        await coordinator.reconcile()
        #expect(presenter.fastCalls == [nil])
    }
}

@Suite("LiveActivityPlanner: fasting")
struct FastingSummaryTests {
    private let start = at(2026, 9, 30, 8)

    private func action(_ kind: WidgetAction.Kind, _ time: Date) -> WidgetAction {
        WidgetAction(kind: kind, day: LocalDate(time, calendar: .wellnessGregorian), at: time)
    }

    @Test func pendingTapsAreLaidOnTopInOrder() {
        let running = FastingActivitySummary(startedAt: start, targetMinutes: 960)
        #expect(LiveActivityPlanner.fastingSummary(active: running, pending: []) == running)
        #expect(LiveActivityPlanner.fastingSummary(active: running, pending: [action(.stopFast, now)]) == nil)
        let restarted = LiveActivityPlanner.fastingSummary(
            active: running, pending: [action(.stopFast, now), action(.startFast(targetMinutes: 720), now + 60)])
        #expect(restarted == FastingActivitySummary(startedAt: now + 60, targetMinutes: 720))
        // A second start while one runs changes nothing; water taps are ignored.
        #expect(LiveActivityPlanner.fastingSummary(
            active: running, pending: [action(.startFast(targetMinutes: 720), now), action(.addWater, now)]) == running)
    }
}
