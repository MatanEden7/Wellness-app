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

    private let container: ModelContainer
    private let stores: AppStores
    private let setupCoordinator: SetupCoordinator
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
        self.stores = AppStores(container: container)

        let dataStore = SwiftDataStore(modelContainer: container)
        self.setupCoordinator = SetupCoordinator(
            food: dataStore,
            exercise: dataStore,
            workoutTemplate: dataStore,
            mealTemplate: dataStore,
            event: dataStore,
            prefs: Preferences(),
            stores: stores
        )
        #if DEBUG
        self.demoSeeder = DemoSeeder(store: dataStore, prefs: Preferences(), appStores: stores)
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(stores.profile)
                .environment(stores.meals)
                .environment(stores.workouts)
                .environment(stores.sleep)
                .environment(stores.calendar)
                .environment(stores.analytics)
                #if DEBUG
                .environment(demoSeeder)
                #endif
                .task {
                    #if DEBUG
                    await UITestSupport.applyPostLaunchState(container: container)
                    #endif
                    await stores.loadAll()
                    #if DEBUG
                    if UITestSupport.shouldDemoSeed {
                        await demoSeeder.seedDemoData()
                    }
                    #endif
                }
                .onChange(of: stores.profile.hasProfile) { _, hasProfile in
                    if hasProfile {
                        Task { await setupCoordinator.seedIfNeeded() }
                    }
                }
        }
        .modelContainer(container)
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
        do {
            try await store.deleteAllData()
            print("[DEMO] All data cleared")
        } catch {
            print("[DEMO] Clear FAILED: \(error)")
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
            print("[DEMO] Seed completed successfully")
        } catch {
            print("[DEMO] Seed FAILED: \(error)")
        }
        await appStores.loadAll()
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

    init(container: ModelContainer) {
        let store = SwiftDataStore(modelContainer: container)

        profile = ProfileFeatureStore(store: store)
        meals = MealFeatureStore(store: store, foodStore: store, templateStore: store)
        workouts = WorkoutFeatureStore(
            templateStore: store, sessionStore: store, exerciseStore: store
        )
        sleep = SleepFeatureStore(store: store)
        calendar = CalendarFeatureStore(
            store: store,
            scheduler: NotificationScheduler()
        )
        analytics = AnalyticsFeatureStore(
            mealStore: store, sessionStore: store,
            sleepStore: store, bodyWeightStore: store
        )
    }

    func loadAll() async {
        await profile.load()
        await meals.load()
        await workouts.load()
        await sleep.load()
        await calendar.load()
    }
}
