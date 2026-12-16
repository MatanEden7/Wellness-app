import SwiftUI
import SwiftData
import WellnessModels
import WellnessPersistence
import WellnessServices
import WellnessStores
import WellnessUI
import UserNotifications
import WidgetKit

@main
struct WellnessApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var launcher = AppLauncher()

    var body: some Scene {
        WindowGroup {
            switch launcher.state {
            case .ready(let environment):
                AppContentView(environment: environment)
                    .modelContainer(environment.container)
            case .failed:
                StoreRecoveryView(
                    retry: { launcher.retry() },
                    reset: { try launcher.resetStore() }
                )
            }
        }
    }
}

/// Opens the data store and builds everything on top of it. If the store won't
/// open (a failed migration, a corrupt file, a full disk) the app shows a
/// recovery screen instead of crashing on launch (DATA-9).
@MainActor @Observable
final class AppLauncher {
    enum State {
        case ready(AppEnvironment)
        case failed(String)
    }

    private(set) var state: State

    init() {
        // Before anything reads a localized string: Hebrew-only releases pin the
        // interface language even on an English device (ReleaseScope).
        ReleaseScope.enforceLanguage()
        #if DEBUG
        // Before the store is opened, so a reset run really starts clean.
        UITestSupport.applyPreLaunchState()
        #endif
        state = Self.attempt()
    }

    func retry() {
        state = Self.attempt()
    }

    /// Deletes the store files (after the user confirmed) and starts fresh.
    func resetStore() throws {
        try Self.deleteStoreFiles()
        SetupFlags.resetSetup()
        WidgetSnapshotStore.clear()
        ProgressPhotoStore().deleteAll()
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        state = Self.attempt()
    }

    private static func attempt() -> State {
        do {
            return .ready(AppEnvironment(container: try WellnessContainer.create(
                iCloudContainer: ReleaseScope.syncsToICloud ? ReleaseScope.iCloudContainer : nil)))
        } catch {
            Log.app.error("open store failed: \(error.localizedDescription, privacy: .public)")
            return .failed(error.localizedDescription)
        }
    }

    /// The store file plus SQLite's `-shm` / `-wal` sidecars.
    private static func deleteStoreFiles() throws {
        let base = ModelConfiguration(schema: WellnessContainer.schema).url
        let fm = FileManager.default
        for path in [base,
                     base.deletingLastPathComponent().appending(path: base.lastPathComponent + "-shm"),
                     base.deletingLastPathComponent().appending(path: base.lastPathComponent + "-wal")] {
            do {
                try fm.removeItem(at: path)
            } catch CocoaError.fileNoSuchFile, CocoaError.fileReadNoSuchFile {
                continue
            }
        }
    }
}

/// Everything that lives for as long as one open store does.
@MainActor
final class AppEnvironment {
    let container: ModelContainer
    let stores: AppStores
    let setupCoordinator: SetupCoordinator
    let regenerator: ContentRegenerator
    let router = AppRouter()
    let setupProgress: SetupProgress
    let widgetWriter: WidgetSnapshotWriter
    /// Widget-button taps (§25 H6) waiting in the app group, written into the stores.
    let widgetInbox: WidgetActionInbox
    let liveActivities: LiveActivityCoordinator
    /// Brings widgets and Watch up to date after writes the stores didn't see.
    let outsideWrites: OutsideWriteRefresh
    /// Pro subscription state. Inert while `ReleaseScope.proSubscription` is off.
    let pro = ProStore(client: StoreKitProClient())
    #if DEBUG
    let demoSeeder: DemoSeeder
    #endif

