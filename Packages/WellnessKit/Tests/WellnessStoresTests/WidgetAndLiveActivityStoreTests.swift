import Testing
import Foundation
@testable import WellnessStores
@testable import WellnessServices
@testable import WellnessModels
@testable import WellnessPersistence

// WID-1 (snapshot writer) and WID-2 (Live Activity coordinator) wiring, against
// in-memory stores and a fixed clock. No ActivityKit / WidgetKit involved.

private let cal = Calendar.wellnessGregorian
private func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12) -> Date {
    cal.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
}
private let now = at(2026, 9, 30)

@MainActor
private final class Recorder {
    var saved: [WidgetSnapshot] = []
    var reloads = 0
}

@MainActor
private final class FakePresenter: LiveActivityPresenting {
    var workoutCalls: [WorkoutActivitySummary?] = []
    var sleepCalls: [Date?] = []
    func syncWorkout(_ summary: WorkoutActivitySummary?) async { workoutCalls.append(summary) }
    func syncSleep(startedAt: Date?) async { sleepCalls.append(startedAt) }
}

@Suite("WidgetSnapshotWriter")
@MainActor
struct WidgetSnapshotWriterTests {
    private func makeWriter(
        profile: UserProfile?, meals mealStore: InMemoryMealStore = InMemoryMealStore(),
        recorder: Recorder, debounce: Duration = .milliseconds(20)
    ) async -> WidgetSnapshotWriter {
        let profileStore = ProfileFeatureStore(store: InMemoryUserProfileStore(profile))
        await profileStore.load()
        let suite = "test.widgetwriter.\(UUID().uuidString)"
        return WidgetSnapshotWriter(
            profile: profileStore,
            meals: MealFeatureStore(store: mealStore, foodStore: InMemoryFoodStore(), templateStore: InMemoryMealTemplateStore()),
            workouts: WorkoutFeatureStore(templateStore: InMemoryWorkoutTemplateStore(),
                                          sessionStore: InMemoryWorkoutSessionStore(), exerciseStore: InMemoryExerciseStore()),
            sleep: SleepFeatureStore(store: InMemorySleepStore()),
            calendar: CalendarFeatureStore(store: InMemoryScheduledEventStore()),
            preferences: Preferences(defaults: UserDefaults(suiteName: suite)!),
            now: { now }, debounce: debounce,
            save: { recorder.saved.append($0) }, reload: { recorder.reloads += 1 })
    }

    private var profile: UserProfile {
        UserProfile(sex: "male", ageYears: 30, heightCm: 180, weightKg: 80, goal: "maintenance",
                    activityLevel: "moderate", trainingDaysPerWeek: 3,
                    calorieTarget: 2400, proteinTargetG: 160, fatTargetG: 70, carbsTargetG: 280)
    }

    @Test func refreshSavesTodaysTotalsAgainstTheProfileTargetsAndReloadsWidgets() async throws {
        let mealStore = InMemoryMealStore()
        try await mealStore.insertMeal(Meal(id: "m", date: 20260930, name: "Lunch", items: [
            MealItem(id: "i", mealId: "m", foodId: "f", amount: 1, kcal: 650, protein: 45, carbs: 60, fat: 20)]))
        let rec = Recorder()
        let writer = await makeWriter(profile: profile, meals: mealStore, recorder: rec)
        await writer.refresh()
        let snap = try #require(rec.saved.last)
        #expect(snap.todayKcal == 650 && snap.todayProtein == 45)
        #expect(snap.kcalGoal == 2400 && snap.proteinGoal == 160)
        #expect(snap.weekAdherence.count == 7 && snap.weekAdherence[3].mealsLogged)   // Wednesday
        #expect(rec.reloads == 1)
    }

    @Test func noProfileWritesNothing() async {
        let rec = Recorder()
        let writer = await makeWriter(profile: nil, recorder: rec)
        await writer.refresh()
        #expect(rec.saved.isEmpty && rec.reloads == 0)
    }

    @Test func aBurstOfScheduledRefreshesCoalescesIntoOne() async throws {
        let rec = Recorder()
        let writer = await makeWriter(profile: profile, recorder: rec, debounce: .milliseconds(40))
        for _ in 0..<5 { writer.scheduleRefresh() }
        try await Task.sleep(for: .milliseconds(300))
        #expect(rec.saved.count == 1)
    }
}

