#if canImport(AppKit)
import Foundation
import SwiftUI
import Testing
import WellnessModels
import WellnessServices
import WellnessStores
import WellnessTestSupport
@testable import WellnessUI

/// The screens and sheets that are not `AppRoute`s: the shell, the setup overlay and every
/// sheet. Each is constructed the way its presenter does, with
/// real fixture data.
enum DirectScreen: String, CaseIterable, Sendable, CustomTestStringConvertible {
    // Shell and first run
    case appShell
    case setupOverlayIdle, setupOverlayRunning, setupOverlayFailed
    // Meals
    case foodEditorNew, foodEditorEdit, foodSelector, micronutrientsDay, micronutrientsWeek
    case barcodeScanner, foodEditorScanned, foodEditorBarcodeOffline, copyDay, copyMeal
    // Workouts
    case setEdit, setEditBodyweight, exercisePicker, exerciseEditorNew, exerciseEditorEdit
    case exerciseSwap, exerciseSwapInSession
    case workoutHistory, exerciseProgressList, strengthProgress
    // Calendar, sleep, weight
    case eventSchedulingNew, eventSchedulingEdit, addSleepNew, addSleepEdit, bodyWeightSheet
    // Pro features switched on (ReleaseScope `pro…` flags are false in the shipped build)
    case settingsPro, appearancePro, advancedThemePro, mealsPro
    // The subscription on (ReleaseScope.proSubscription): locked entries, paywall, Settings → Pro.
    case settingsProLocked, advancedThemeProLocked, paywall, paywallOffline, proSettingsFree, proSettingsGift
    // Notification settings with Shabbat mode on (its time pickers showing)
    case notificationsShabbat

    var testDescription: String { rawValue }

    /// The idle setup overlay renders nothing by design.
    var drawsContent: Bool { self != .setupOverlayIdle }

    /// Screens that read no store need only one dataset.
    var datasets: [RenderDatasetKind] {
        switch self {
        case .setupOverlayIdle, .setupOverlayRunning, .setupOverlayFailed,
             .setEdit, .setEditBodyweight, .barcodeScanner, .copyDay, .copyMeal:
            [.empty]
        default:
            RenderDatasetKind.allCases
        }
    }