    init(container: ModelContainer) {
        self.container = container
        let stores = AppStores(container: container)
        self.stores = stores

        // One store instance (one context) for the feature stores, setup and
        // the demo seeder, so their reads and writes can't go stale against
        // each other (DATA-10).
        let dataStore = stores.dataStore
        let progress = SetupProgress()
        self.setupProgress = progress
        self.setupCoordinator = SetupCoordinator(
            food: dataStore,
            exercise: dataStore,
            workoutTemplate: dataStore,
            mealTemplate: dataStore,
            event: dataStore,
            stores: stores,
            progress: progress
        )
        self.regenerator = Self.makeRegenerator(stores: stores)
        self.widgetWriter = WidgetSnapshotWriter(
            profile: stores.profile, meals: stores.meals, workouts: stores.workouts,
            sleep: stores.sleep, calendar: stores.calendar, water: stores.water,
            health: stores.health, bodyWeight: stores.bodyWeight, fasting: stores.fasting,
            insightText: { [analytics = stores.analytics, workouts = stores.workouts] in
                widgetTopInsight(analytics: analytics, workouts: workouts)
            },
            // The Watch complications get the same numbers (§25 Watch).
            save: { snapshot in
                WidgetSnapshotStore.save(snapshot)
                WatchGlanceSender.shared.send(snapshot)
            })
        WatchGlanceSender.shared.activate()
        // Meals logged from a template remember it, for the favourite-meals widget (§25).
        stores.meals.templateLinks = MealTemplateLinks()
        self.widgetInbox = WidgetActionInbox(
            water: stores.water, calendar: stores.calendar, fasting: stores.fasting, meals: stores.meals)
        self.liveActivities = LiveActivityCoordinator(
            workouts: stores.workouts, sleep: stores.sleep, presenter: LiveActivityController.shared,
            fasting: stores.fasting,
            // Pro F5 (`proFasting`) and the "What to show" fasting switch, as the widgets.
            fastingEnabled: {
                HomeScreenWidgetGate.unlocked(.fasting, unlocked: WidgetProState.load()) && Preferences().fastingShown
            })
        #if DEBUG
        self.demoSeeder = DemoSeeder(store: dataStore, prefs: Preferences(), appStores: stores)
        #endif
        // Writes the stores didn't see (§25): widget, control, Live Activity and Watch
        // taps, a Siri weigh-in. Written at once, even with the app in the background;
        // the snapshot save reloads the widgets and pushes the new glance to the Watch.
        let outside = OutsideWriteRefresh(
            inbox: widgetInbox, writer: widgetWriter, bodyWeight: stores.bodyWeight, health: stores.health)
        self.outsideWrites = outside
        WatchGlanceSender.shared.onActions = { await outside.refresh(after: .taps) }
        OutsideWriteSignal.handler = { await outside.refresh(after: $0) }
        OutsideWriteSignal.observeDarwin()
        BackgroundRefresh.shared.attach(stores: stores, outside: outside)
        // Notification buttons that run without a window (Watch, lock screen).
        NotificationActionHandler.shared.attachBackground(stores: stores)
    }

    /// Settings screens ask this to rebuild generated content after a profile
    /// edit (SET-5) or a content-language switch (SET-4).
    private static func makeRegenerator(stores: AppStores) -> ContentRegenerator {
        let ds = stores.dataStore
        return ContentRegenerator(
            profileChanged: { profile in
                do {
                    let regen = ContentRegenerationService(
                        food: ds, mealTemplate: ds, workoutTemplate: ds, exercise: ds, event: ds
                    )
                    try await regen.regenerate(profile: profile, language: SetupFlags.resolvedContentLanguage())
                    await stores.loadAll()
                    await stores.calendar.rescheduleNotifications()
                    return true
                } catch {
                    Log.setup.error("regenerate failed: \(error.localizedDescription, privacy: .public)")
                    return false
                }
            },
            switchLanguage: { language in
                SetupFlags.applyLanguage(language)
                do {
                    let service = ContentLanguageService(
                        food: ds, exercise: ds, mealTemplate: ds,
                        workoutTemplate: ds, event: ds, profile: ds
                    )
                    _ = try await service.switchTo(language)
                    NotificationScheduler().registerCategories(copy: .catalog)
                    await stores.loadAll()
                    await stores.calendar.rescheduleNotifications()
                    return true
                } catch {
                    Log.setup.error("language switch failed: \(error.localizedDescription, privacy: .public)")
                    return false
                }
            }
        )
    }
}