@Suite("LiveActivityCoordinator")
@MainActor
struct LiveActivityCoordinatorTests {
    private func makeStores() -> (WorkoutFeatureStore, SleepFeatureStore, InMemoryWorkoutSessionStore, InMemorySleepStore) {
        let sessions = InMemoryWorkoutSessionStore(), sleep = InMemorySleepStore()
        let workouts = WorkoutFeatureStore(templateStore: InMemoryWorkoutTemplateStore(),
                                           sessionStore: sessions, exerciseStore: InMemoryExerciseStore())
        return (workouts, SleepFeatureStore(store: sleep), sessions, sleep)
    }

    @Test func noOpenSessionOrSleepEndsEverythingOnLaunch() async {
        let (workouts, sleep, _, _) = makeStores()
        await workouts.load(); await sleep.load()
        let presenter = FakePresenter()
        let coordinator = LiveActivityCoordinator(workouts: workouts, sleep: sleep, presenter: presenter, now: { now })
        await coordinator.reconcile()
        #expect(presenter.workoutCalls.count == 1 && presenter.workoutCalls[0] == nil)   // ends stale ones
        #expect(presenter.sleepCalls.count == 1 && presenter.sleepCalls[0] == nil)
    }

    @Test func startingUpdatingAndEndingASessionFollowsTheStore() async throws {
        let (workouts, sleep, _, _) = makeStores()
        let presenter = FakePresenter()
        let coordinator = LiveActivityCoordinator(workouts: workouts, sleep: sleep, presenter: presenter, now: { now })

        let session = try await workouts.startSession(templateId: nil)
        await coordinator.reconcile()
        #expect(presenter.workoutCalls.last??.sessionId == session.id)
        #expect(presenter.workoutCalls.last??.restEndDate == nil)

        workouts.restStarted(endDate: now.addingTimeInterval(60), exerciseName: "Squat")
        await coordinator.reconcile()
        #expect(presenter.workoutCalls.last??.restEndDate == now.addingTimeInterval(60))

        workouts.restEnded()
        await coordinator.reconcile()
        #expect(presenter.workoutCalls.last??.restEndDate == nil)

        try await workouts.endSession(session.id)
        await coordinator.reconcile()
        #expect(presenter.workoutCalls.last! == nil)                  // finished: activity ended
    }

    @Test func aRestLeftBehindByAClosedSessionIsClearedAndNotShown() async throws {
        let (workouts, sleep, _, _) = makeStores()
        let presenter = FakePresenter()
        let coordinator = LiveActivityCoordinator(workouts: workouts, sleep: sleep, presenter: presenter, now: { now })
        let session = try await workouts.startSession(templateId: nil)
        workouts.restStarted(endDate: now.addingTimeInterval(60), exerciseName: "x")
        try await workouts.endSession(session.id)
        await coordinator.reconcile()
        #expect(workouts.rest == nil)
        #expect(presenter.workoutCalls.last! == nil)
    }

    @Test func sleepActivityFollowsStartAndStop() async throws {
        let (workouts, sleep, _, _) = makeStores()
        let presenter = FakePresenter()
        let coordinator = LiveActivityCoordinator(workouts: workouts, sleep: sleep, presenter: presenter, now: { now })
        let entry = try await sleep.startSleep()
        await coordinator.reconcile()
        #expect(presenter.sleepCalls.last! == entry.startedAt)
        try await sleep.stopSleep(entry.id)
        await coordinator.reconcile()
        #expect(presenter.sleepCalls.last! == nil)
    }

    @Test func startWatchingReconcilesOnStoreChanges() async throws {
        let (workouts, sleep, _, _) = makeStores()
        let presenter = FakePresenter()
        let coordinator = LiveActivityCoordinator(workouts: workouts, sleep: sleep, presenter: presenter, now: { now })
        coordinator.start()
        try await Task.sleep(for: .milliseconds(100))
        let baseline = presenter.workoutCalls.count
        #expect(baseline >= 1)
        _ = try await workouts.startSession(templateId: nil)
        try await Task.sleep(for: .milliseconds(200))
        #expect(presenter.workoutCalls.count > baseline)
        #expect(presenter.workoutCalls.last! != nil)
    }
}
