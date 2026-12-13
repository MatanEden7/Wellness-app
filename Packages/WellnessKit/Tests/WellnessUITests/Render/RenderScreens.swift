#if canImport(AppKit)
import Foundation
import SwiftUI
import Testing
import WellnessDomain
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
    // Online name search (L10): the offer, results, no results, offline, an incomplete pick
    case foodSearchOnlineOffer, foodSearchOnlineResults, foodSearchOnlineNoResults, foodSearchOnlineOffline
    case foodEditorOnlineIncomplete
    // Workouts
    case setEdit, setEditBodyweight, exercisePicker, exerciseEditorNew, exerciseEditorEdit
    case exerciseSwap, exerciseSwapInSession
    case workoutHistory, exerciseProgressList, strengthProgress
    // Smart progression (W-7, Pro): the session's notes and a template's history
    case planAdjustedCard, deloadScheduled, deloadStalled, planChangeHistory
    // Calendar, sleep, weight
    case eventSchedulingNew, eventSchedulingEdit, addSleepNew, addSleepEdit, bodyWeightSheet
    // Pro features switched on (ReleaseScope `pro…` flags are false in the shipped build)
    case settingsPro, appearancePro, advancedThemePro, mealsPro
    // The subscription on (ReleaseScope.proSubscription): locked entries, paywall, Settings → Pro.
    case settingsProLocked, advancedThemeProLocked, paywall, paywallOffline, proSettingsFree, proSettingsGift
    // Notification settings with Shabbat mode on (its time pickers showing)
    case notificationsShabbat
    // Free features built ahead (ReleaseScope water / label flags are false in the shipped build)
    case dashboardWater, waterCard, settingsWater
    case foodEditorLabelOffer, foodEditorLabelRead, foodEditorLabelNotRead
    // Share cards (L12): the preview sheets and the card with every opt-in number on
    case shareWeekSheet, sharePersonalBestSheet, shareWeekCardAll, shareWeekCardSparse, shareWeekCardDark
    // What to show (L14): the Settings section (all features, last main area locked, flag
    // off) and the screens with areas hidden
    case settingsAreasAllFeatures, settingsAreasLastMain, settingsAreasFlagOff
    case appShellFewAreas, dashboardFewAreas, analyticsFewAreas, eventSchedulingFewAreas
    case shareWeekSheetFewAreas, monthlyReportFewAreas
    case onboardingGoalAreas, onboardingGoalNoWorkouts, onboardingSummaryMealsOnly, onboardingRemindersSleepOnly
    case planRevealMealsOnly
    // Pro F5 (ReleaseScope.proFasting / proMeasurements are false in the shipped build)
    case dashboardFasting, fastingCard, fastingScreen, settingsFasting
    case analyticsMeasurements, measurementsList, measurementEditorNew, measurementEditorEdit, analyticsProLocked
    // Custom Home (F6; ReleaseScope.showsHomeEditor / proCustomHome are false in the shipped
    // build): every card, small pairs, pages, edit mode, the gallery, empty and Pro-locked Home
    case homeEditorAllCards, homeEditing, homeEditingSecondPage, homeEmpty, homeEditingProLocked
    case homeFewAreas, homeGallery

    var testDescription: String { rawValue }

    /// The idle setup overlay renders nothing by design.
    var drawsContent: Bool { self != .setupOverlayIdle }

    /// Screens that read no store need only one dataset.
    var datasets: [RenderDatasetKind] {
        switch self {
        case .setupOverlayIdle, .setupOverlayRunning, .setupOverlayFailed,
             .setEdit, .setEditBodyweight, .barcodeScanner, .copyDay, .copyMeal,
             .deloadScheduled, .deloadStalled,
             .shareWeekSheet, .sharePersonalBestSheet, .shareWeekCardAll, .shareWeekCardSparse, .shareWeekCardDark,
             .shareWeekSheetFewAreas:
            [.empty]
        default:
            RenderDatasetKind.allCases
        }
    }

    /// One change of every kind (exercise names come from the dataset, blank when empty).
    static var progressionChanges: [SmartProgression.Change] {
        func change(_ reason: SmartProgression.Reason, _ from: SmartProgression.Prescription,
                    _ to: SmartProgression.Prescription, handSet: Bool = false, suggested: String? = nil)
            -> SmartProgression.Change {
            SmartProgression.Change(templateId: "t", rowId: reason.rawValue, exerciseId: "e1", sessionId: "s",
                                    date: at(2026, 3, 9), from: from, to: to, reason: reason,
                                    overridesHandSet: handSet, suggestedExerciseId: suggested)
        }
        return [
            change(.hitAllReps, .init(sets: 3, reps: 8, weight: 60), .init(sets: 3, reps: 8, weight: 62.5), handSet: true),
            change(.repsUp, .init(sets: 3, reps: 10, weight: 10), .init(sets: 3, reps: 11, weight: 10)),
            change(.topOfRange, .init(sets: 3, reps: 14, weight: 10), .init(sets: 3, reps: 10, weight: 12.5)),
            change(.missedThreeTimes, .init(sets: 3, reps: 8, weight: 80), .init(sets: 3, reps: 8, weight: 72.5)),
            change(.foundYourWeight, .init(sets: 3, reps: 8, weight: 40), .init(sets: 3, reps: 8, weight: 25)),
            change(.keptYourValue, .init(sets: 3, reps: 8, weight: 62.5), .init(sets: 3, reps: 8, weight: 70)),
            change(.harderVariation, .init(sets: 3, reps: 20, weight: nil), .init(sets: 3, reps: 20, weight: nil)),
        ]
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
        case .foodSearchOnlineOffer:
            return AnyView(FoodSelectorSheet(onSelect: { _ in }, initialSearch: "שקשוקה ביתית"))
        case .foodSearchOnlineResults:
            h.onlineFoodSearch.results["חומוס"] = [
                OnlineFoodProduct(barcode: "7290000066318", name: "חומוס צבר", brand: "צבר",
                                  kcalPer100g: 281, proteinPer100g: 7.2, carbsPer100g: 11, fatPer100g: 23.5),
                OnlineFoodProduct(barcode: "", name: "סלט חומוס ביתי עם הרבה מאוד תוספות וטחינה גולמית", kcalPer100g: 250),
            ]
            return AnyView(FoodSelectorSheet(onSelect: { _ in }, initialSearch: "חומוס", startsOnlineSearch: true))
        case .foodSearchOnlineNoResults:
            return AnyView(FoodSelectorSheet(onSelect: { _ in }, initialSearch: "שקשוקה ביתית", startsOnlineSearch: true))
        case .foodSearchOnlineOffline:
            h.onlineFoodSearch.offline = true
            return AnyView(FoodSelectorSheet(onSelect: { _ in }, initialSearch: "שקשוקה ביתית", startsOnlineSearch: true))
        case .foodEditorOnlineIncomplete:
            let food = Fixture.food(id: "online", name: "סלט חומוס", unit: "100g", kcal: 250, protein: 0, carbs: 0, fat: 0)
            return AnyView(FoodEditorSheet(draft: food, notice: .foundOnlineIncomplete))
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
        case .planAdjustedCard:
            return AnyView(ScrollView { PlanAdjustedCard(changes: Self.progressionChanges, onClose: {}) })
        case .deloadScheduled:
            return AnyView(ScrollView { DeloadBanner(deload: .init(reason: .scheduled, until: at(2026, 3, 15))) })
        case .deloadStalled:
            return AnyView(ScrollView { DeloadBanner(deload: .init(reason: .stalled, until: at(2026, 3, 15))) })
        case .planChangeHistory:
            return AnyView(NavigationStack { PlanChangeHistoryScreen(changes: Self.progressionChanges) })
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
        case .dashboardWater: return AnyView(DashboardScreen().environment(\.laterFeatures, .allOn))
        case .waterCard: return AnyView(WaterCard(enabledOverride: true).environment(\.laterFeatures, .allOn))
        case .settingsWater: return AnyView(SettingsScreen().environment(\.laterFeatures, .allOn))
        case .foodEditorLabelOffer: return AnyView(Self.labelEditor(.notFound))
        case .foodEditorLabelRead: return AnyView(Self.labelEditor(.labelRead(3)))
        case .foodEditorLabelNotRead: return AnyView(Self.labelEditor(.labelNotRead))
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
        case .shareWeekSheet:
            return AnyView(NavigationStack { ShareCardSheet(card: .week(Self.shareStats)) })
        case .sharePersonalBestSheet:
            return AnyView(NavigationStack {
                ShareCardSheet(card: .personalBest(exercise: "Squat", detail: "100 × 5"))
            })
        case .shareWeekCardAll:
            return AnyView(ShareCardView(card: .week(Self.shareStats), showsKcal: true, showsWeight: true))
        case .shareWeekCardDark:
            return AnyView(ShareCardView(card: .week(Self.shareStats), showsKcal: true, showsWeight: true)
                .environment(\.colorScheme, .dark))
        case .shareWeekCardSparse:
            return AnyView(ShareCardView(card: .week(WeeklyShareStats(
                workouts: 0, personalBests: 0, loggedDays: 1, averageKcal: nil, weightChangeKg: nil))))
        case .settingsAreasAllFeatures:
            return AnyView(SettingsScreen()
                .environment(\.laterFeatures, .allOn)
                .environment(\.proFeatures, .allOn))
        case .settingsAreasLastMain:
            // Only Sleep left: its switch is disabled, with the reason under it.
            let defaults = TestDefaults.make()
            Preferences(defaults: defaults).areaChoices = AreaChoices(hidden: [.meals, .workouts, .insights])
            return AnyView(SettingsScreen().defaultAppStorage(defaults))
        case .settingsAreasFlagOff:
            return AnyView(SettingsScreen()
                .environment(\.showsAreaChoices, false)
                .environment(\.laterFeatures, .allOn)
                .environment(\.proFeatures, .allOn))
        case .appShellFewAreas:
            return AnyView(AppShell().environment(\.areaChoices, Self.fewAreas))
        case .dashboardFewAreas:
            return AnyView(DashboardScreen().environment(\.areaChoices, Self.fewAreas))
        case .analyticsFewAreas:
            return AnyView(AnalyticsScreen().environment(\.areaChoices, Self.fewAreas))
        case .eventSchedulingFewAreas:
            return AnyView(EventSchedulingSheet(date: referenceNow).environment(\.areaChoices, Self.fewAreas))
        case .shareWeekSheetFewAreas:
            return AnyView(NavigationStack { ShareCardSheet(card: .week(Self.shareStats), areas: Self.fewAreas) })
        case .monthlyReportFewAreas:
            return AnyView(MonthlyReportScreen().environment(\.areaChoices, Self.fewAreas))
        case .onboardingGoalAreas:
            return AnyView(NavigationStack { OnboardingScreen(startingAt: .goal) })
        case .onboardingGoalNoWorkouts:
            return AnyView(NavigationStack {
                OnboardingScreen(startingAt: .goal, areas: AreaChoices(hidden: [.workouts, .bodyWeight]))
            })
        case .onboardingSummaryMealsOnly:
            return AnyView(NavigationStack {
                OnboardingScreen(startingAt: .summary, areas: AreaChoices(hidden: [.workouts, .sleep]))
            })
        case .onboardingRemindersSleepOnly:
            return AnyView(NavigationStack {
                OnboardingScreen(startingAt: .reminders, areas: AreaChoices(hidden: [.workouts, .meals]))
            })
        case .planRevealMealsOnly:
            return AnyView(PlanRevealSheet().environment(\.areaChoices, AreaChoices(hidden: [.workouts, .sleep])))
        case .dashboardFasting: return AnyView(DashboardScreen().environment(\.proFeatures, .allOn))
        case .fastingCard: return AnyView(FastingCard().environment(\.proFeatures, .allOn))
        case .fastingScreen: return AnyView(FastingScreen())
        case .settingsFasting: return AnyView(SettingsScreen().environment(\.proFeatures, .allOn))
        case .analyticsMeasurements: return AnyView(AnalyticsScreen().environment(\.proFeatures, .allOn))
        case .measurementsList: return AnyView(MeasurementsScreen())
        case .measurementEditorNew: return AnyView(MeasurementEditorSheet(entry: nil))
        case .measurementEditorEdit: return AnyView(MeasurementEditorSheet(entry: h.measurements.latest))
        case .analyticsProLocked: return AnyView(AnalyticsScreen().environment(\.proFeatures, Self.lockedPro))
        case .homeEditorAllCards: return AnyView(Self.home(Self.allCardsHome))
        case .homeEditing: return AnyView(Self.home(Self.allCardsHome, editing: true))
        case .homeEditingSecondPage: return AnyView(Self.home(Self.allCardsHome, editing: true, page: 1))
        case .homeEmpty: return AnyView(Self.home(HomeLayout(pages: [HomePage(cards: [])])))
        case .homeEditingProLocked:
            return AnyView(Self.home(Self.allCardsHome, editing: true, pro: ProFeatures(enabled: [], locked: [.fasting, .customHome])))
        case .homeFewAreas:
            return AnyView(Self.home(Self.allCardsHome, editing: true).environment(\.areaChoices, Self.fewAreas))
        case .homeGallery:
            return AnyView(HomeGallerySheet(
                kinds: HomeCardKind.allCases, locked: { $0 == .fasting ? .fasting : nil }, onAdd: { _ in }))
        case .notificationsShabbat:
            let store = NotificationPreferencesStore(defaults: TestDefaults.make())
            store.save(NotificationPrefs(quietHoursEnabled: true, shabbatModeEnabled: true))
            return AnyView(NotificationSettingsScreen(
                prefsStore: store, scheduler: NotificationScheduler(center: RecordingNotificationCenter())))
        }
    }

    // MARK: - Fixture data

    /// Every card: today's Home with small pairs on page 1 and the large cards on page 2.
    private static let allCardsHome: HomeLayout = {
        var layout = HomeLayout.standard
        for kind: HomeCardKind in [.streak, .steps, .lastNightSleep, .nextWorkout, .workoutsStat, .sleepStat,
                                   .weightStat, .quickLog] {
            layout = layout.adding(kind).resizing(kind, to: .small)
        }
        layout = layout.addingPage(named: "אימונים").adding(.macroRings, toPage: 1).resizing(.macroRings, to: .large)
            .adding(.weightTrend, toPage: 1).resizing(.weightTrend, to: .large)
        return layout
    }()

    @MainActor private static func home(
        _ layout: HomeLayout, editing: Bool = false, page: Int = 0, pro: ProFeatures = .allOn
    ) -> some View {
        NavigationStack {
            DashboardScreen(previewLayout: layout, editing: editing, page: page)
        }
        .environment(\.laterFeatures, .allOn)
        .environment(\.proFeatures, pro)
    }

    /// Meals only: workouts, sleep, weight, schedule and Home insights hidden.
    private static let fewAreas = AreaChoices(hidden: [.workouts, .sleep, .bodyWeight, .schedule, .insights])

    private static let shareStats = WeeklyShareStats(
        workouts: 3, personalBests: 2, loggedDays: 6, averageKcal: 2140, weightChangeKg: -0.4)

    @MainActor private static func labelEditor(_ notice: BarcodeNotice) -> some View {
        var food = Fixture.food(id: "label", name: "", unit: "100g", kcal: 0, protein: 0, carbs: 0, fat: 0)
        food.barcode = "7290000066318"
        #if DEBUG
        return FoodEditorSheet(draft: food, notice: notice)
            .environment(\.laterFeatures, .allOn)
            .environment(\.labelTextReader, DebugLabel.Reader())
        #else
        // DebugLabel is DEBUG-only; this branch only lets `tools/test.sh release` compile.
        return FoodEditorSheet(draft: food, notice: notice)
            .environment(\.laterFeatures, .allOn)
        #endif
    }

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