#if DEBUG
struct TourSheetName: Identifiable { let id: String }

extension AppContentView {
    /// `--tour <name>` (screenshot tour): push the page or present the sheet.
    func openTourScreen() async {
        guard let name = UITestSupport.tourName else { return }
        await stores.meals.loadTemplates()
        await stores.meals.loadFoods()
        if DebugTour.sheetNames.contains(name) {
            tourSheet = TourSheetName(id: name)
            return
        }
        let meals = stores.meals, workouts = stores.workouts
        guard let (route, tab) = DebugTour.route(
            named: name, mealId: meals.todayMeals.first?.id,
            mealTemplateId: meals.mealTemplates.first?.id,
            workoutTemplateId: workouts.templates.first?.id,
            sessionId: workouts.activeSession?.id ?? workouts.recentSessions.first?.id)
        else { return }
        if [.dashboard, .meals, .workouts, .sleep].contains(route) {
            environment.router.select(tab)
        } else {
            environment.router.navigate(to: route, in: tab)
        }
    }
}
#endif

/// The app proper: root view, setup overlay and the launch / foreground work.
struct AppContentView: View {
    let environment: AppEnvironment
    @Environment(\.scenePhase) private var scenePhase
    /// Settings → "What to show" (L14), as stored.
    @StoredAreaChoices private var storedAreas
    #if DEBUG
    @State private var tourSheet: TourSheetName?
    #endif

    private var stores: AppStores { environment.stores }

    /// The Pro features this user sees; DEBUG `--all-features` unlocks every one.
    private var proFeatures: ProFeatures {
        #if DEBUG
        if UITestSupport.allFeatures { return .allOn }
        #endif
        return environment.pro.features
    }

    /// The free features built ahead; DEBUG `--all-features` shows them all.
    private var laterFeatures: LaterFeatures {
        #if DEBUG
        if UITestSupport.allFeatures { return .allOn }
        #endif
        return .current
    }

    /// The areas the app shows: the stored switches while `ReleaseScope.showsAreaChoices`
    /// is on, everything otherwise.
    private var areas: AreaChoices { _storedAreas.effective }

    /// L9's rating prompts; none during UI tests, so Apple's sheet never covers a run.
    private var ratingPrompts: RatingPromptStore? {
        #if DEBUG
        if UITestSupport.isUITesting { return nil }
        #endif
        return RatingPromptStore()
    }

