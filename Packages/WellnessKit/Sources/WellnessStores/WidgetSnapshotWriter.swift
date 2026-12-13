import Foundation
import WellnessModels
import WellnessServices
#if canImport(WidgetKit)
import WidgetKit
#endif

/// Keeps the widgets' shared snapshot current (WID-1): builds it from the stores,
/// saves it to the app group and asks WidgetKit to reload.
///
/// `start()` watches the stores, so any meal / workout / sleep / calendar change
/// schedules one debounced refresh; the app also calls `refresh()` directly on
/// launch and on scene-phase changes.
@MainActor
public final class WidgetSnapshotWriter {
    private let profile: ProfileFeatureStore
    private let meals: MealFeatureStore
    private let workouts: WorkoutFeatureStore
    private let sleep: SleepFeatureStore
    private let calendarStore: CalendarFeatureStore
    private let preferences: Preferences
    private let water: WaterFeatureStore?
    private let laterFeatures: LaterFeatures
    private let now: @Sendable () -> Date
    private let save: @MainActor (WidgetSnapshot) -> Void
    private let reload: @MainActor () -> Void
    private let debounce: Duration
    private var pending: Task<Void, Never>?
    private var started = false

    public init(
        profile: ProfileFeatureStore,
        meals: MealFeatureStore,
        workouts: WorkoutFeatureStore,
        sleep: SleepFeatureStore,
        calendar: CalendarFeatureStore,
        preferences: Preferences = Preferences(),
        water: WaterFeatureStore? = nil,
        laterFeatures: LaterFeatures = .current,
        now: @escaping @Sendable () -> Date = { Date() },
        debounce: Duration = .seconds(1),
        save: @escaping @MainActor (WidgetSnapshot) -> Void = { WidgetSnapshotStore.save($0) },
        reload: @escaping @MainActor () -> Void = {
            #if canImport(WidgetKit)
            WidgetCenter.shared.reloadAllTimelines()
            #endif
        }
    ) {
        self.profile = profile; self.meals = meals; self.workouts = workouts
        self.sleep = sleep; self.calendarStore = calendar; self.preferences = preferences
        self.water = water; self.laterFeatures = laterFeatures
        self.now = now; self.debounce = debounce; self.save = save; self.reload = reload
    }

    /// Begins watching the stores. Idempotent.
    public func start() {
        guard !started else { return }
        started = true
        observeForever(
            track: { [weak self] in
                guard let self else { return }
                _ = self.profile.profile
                _ = self.meals.todayMeals
                _ = self.meals.weekMeals
                _ = self.workouts.recentSessions
                _ = self.sleep.recentEntries
                _ = self.calendarStore.events
                _ = self.calendarStore.occurrenceRecords
                _ = self.water?.today
            },
            handler: { [weak self] in self?.scheduleRefresh() }
        )
    }

    /// Coalesces bursts of changes into one refresh after `debounce`.
    public func scheduleRefresh() {
        pending?.cancel()
        let wait = debounce
        pending = Task { [weak self] in
            try? await Task.sleep(for: wait)
            guard !Task.isCancelled else { return }
            await self?.refresh()
        }
    }

    /// Rebuilds and saves the snapshot now, then reloads the widget timelines.
    /// No profile yet (onboarding): nothing to show, so nothing is written.
    public func refresh() async {
        guard let userProfile = profile.profile else { return }
        let at = now()
        let cal = Calendar.wellnessGregorian
        let today = LocalDate(at, calendar: cal)
        let weekStart = WidgetSnapshotBuilder.weekStart(of: today, calendar: cal)
        let weekStartDate = weekStart.startOfDay(calendar: cal)
        let tomorrow = today.adding(days: 1, calendar: cal).startOfDay(calendar: cal)

        async let weekMeals = meals.mealsInRange(start: weekStartDate, end: tomorrow)
        async let history = workouts.history(limit: 200)
        // A night started the evening before the week's first day ends inside it.
        async let nights = sleep.entriesInRange(
            start: weekStart.adding(days: -1, calendar: cal).startOfDay(calendar: cal), end: tomorrow)

        var upcoming: [LocalDate: [ScheduledEvent]] = [:]
        for offset in 0..<7 {
            let day = today.adding(days: offset, calendar: cal)
            upcoming[day] = calendarStore.eventsForDate(day.startOfDay(calendar: cal))
        }

        var waterDays: [WaterDay] = []
        var waterGoal: Int?
        if let water, laterFeatures.showsWater(enabledByUser: preferences.waterTrackingEnabled) {
            await water.load()
            waterDays = water.today.map { [$0] } ?? []
            waterGoal = preferences.waterGoalGlasses
        }

        let input = WidgetSnapshotBuilder.Input(
            meals: await weekMeals, sessions: await history, sleep: await nights,
            upcoming: upcoming, targets: preferences.effectiveTargets(for: userProfile),
            water: waterDays, waterGoal: waterGoal)
        let areas = AreaChoices.effective(stored: preferences.areaChoices)
        save(areas.apply(to: WidgetSnapshotBuilder.build(input, now: at, calendar: cal)))
        reload()
    }
}
