import SwiftUI
import SwiftData
import WellnessModels
import WellnessPersistence
import WellnessServices
import WellnessStores
import WellnessUI
import UserNotifications

@main
struct WellnessApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase

    private let container: ModelContainer
    private let stores: AppStores
    private let setupCoordinator: SetupCoordinator
    private let regenerator: ContentRegenerator
    @State private var router = AppRouter()
    @State private var setupProgress: SetupProgress
    #if DEBUG
    private let demoSeeder: DemoSeeder
    #endif

    init() {
        #if DEBUG
        // Before the store is opened, so a reset run really starts clean.
        UITestSupport.applyPreLaunchState()
        #endif
        let container = try! WellnessContainer.create()
        self.container = container
        let stores = AppStores(container: container)
        self.stores = stores

        // One store instance (one context) for the feature stores, setup and
        // the demo seeder, so their reads and writes can't go stale against
        // each other (DATA-10).
        let dataStore = stores.dataStore
        let progress = SetupProgress()
        _setupProgress = State(initialValue: progress)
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
        #if DEBUG
        self.demoSeeder = DemoSeeder(store: dataStore, prefs: Preferences(), appStores: stores)
        #endif
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                RootView()
                    .environment(stores.profile)
                    .environment(stores.meals)
                    .environment(stores.workouts)
                    .environment(stores.sleep)
                    .environment(stores.calendar)
                    .environment(stores.analytics)
                    .environment(router)
                    .environment(\.contentRegenerator, regenerator)
                    #if DEBUG
                    .environment(demoSeeder)
                    #endif
                SetupOverlay(progress: setupProgress) {
                    Task { await setupCoordinator.seedIfNeeded() }
                }
            }
            .task {
                #if DEBUG
                await UITestSupport.applyPostLaunchState(container: container)
                #endif
                await stores.loadAll()
                #if DEBUG
                if UITestSupport.shouldDemoSeed {
                    await demoSeeder.seedDemoData()
                } else {
                    await launchSetupAndNotifications()
                }
                #else
                await launchSetupAndNotifications()
                #endif
                NotificationActionHandler.shared.attach(stores: stores, router: router)
            }
            .onChange(of: stores.profile.hasProfile) { _, hasProfile in
                #if DEBUG
                if UITestSupport.shouldDemoSeed { return }
                #endif
                if hasProfile {
                    Task { await setupCoordinator.seedIfNeeded() }
                }
            }
            .onChange(of: scenePhase) { _, phase in
                // Pending requests can only be trusted as fresh if they're
                // rebuilt whenever the app comes forward (NTF-6).
                guard phase == .active else { return }
                Task {
                    await stores.calendar.load()
                    await stores.calendar.rescheduleNotifications()
                }
            }
        }
        .modelContainer(container)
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
                    NotificationScheduler().registerCategories(language: language)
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

    /// Finishes an interrupted setup (killed mid-seed) and rebuilds reminders.
    private func launchSetupAndNotifications() async {
        await setupCoordinator.seedIfNeeded()
        await stores.calendar.rescheduleNotifications()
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

    func seedDemoData() async {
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
            profile: store, prefs: prefs
        )
        do {
            try await service.seed(language: Self.seedLanguage)
            SetupFlags.markSetupComplete()
            Log.app.debug("demo: seed completed")
        } catch {
            Log.app.error("demo seed failed: \(error.localizedDescription, privacy: .public)")
        }
        await appStores.loadAll()
        await appStores.calendar.rescheduleNotifications()
    }
}
#endif

@MainActor
struct AppStores {
    let profile: ProfileFeatureStore
    let meals: MealFeatureStore
    let workouts: WorkoutFeatureStore
    let sleep: SleepFeatureStore
    let calendar: CalendarFeatureStore
    let analytics: AnalyticsFeatureStore
    /// The single store instance behind every feature store.
    let dataStore: SwiftDataStore

    init(container: ModelContainer) {
        let store = SwiftDataStore(modelContainer: container)
        dataStore = store

        profile = ProfileFeatureStore(store: store)
        meals = MealFeatureStore(store: store, foodStore: store, templateStore: store)
        workouts = WorkoutFeatureStore(
            templateStore: store, sessionStore: store, exerciseStore: store
        )
        sleep = SleepFeatureStore(store: store)
        calendar = CalendarFeatureStore(
            store: store,
            occurrenceStore: store,
            coordinator: NotificationCoordinator()
        )
        analytics = AnalyticsFeatureStore(
            mealStore: store, sessionStore: store,
            sleepStore: store, bodyWeightStore: store
        )

        // A finished session started from a planned workout completes that day's
        // occurrence, so the calendar and dashboard stop showing it as planned (WO-5).
        let calendar = calendar
        workouts.onSessionFinished = { session in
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