    var body: some View {
        ZStack {
            RootView()
                .environment(stores.profile)
                .environment(stores.meals)
                .environment(stores.workouts)
                .environment(stores.sleep)
                .environment(stores.calendar)
                .environment(stores.analytics)
                .environment(stores.health)
                .environment(stores.bodyWeight)
                .environment(stores.water)
                .environment(stores.fasting)
                .environment(stores.measurements)
                .environment(environment.router)
                .environment(\.contentRegenerator, environment.regenerator)
                .environment(environment.pro)
                .environment(\.proFeatures, proFeatures)
                .environment(\.laterFeatures, laterFeatures)
                .environment(\.areaChoices, areas)
                .environment(\.ratingPrompts, ratingPrompts)
                #if DEBUG
                .environment(environment.demoSeeder)
                #endif
            SetupOverlay(progress: environment.setupProgress) {
                Task { await environment.setupCoordinator.seedIfNeeded() }
            }
        }
        #if DEBUG
        .sheet(item: $tourSheet) { sheet in
            DebugTourSheet(name: sheet.id)
                .environment(stores.profile)
                .environment(stores.meals)
                .environment(stores.workouts)
                .environment(stores.sleep)
                .environment(stores.calendar)
                .environment(stores.analytics)
                .environment(stores.health)
                .environment(stores.bodyWeight)
                .environment(stores.water)
                .environment(stores.fasting)
                .environment(stores.measurements)
                .environment(environment.router)
                .environment(environment.pro)
                .environment(\.proFeatures, proFeatures)
                .environment(\.laterFeatures, laterFeatures)
                .environment(\.areaChoices, areas)
        }
        #endif
        // Widget taps: wellness://tab/meals, wellness://calendar ...
        // A hidden area is quiet (L14): its reminders, weekly-summary lines, widget
        // lines and Live Activity go; shown again, they are rebuilt.
        .onChange(of: areas, initial: true) { old, new in
            environment.router.areas = new
            guard old != new else { return }
            environment.liveActivities.scheduleReconcile()
            Task {
                await stores.calendar.rescheduleNotifications()
                await stores.refreshWeeklySummary()
                await environment.widgetWriter.refresh()
            }
        }
        // The widget extension can't see `\.proFeatures`: share what this user has,
        // so the Pro widget options (§25 H5) follow the same rule.
        .onChange(of: proFeatures, initial: true) { _, features in
            if WidgetProState.save(features) { WidgetCenter.shared.reloadAllTimelines() }
        }
        .onOpenURL { url in
            environment.router.open(url: url)
        }
        .task {
            // Entitlements + Transaction.updates; a no-op while the subscription is off.
            await environment.pro.start()
        }
        .task {
            // The rating prompt's quiet period starts at the first launch (L9).
            ratingPrompts?.noteLaunch()
        }
        .task {
            #if DEBUG
            await UITestSupport.applyPostLaunchState(container: environment.container)
            #endif
            await stores.loadAll()
            await stores.health.refresh()
            await switchContentToReleaseLanguageIfNeeded()
            #if DEBUG
            if UITestSupport.shouldDemoSeed {
                await environment.demoSeeder.seedDemoData(days: UITestSupport.demoDays)
            } else {
                await launchSetupAndNotifications()
            }
            #else
            await launchSetupAndNotifications()
            #endif
            NotificationActionHandler.shared.attach(stores: stores, router: environment.router)
            environment.router.openPendingLink()
            #if DEBUG
            await openTourScreen()
            #endif
            // Loaded: watch the stores from here on, end any Live Activity left
            // by a killed session, and put real data in the widgets (WID-1/2).
            await stores.refreshProFeatures(proFeatures, atLaunch: true)
            await environment.widgetInbox.drain()
            environment.widgetWriter.start()
            environment.liveActivities.start()
            await environment.widgetWriter.refresh()
            BackgroundRefresh.shared.schedule()
        }
        .onChange(of: stores.profile.hasProfile) { _, hasProfile in
            #if DEBUG
            if UITestSupport.shouldDemoSeed { return }
            #endif
            if hasProfile {
                Task { await environment.setupCoordinator.seedIfNeeded() }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                // Pending requests can only be trusted as fresh if they're
                // rebuilt whenever the app comes forward (NTF-6).
                environment.router.openPendingLink()
                environment.liveActivities.scheduleReconcile()
                Task {
                    await stores.calendar.load()
                    await stores.calendar.rescheduleNotificationsIfChanged()
                    await stores.refreshWeeklySummary()
                    await stores.refreshProFeatures(proFeatures)
                    // Apple Health, weigh-ins saved by Siri, widget taps since the last
                    // visit (§25 H6) — then the snapshot, the widgets and the Watch.
                    await environment.outsideWrites.refreshAll()
                }
            case .background:
                BackgroundRefresh.shared.schedule()
                Task {
                    await environment.widgetWriter.refresh()
                    // Everything logged in this visit reaches Saturday's summary (W1).
                    await stores.refreshWeeklySummary()
                }
            default:
                break
            }
        }
    }

    /// A profile set up in English before the release went Hebrew-only gets its
    /// foods, exercises, templates and events rewritten in Hebrew, once.
    private func switchContentToReleaseLanguageIfNeeded() async {
        guard let language = ReleaseScope.fixedLanguage,
              stores.profile.hasProfile,
              SetupFlags.isSetupComplete(),
              SetupFlags.resolvedContentLanguage() != language else { return }
        _ = await environment.regenerator.switchLanguage(language)
    }

