import Foundation
import WellnessModels
import WellnessPersistence
import WellnessServices
import WellnessStores

/// In-memory SwiftData plus feature stores wired to one `TestClock`: what every
/// feature-store test builds on. The stores are lazy, so a test pays only for the
/// ones it touches, and all of them read the same `data` and the same clock.
///
/// `calendar` gets the SwiftData occurrence store and an explicit `language`, never
/// the `Preferences()` default (which reads the app's real defaults).
@MainActor
public final class StoreHarness {
    public let data: SwiftDataStore
    public let clock: TestClock
    public let language: AppLanguage
    private let coordinator: NotificationCoordinator?

    /// `coordinator` is handed to `calendar`; nil (the default) means the calendar store
    /// schedules nothing, as before. Build one over a `RecordingNotificationCenter` to
    /// test what a calendar mutation schedules or cancels.
    public init(
        now: Date = referenceNow, language: AppLanguage = .english,
        coordinator: NotificationCoordinator? = nil
    ) throws {
        data = SwiftDataStore(modelContainer: try WellnessContainer.create(inMemory: true))
        clock = TestClock(now)
        self.language = language
        self.coordinator = coordinator
    }

    /// The online barcode lookup behind `meals`: knows nothing until a test adds products.
    public let onlineProducts = FakeOnlineProductLookup()

    /// The online name search behind `meals` (L10): finds nothing until a test adds results.
    public let onlineFoodSearch = FakeOnlineFoodSearch()

    /// No debounce wait in tests: the pause returns at once.
    public private(set) lazy var onlineSearch = OnlineFoodSearch(
        searcher: onlineFoodSearch, pause: { _ in })

    public private(set) lazy var meals = MealFeatureStore(
        store: data, foodStore: data, templateStore: data, onlineLookup: onlineProducts,
        onlineSearch: onlineSearch, now: clock.read)

    public private(set) lazy var workouts = WorkoutFeatureStore(
        templateStore: data, sessionStore: data, exerciseStore: data, now: clock.read)

    public private(set) lazy var sleep = SleepFeatureStore(store: data, now: clock.read)

    public private(set) lazy var calendar = CalendarFeatureStore(
        store: data, occurrenceStore: data, coordinator: coordinator,
        language: { [language] in language }, now: clock.read,
        history: CalendarHistorySource(meals: data, sessions: data, sleep: data))

    public private(set) lazy var bodyWeight = BodyWeightFeatureStore(store: data, now: clock.read)

    public private(set) lazy var analytics = AnalyticsFeatureStore(
        mealStore: data, sessionStore: data, sleepStore: data, bodyWeightStore: data)

    public private(set) lazy var profile = ProfileFeatureStore(store: data)

    /// Apple Health stays disconnected unless a test connects it.
    public let healthSource = FakeHealthSource()
    public private(set) lazy var health = HealthFeatureStore(
        source: healthSource, prefs: Preferences(suiteName: "health-\(UUID().uuidString)"), now: clock.read)

    /// Water over the shared data, its own preferences suite and the Health fake.
    public private(set) lazy var waterPrefs = Preferences(suiteName: "water-\(UUID().uuidString)")
    public private(set) lazy var water = WaterFeatureStore(
        store: data, prefs: waterPrefs, health: health, now: clock.read)

    /// Fasting (Pro, F5) over the shared data, its own preferences suite and a
    /// recording notifier.
    public private(set) lazy var fastingPrefs = Preferences(suiteName: "fasting-\(UUID().uuidString)")
    public let fastingNotifier = RecordingFastingNotifier()
    public private(set) lazy var fasting = FastingFeatureStore(
        store: data, prefs: fastingPrefs, notifier: fastingNotifier, now: clock.read)

    /// Body measurements (Pro, F5) over the shared data; photos in a fresh temp folder.
    public private(set) lazy var photoDirectory = URL.temporaryDirectory
        .appending(path: "progress-photos-\(UUID().uuidString)", directoryHint: .isDirectory)
    public private(set) lazy var measurements = MeasurementFeatureStore(
        store: data, photos: ProgressPhotoStore(directory: photoDirectory), now: clock.read)

    // MARK: - Fault injection

    /// The same data behind a switch: everything works until `flaky.failing = true`,
    /// then every call throws `InjectedFailure`. For "a failed save leaves state
    /// unchanged" tests; feature stores built over it share `data`.
    public private(set) lazy var flaky = FlakyStores(wrapping: data)

    public func flakyMeals() -> MealFeatureStore {
        MealFeatureStore(store: flaky, foodStore: flaky, templateStore: flaky, now: clock.read)
    }

    public func flakyWorkouts() -> WorkoutFeatureStore {
        WorkoutFeatureStore(
            templateStore: flaky, sessionStore: flaky, exerciseStore: flaky, now: clock.read)
    }

    public func flakyCalendar() -> CalendarFeatureStore {
        CalendarFeatureStore(
            store: flaky, occurrenceStore: flaky, language: { [language] in language },
            now: clock.read)
    }

    public func flakyProfile() -> ProfileFeatureStore { ProfileFeatureStore(store: flaky) }

    public func flakySleep() -> SleepFeatureStore { SleepFeatureStore(store: flaky, now: clock.read) }

    public func flakyBodyWeight() -> BodyWeightFeatureStore { BodyWeightFeatureStore(store: flaky, now: clock.read) }

    public func flakyWater() -> WaterFeatureStore {
        WaterFeatureStore(store: flaky, prefs: waterPrefs, health: health, now: clock.read)
    }

    public func flakyFasting() -> FastingFeatureStore {
        FastingFeatureStore(store: flaky, prefs: fastingPrefs, notifier: fastingNotifier, now: clock.read)
    }

    /// Photos in the same folder as `measurements`, so both see the same files.
    public func flakyMeasurements() -> MeasurementFeatureStore {
        MeasurementFeatureStore(store: flaky, photos: ProgressPhotoStore(directory: photoDirectory), now: clock.read)
    }
}