    @MainActor
    func view(_ h: StoreHarness) -> AnyView {
        switch self {
        case .appShell: return AnyView(AppShell())
        case .setupOverlayIdle: return AnyView(SetupOverlay(progress: Self.progress(.idle), retry: {}))
        case .setupOverlayRunning: return AnyView(SetupOverlay(progress: Self.progress(.running), retry: {}))
        case .setupOverlayFailed: return AnyView(SetupOverlay(progress: Self.progress(.failed), retry: {}))

        case .foodEditorNew: return AnyView(FoodEditorSheet(food: nil))
        case .foodEditorEdit: return AnyView(FoodEditorSheet(food: Fixture.food(id: "edit", name: "Rice", brand: "Acme")))
        case .foodSelector: return AnyView(FoodSelectorSheet(onSelect: { _ in }))
        case .micronutrientsDay: return AnyView(MicronutrientsScreen(meals: h.meals.todayMeals, isWeek: false))
        case .micronutrientsWeek: return AnyView(MicronutrientsScreen(meals: h.meals.weekMeals, isWeek: true))
        case .barcodeScanner: return AnyView(BarcodeScannerSheet(onScan: { _ in }))
        case .foodEditorScanned:
            var food = Fixture.food(id: "scan", name: "חומוס", brand: "צבר", unit: "100g", kcal: 281, protein: 7.2, carbs: 11, fat: 23.5)
            food.barcode = "7290000066318"
            return AnyView(FoodEditorSheet(draft: food, notice: .foundOnline))
        case .foodEditorBarcodeOffline:
            var food = Fixture.food(id: "scan", name: "", unit: "100g", kcal: 0, protein: 0, carbs: 0, fat: 0)
            food.barcode = "7290000066318"
            return AnyView(FoodEditorSheet(draft: food, notice: .offline))
        case .copyDay:
            return AnyView(CopyToDateSheet(subject: .day(Fixture.referenceDay, mealCount: 3), now: referenceNow, onCopy: { _ in }))
        case .copyMeal:
            return AnyView(CopyToDateSheet(subject: .meal(Fixture.meal(id: "copy")), now: referenceNow, onCopy: { _ in }))

        case .setEdit:
            return AnyView(SetEditSheet(entry: Fixture.setEntry(reps: 8, weight: 60), unit: "kg", onSave: { _ in }, onDelete: { _ in }))
        case .setEditBodyweight:
            return AnyView(SetEditSheet(entry: Fixture.setEntry(reps: 12), unit: "bodyweight", onSave: { _ in }, onDelete: { _ in }))
        case .exercisePicker: return AnyView(ExercisePickerSheet(onAdd: { _ in }))
        case .exerciseSwap:
            return AnyView(ExerciseSwapSheet(
                original: Fixture.exercise(id: "swap", name: "Bench", primaryMuscle: "Chest", equipment: [.barbellRack]),
                excluding: [], offersPlanChange: false, onSwap: { _, _ in }))
        case .exerciseSwapInSession:
            return AnyView(ExerciseSwapSheet(
                original: Fixture.exercise(id: "swap", name: "Bench", primaryMuscle: "Chest", equipment: [.barbellRack]),
                excluding: [], offersPlanChange: true, onSwap: { _, _ in }))
        case .exerciseEditorNew: return AnyView(ExerciseEditorSheet(exercise: nil))
        case .exerciseEditorEdit:
            return AnyView(ExerciseEditorSheet(exercise: Fixture.exercise(id: "edit", name: "Squat", primaryMuscle: "legs", equipment: [.barbellRack])))
        case .workoutHistory: return AnyView(WorkoutHistoryScreen())
        case .exerciseProgressList: return AnyView(ExerciseProgressListScreen())
        case .strengthProgress:
            return AnyView(StrengthProgressSection(
                allSessions: h.workouts.recentSessions,
                period: DateInterval(start: at(2026, 2, 8), end: referenceNow)))

        case .eventSchedulingNew: return AnyView(EventSchedulingSheet(event: nil, date: referenceNow))
        case .eventSchedulingEdit:
            return AnyView(EventSchedulingSheet(
                event: Fixture.event(id: "edit", title: "Workout", type: .workout, scheduledAt: at(2026, 3, 2, 18),
                                     recurrence: .weekly, recurrenceDays: [2, 4]),
                date: referenceNow, occurrenceDate: referenceNow))
        case .addSleepNew: return AnyView(AddSleepSheet())
        case .addSleepEdit:
            return AnyView(AddSleepSheet(entry: Fixture.sleep(id: "edit", startedAt: at(2026, 3, 9, 23), endedAt: at(2026, 3, 10, 7), quality: 4)))
        case .bodyWeightSheet: return AnyView(BodyWeightSheet())

        case .settingsPro: return AnyView(SettingsScreen().environment(\.proFeatures, .allOn))
        case .appearancePro: return AnyView(AppearanceSettingsScreen().environment(\.proFeatures, .allOn))
        case .advancedThemePro: return AnyView(AdvancedThemeScreen().environment(\.proFeatures, .allOn))
        case .mealsPro: return AnyView(MealsScreen().environment(\.proFeatures, .allOn))
        case .settingsProLocked:
            return AnyView(SettingsScreen()
                .environment(\.proFeatures, Self.lockedPro)
                .environment(Self.proStore()))
        case .advancedThemeProLocked:
            return AnyView(AdvancedThemeScreen().environment(\.proFeatures, Self.lockedPro))
        case .paywall:
            // The screen's own `.task` loads the plans from the fake.
            let store = Self.proStore()
            return AnyView(PaywallScreen().environment(\.proFeatures, Self.lockedPro).environment(store))
        case .paywallOffline:
            let client = FakeProStoreClient()
            client.plansFail = true
            let store = Self.proStore(client)
            return AnyView(PaywallScreen().environment(\.proFeatures, Self.lockedPro).environment(store))
        case .proSettingsFree:
            return AnyView(ProSettingsScreen().environment(Self.proStore()))
        case .proSettingsGift:
            let client = FakeProStoreClient()
            client.originalVersion = "1"
            // The screen's `.task` refreshes and finds the early-user gift.
            let store = Self.proStore(client)
            return AnyView(ProSettingsScreen().environment(store))
        case .notificationsShabbat:
            let store = NotificationPreferencesStore(defaults: TestDefaults.make())
            store.save(NotificationPrefs(quietHoursEnabled: true, shabbatModeEnabled: true))
            return AnyView(NotificationSettingsScreen(
                prefsStore: store, scheduler: NotificationScheduler(center: RecordingNotificationCenter())))
        }
    }

    // MARK: - Fixture data

    /// Every Pro feature flagged on, the user without Pro.
    private static let lockedPro = ProFeatures.resolved(
        hasPro: false, subscriptionEnabled: true, flags: Set(ProFeature.allCases))

    @MainActor private static func proStore(_ client: FakeProStoreClient = FakeProStoreClient()) -> ProStore {
        ProStore(client: client, defaults: TestDefaults.make(), isEnabled: true, firstPaidVersion: "100",
                 now: TestClock(referenceNow).read)
    }

    @MainActor private static func progress(_ phase: SetupProgress.Phase) -> SetupProgress {
        let p = SetupProgress()
        p.phase = phase
        return p
    }
}

struct DirectCase: Sendable, CustomTestStringConvertible {
    let screen: DirectScreen
    let language: RenderLanguage
    let dataset: RenderDatasetKind
    var testDescription: String { "\(screen) · \(language.testDescription) · \(dataset.testDescription)" }

    static var all: [DirectCase] {
        DirectScreen.allCases.flatMap { screen in
            RenderLanguage.allCases.flatMap { language in
                screen.datasets.map { DirectCase(screen: screen, language: language, dataset: $0) }
            }
        }
    }
}
#endif