    /// Finishes an interrupted setup (killed mid-seed) and rebuilds reminders.
    private func launchSetupAndNotifications() async {
        await environment.setupCoordinator.seedIfNeeded()
        do {
            // Existing installs pick up catalog tags added after they seeded (keto/paleo, sesame).
            try await CatalogTagMigration.runIfNeeded(foods: stores.dataStore)
            // …and the starter exercises added after they seeded (loaded press / row / machine variations).
            try await StarterExerciseMigration.runIfNeeded(exercises: stores.dataStore)
            // Sheet-created weekly events from before 5.5 used 0-based weekdays.
            try await WeekdayConventionMigration.runIfNeeded(
                events: stores.dataStore, workoutTemplates: stores.dataStore, mealTemplates: stores.dataStore
            )
        } catch {
            Log.setup.error("catalog tag migration failed: \(error.localizedDescription, privacy: .public)")
        }
        do {
            // Existing installs get the Tzameret foods (Israeli national nutrition database, L5).
            if try await TzameretFoodMigration.runIfNeeded(foods: stores.dataStore) > 0 {
                await stores.meals.loadFoods()
            }
        } catch {
            Log.setup.error("Tzameret food migration failed: \(error.localizedDescription, privacy: .public)")
        }
        await stores.calendar.rescheduleNotifications()
        await stores.refreshWeeklySummary()
    }
}

#if DEBUG
@MainActor @Observable
final class DemoSeeder {
    private(set) var isSeeding = false
    private let store: SwiftDataStore
    private let prefs: Preferences
    private let appStores: AppStores

    init(store: SwiftDataStore, prefs: Preferences, appStores: AppStores) {
        self.store = store
        self.prefs = prefs
        self.appStores = appStores
    }

    // Change to .english for English seed data
    static let seedLanguage: AppLanguage = .hebrew

    func seedDemoData(days: Int? = nil) async {
        isSeeding = true
        defer { isSeeding = false }
        await appStores.calendar.cancelAllNotifications()
        do {
            try await store.deleteAllData()
            Log.app.debug("demo: all data cleared")
        } catch {
            Log.app.error("demo clear failed: \(error.localizedDescription, privacy: .public)")
        }
        let service = DemoSeedService(
            food: store, meal: store, mealTemplate: store,
            exercise: store, workoutTemplate: store,
            workoutSession: store, sleep: store,
            bodyWeight: store, event: store,
            profile: store, occurrence: store, prefs: prefs
        )
        do {
            try await service.seed(language: Self.seedLanguage,
                                   historyDays: days ?? DemoSeedService.historyDays)
            SetupFlags.markSetupComplete()
            WeekdayConventionMigration.markDone()   // demo data is already 1–7
            Log.app.debug("demo: seed completed")
        } catch {
            Log.app.error("demo seed failed: \(error.localizedDescription, privacy: .public)")
        }
        await appStores.loadAll()
        await appStores.calendar.rescheduleNotifications()
    }
}
#endif

extension AppStores {
    /// Pro (F5), only while the feature is on: re-posts (or withdraws) the running
    /// fast's end notification; at launch only (no editor can be open then), drops
    /// progress photos no entry refers to.
    @MainActor
    func refreshProFeatures(_ features: ProFeatures, atLaunch: Bool = false) async {
        if features.fasting { await fasting.refreshNotification() }
        if features.measurements, atLaunch {
            await measurements.load()
            measurements.removeOrphanPhotos()
        }
    }

    /// Rebuilds the pending weekly summary (W1) from this week's logs.
    @MainActor
    func refreshWeeklySummary() async {
        await WeeklySummaryNotifier.refresh(
            analytics: analytics, profile: profile.profile, workouts: workouts, calendar: calendar)
    }
}

