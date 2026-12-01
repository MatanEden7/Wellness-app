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
