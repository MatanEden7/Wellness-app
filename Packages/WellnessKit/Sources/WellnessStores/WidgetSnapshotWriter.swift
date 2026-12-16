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
/// launch and on scene-phase changes. Only the widget kinds whose data changed reload
/// (`WidgetReloadPlan`); a refresh that changes nothing reloads nothing.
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
    private let health: HealthFeatureStore?
    private let bodyWeight: BodyWeightFeatureStore?
    private let fasting: FastingFeatureStore?
    private let fastingUnlocked: @MainActor () -> Bool
    private let insightText: @MainActor () -> String?
    private let now: @Sendable () -> Date
    private let save: @MainActor (WidgetSnapshot) -> Void
    private let reload: @MainActor (Set<String>) -> Void
    private let previous: @MainActor () -> WidgetSnapshot?
    /// The snapshot last saved (read from the App Group on the first refresh), to reload
    /// only the widget kinds whose data changed (`WidgetReloadPlan`).
    private var lastSaved: WidgetSnapshot??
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
        health: HealthFeatureStore? = nil,
        bodyWeight: BodyWeightFeatureStore? = nil,
        fasting: FastingFeatureStore? = nil,
        fastingUnlocked: (@MainActor () -> Bool)? = nil,
        insightText: @escaping @MainActor () -> String? = { nil },
        now: @escaping @Sendable () -> Date = { Date() },
        debounce: Duration = .seconds(1),
        save: (@MainActor (WidgetSnapshot) -> Void)? = nil,
        reload: (@MainActor (Set<String>) -> Void)? = nil,
        previous: (@MainActor () -> WidgetSnapshot?)? = nil,
        defaults: UserDefaults? = nil
    ) {
        // Unless given: the App Group (`defaults`, nil = the real one) — fasting follows
        // the Pro state the app shared there, the snapshot is saved there and WidgetKit
        // reloads.
        let fastingUnlocked = fastingUnlocked ?? {
            HomeScreenWidgetGate.unlocked(.fasting, unlocked: WidgetProState.load(defaults: defaults))
        }
        let savesToStore = save == nil
        let save = save ?? { WidgetSnapshotStore.save($0, defaults: defaults) }
        let reload = reload ?? { Self.reloadWidgets($0) }
        // The last snapshot comes from where `save` writes: the App Group, or nothing
        // when a test records the saves itself.
        self.previous = previous ?? { savesToStore ? WidgetSnapshotStore.load(defaults: defaults) : nil }
        self.profile = profile; self.meals = meals; self.workouts = workouts
        self.sleep = sleep; self.calendarStore = calendar; self.preferences = preferences
        self.water = water; self.laterFeatures = laterFeatures
        self.health = health; self.bodyWeight = bodyWeight; self.fasting = fasting
        self.fastingUnlocked = fastingUnlocked
        self.insightText = insightText
        self.now = now; self.debounce = debounce; self.save = save; self.reload = reload
    }

    private static func reloadWidgets(_ kinds: Set<String>) {
        #if canImport(WidgetKit)
        if kinds.count >= WidgetReloadPlan.parts.count {
            WidgetCenter.shared.reloadAllTimelines()
        } else {
            for kind in kinds.sorted() { WidgetCenter.shared.reloadTimelines(ofKind: kind) }
        }
        #endif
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
                _ = self.meals.mealTemplates
                _ = self.meals.foods
                _ = self.workouts.recentSessions
                _ = self.sleep.recentEntries
                _ = self.calendarStore.events
                _ = self.calendarStore.occurrenceRecords
                _ = self.water?.today
                _ = self.health?.today
                _ = self.bodyWeight?.entries
                _ = self.fasting?.active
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

        if let bodyWeight, bodyWeight.entries.isEmpty { await bodyWeight.load() }
        var fastingActive: FastingSession?
        var fastingNext: Int?
        if let fasting, fastingUnlocked(), preferences.fastingShown {
            await fasting.load()
            fastingActive = fasting.active
            fastingNext = fasting.preset.targetMinutes(customHours: fasting.customHours)
        }

        let input = WidgetSnapshotBuilder.Input(
            meals: await weekMeals, sessions: await history, sleep: await nights,
            upcoming: upcoming, targets: preferences.effectiveTargets(for: userProfile),
            water: waterDays, waterGoal: waterGoal,
            steps: health.flatMap { $0.isEnabled ? $0.today.steps : nil },
            weights: bodyWeight?.entries ?? [],
            sleepGoalHours: preferences.sleepGoalHours,
            fastingActive: fastingActive, fastingNextTargetMinutes: fastingNext,
            healthConnected: health?.isEnabled ?? false,
            activeEnergyKcal: health?.today.activeEnergyKcal,
            heartRate: health.flatMap { $0.today.latestHeartRate ?? $0.today.restingHeartRate },
            insight: insightText(),
            templates: meals.mealTemplates, foods: meals.foodsById,
            templateLinks: meals.templateLinks?.templateIds() ?? [:])
        let areas = AreaChoices.effective(stored: preferences.areaChoices)
        let snapshot = areas.apply(to: WidgetSnapshotBuilder.build(input, now: at, calendar: cal))
        let old = lastSaved ?? previous()
        save(snapshot)
        lastSaved = .some(snapshot)
        let kinds = WidgetReloadPlan.kinds(old: old, new: snapshot)
        if !kinds.isEmpty { reload(kinds) }
    }
}