@MainActor
struct AppStores {
    let profile: ProfileFeatureStore
    let meals: MealFeatureStore
    let workouts: WorkoutFeatureStore
    let sleep: SleepFeatureStore
    let calendar: CalendarFeatureStore
    let analytics: AnalyticsFeatureStore
    let health: HealthFeatureStore
    let bodyWeight: BodyWeightFeatureStore
    /// Water tracking (W3); its views stay hidden while `ReleaseScope.showsWaterTracking` is off.
    let water: WaterFeatureStore
    /// Intermittent fasting (Pro, F5); hidden while `ReleaseScope.proFasting` is off.
    let fasting: FastingFeatureStore
    /// Body measurements + on-device progress photos (Pro, F5); hidden while
    /// `ReleaseScope.proMeasurements` is off.
    let measurements: MeasurementFeatureStore
    /// The single store instance behind every feature store.
    let dataStore: SwiftDataStore

    /// Open Food Facts; DEBUG `--fake-scan` swaps in a fixed answer so the tour
    /// and the simulator never go online.
    private static var barcodeLookup: any OnlineProductLookup {
        #if DEBUG
        if DebugBarcode.fakeScan != nil { return DebugBarcode.Lookup() }
        #endif
        return OpenFoodFactsClient()
    }

    /// "Search more products online" (L10): Open Food Facts by name, only the
    /// search text is sent. DEBUG tour / fake flags swap in a fixed answer.
    private static var foodSearch: OnlineFoodSearch {
        #if DEBUG
        if DebugFoodSearch.usesFake { return OnlineFoodSearch(searcher: DebugFoodSearch.Searcher()) }
        #endif
        return OnlineFoodSearch(searcher: OpenFoodFactsClient())
    }

    init(container: ModelContainer) {
        let store = SwiftDataStore(modelContainer: container)
        dataStore = store

        profile = ProfileFeatureStore(store: store)
        // Barcode lookup: own foods first, then Open Food Facts (only the barcode is sent).
        meals = MealFeatureStore(
            store: store, foodStore: store, templateStore: store,
            onlineLookup: Self.barcodeLookup,
            onlineSearch: Self.foodSearch
        )
        workouts = WorkoutFeatureStore(
            templateStore: store, sessionStore: store, exerciseStore: store
        )
        sleep = SleepFeatureStore(store: store)
        bodyWeight = BodyWeightFeatureStore(store: store)
        calendar = CalendarFeatureStore(
            store: store,
            occurrenceStore: store,
            coordinator: NotificationCoordinator(),
            history: CalendarHistorySource(meals: store, sessions: store, sleep: store)
        )
        analytics = AnalyticsFeatureStore(
            mealStore: store, sessionStore: store,
            sleepStore: store, bodyWeightStore: store
        )

        // Apple Health: imports feed the sleep and analytics stores; the user's own
        // logs are written back (only once connected in Settings).
        let health = HealthFeatureStore(source: HealthKitSource())
        self.health = health
        let sleepStore = sleep, analyticsStore = analytics
        health.onRefresh = { h in
            sleepStore.importedNights = h.sleep
            analyticsStore.importedSleep = h.sleep
            analyticsStore.importedWeighIns = h.weighIns
        }
        sleep.onNightLogged = { entry in Task { await health.record(sleep: entry) } }
        water = WaterFeatureStore(store: store, health: health)
        fasting = FastingFeatureStore(store: store, notifier: FastingNotifications.notifier())
        measurements = MeasurementFeatureStore(store: store)

        // A finished session started from a planned workout completes that day's
        // occurrence, so the calendar and dashboard stop showing it as planned (WO-5).
        let calendar = calendar
        workouts.onSessionFinished = { session in
            await health.record(session: session)
            guard let eventId = session.sourceEventId else { return }
            do {
                try await calendar.linkLog(eventId: eventId, on: session.startedAt, logId: session.id)
            } catch {
                Log.app.error("link finished session failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    func loadAll() async {
        await profile.load()
        await meals.load()
        await workouts.load()
        await sleep.load()
        await calendar.load()
    }
}
