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
import WellnessWidgetsUI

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
    case foodSearchOnlineUnavailable
    // Search screen: highlighted matches, no local matches (text / a typed barcode)
    case foodSearchHighlight, foodSearchNoMatches, foodSearchNoMatchesBarcode
    // Quick multi-add: selection mode, the portions step, the undo toast
    case multiAddSelecting, multiAddPortions, multiAddPortionsInvalid, mealsUndoToast
    // Repeat a past meal: the picker's entry row, the list by slot, nothing logged
    case pastMealEntry, pastMealsList, pastMealsEmpty
    // Custom foods: typed per serving, calories that don't match the macros, a near-duplicate name
    case foodEditorPerServing, foodEditorKcalMismatch, foodEditorSimilar
    // Logging speed: the amount step with "Add and keep adding", the list after two adds
    case foodAmountKeepAdding, foodPickerAfterKeepAdding
    // Label photo review: guessed and missing values marked; converted from a serving
    case labelReviewUncertain, labelReviewFromServing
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
    // build): every widget in rows of one to three and big, pages, edit mode, the gallery,
    // empty and Pro-locked Home, and every widget in each of its four layouts
    case homeEditorAllCards, homeEditing, homeEditingSecondPage, homeEmpty, homeEditingProLocked
    case homeFewAreas, homeGallery, homeWidgetLayouts, homeWidgetSettings
    // The gallery's other states (full-width cards and "On Home" badges in view; a search
    // with no match) and the "Removed · Undo" toast.
    case homeGalleryPlaced, homeGalleryEmpty, homeUndoToast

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

    /// Three foods of different units for the multi-add screens (Hebrew and English names).
    static var multiAddFoods: [FoodItem] {
        [Fixture.food(id: "ma1", name: "אורז לבן מבושל", unit: "100g", kcal: 130, protein: 3, carbs: 28, fat: 0.5),
         Fixture.food(id: "ma2", name: "Egg", unit: "piece", kcal: 70, protein: 6, carbs: 0.5, fat: 5),
         Fixture.food(id: "ma3", name: "חלב 3%", unit: "ml", kcal: 0.6, protein: 0.033, carbs: 0.048, fat: 0.03)]
    }

    /// A week of past meals for "repeat a past meal": quick-add items so the names
    /// show without a catalog; this meal's slot (dinner) first.
    @MainActor static func pastMealGroups(today: Int) -> [PastMeals.Group] {
        func meal(_ id: String, _ name: String, day: Int, hour: Int, _ items: [(String, Double)]) -> Meal {
            let date = MealFeatureStore.date(from: day)
            let logged = Calendar.wellnessGregorian.date(bySettingHour: hour, minute: 0, second: 0, of: date) ?? date
            return Fixture.meal(id: id, date: day, name: name, loggedAt: logged, items: items.enumerated().map {
                var item = Fixture.mealItem(id: "\(id)\($0.offset)", mealId: id, foodId: MealItem.quickAddFoodId,
                                            kcal: $0.element.1)
                item.quickName = $0.element.0
                return item
            })
        }
        let yesterday = MealFeatureStore.dayBefore(today)
        let earlier = MealFeatureStore.dayBefore(MealFeatureStore.dayBefore(yesterday))
        return [
            PastMeals.Group(slot: .dinner, meals: [
                meal("d1", "ארוחת ערב", day: yesterday, hour: 19, [("סלט ירקות", 120), ("חזה עוף", 280), ("אורז", 200)]),
                meal("d2", "Dinner", day: earlier, hour: 20, [("Pasta", 450)]),
            ]),
            PastMeals.Group(slot: .breakfast, meals: [
                meal("b1", "ארוחת בוקר", day: today, hour: 8, [("שקשוקה", 320), ("לחם מלא", 140)]),
            ]),
        ]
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
        case .multiAddSelecting:
            return AnyView(FoodSelectorSheet(onSelect: { _ in }, onSelectMany: { _ in },
                                             preselected: Self.multiAddFoods))
        case .multiAddPortions:
            return AnyView(FoodSelectorSheet(onSelect: { _ in }, onSelectMany: { _ in },
                                             preselected: Self.multiAddFoods, startsReviewing: true))
        case .multiAddPortionsInvalid:
            var picks = FoodMultiPick()
            for food in Self.multiAddFoods { picks.toggle(food, amount: 0) }
            return AnyView(NavigationStack {
                MultiAddReviewView(picks: .constant(picks), onBack: {}, onAdd: {})
            })
        case .foodEditorPerServing:
            // A 30 g serving: 150 kcal, 3 g protein, 20 g carbs, 6.5 g fat (agrees with the macros).
            let food = Fixture.food(id: "new", name: "חטיף גרנולה", unit: "100g", kcal: 150, protein: 3, carbs: 20, fat: 6.5)
            return AnyView(NavigationStack { FoodEditorSheet(draft: food, notice: nil, servingGrams: 30) })
        case .foodEditorKcalMismatch:
            let food = Fixture.food(id: "new", name: "עוגיות שיבולת שועל", unit: "100g", kcal: 950, protein: 7, carbs: 65, fat: 20)
            return AnyView(NavigationStack { FoodEditorSheet(draft: food, notice: nil) })
        case .foodEditorSimilar:
            // The dataset's chicken breast, in the render language: shown as already saved.
            let saved = h.meals.food(byId: "render-food-2")?.name ?? "חזה עוף"
            let food = Fixture.food(id: "new", name: saved, unit: "100g", kcal: 0, protein: 0, carbs: 0, fat: 0)
            return AnyView(NavigationStack { FoodEditorSheet(draft: food, notice: nil, onSaved: { _ in }) })
        case .labelReviewUncertain:
            let reading = NutritionLabelReading(kcal: 405, protein: 12.5, carbs: nil, fat: 17, uncertain: [.kcal, .protein])
            return AnyView(NavigationStack { LabelReviewView(reading: reading, onUse: { _ in }, onCancel: {}) })
        case .labelReviewFromServing:
            let reading = NutritionLabelReading(kcal: 400, protein: 10, carbs: 60, fat: 13,
                                                servingGrams: 50, fromServing: true)
            return AnyView(NavigationStack { LabelReviewView(reading: reading, onUse: { _ in }, onCancel: {}) })
        case .foodAmountKeepAdding:
            return AnyView(FoodSelectorSheet(onSelect: { _ in }, openFood: Self.multiAddFoods[0], openAmount: 150))
        case .foodPickerAfterKeepAdding:
            return AnyView(FoodSelectorSheet(onSelect: { _ in }, allowsQuickAdd: true, addedCount: 2))
        case .pastMealEntry:
            return AnyView(FoodSelectorSheet(onSelect: { _ in }, onRepeatMeal: { _ in }, targetMealId: "m1"))
        case .pastMealsList:
            return AnyView(NavigationStack {
                PastMealsView(targetMealId: "m1", groups: Self.pastMealGroups(today: h.meals.today),
                              onBack: {}, onRepeat: { _ in })
            })
        case .pastMealsEmpty:
            return AnyView(NavigationStack {
                PastMealsView(targetMealId: nil, groups: [], onBack: {}, onRepeat: { _ in })
            })
        case .mealsUndoToast:
            return AnyView(VStack { Spacer(); MealsUndoToast(count: 3, onUndo: {}) })
        case .foodSearchHighlight:
            return AnyView(FoodSelectorSheet(onSelect: { _ in }, initialSearch: "עוף"))
        case .foodSearchNoMatches:
            return AnyView(FoodSelectorSheet(onSelect: { _ in }, initialSearch: "שקשוקה של סבתא רחל"))
        case .foodSearchNoMatchesBarcode:
            return AnyView(FoodSelectorSheet(onSelect: { _ in }, initialSearch: "7290000066318"))
        case .foodSearchOnlineUnavailable:
            h.onlineFoodSearch.unavailable = true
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
        case .homeEmpty: return AnyView(Self.home(HomeLayout(pages: [HomePage(rows: [])])))
        case .homeEditingProLocked:
            return AnyView(Self.home(Self.allCardsHome, editing: true, pro: ProFeatures(enabled: [], locked: [.fasting, .customHome])))
        case .homeFewAreas:
            return AnyView(Self.home(Self.allCardsHome, editing: true).environment(\.areaChoices, Self.fewAreas))
        case .homeWidgetSettings:
            var options = HomeWidgetOptions.standard
            options.showsRemaining = true
            return AnyView(HomeWidgetSettingsSheet(kind: .calories, options: options, onChange: { _ in }) { o in
                HomeWidgetView(kind: .calories, reading: .make(.calories, HomeWidgetInputs(
                    now: Date(timeIntervalSince1970: 1_781_870_400), hasProfile: true, kcal: 1200, kcalGoal: 2000,
                    dailyKcal: [1800, 2100, 1900]), options: o), width: .full)
            })
        case .homeGalleryPlaced:
            return AnyView(HomeGallerySheet(
                kinds: [.nutrition, .calories, .water, .protein], placed: [.nutrition, .calories, .water, .protein],
                locked: { _ in nil }, onAdd: { _ in }) { kind in
                    HomeWidgetView(kind: kind, reading: HomeWidgetReading.make(kind, Self.widgetInputs), width: .half)
                })
        case .homeGalleryEmpty:
            return AnyView(HomeGallerySheet(kinds: [], locked: { _ in nil }, onAdd: { _ in }) { _ in EmptyView() })
        case .homeUndoToast:
            return AnyView(HomeUndoToast(title: HomeCardCopy.title(.water), onUndo: {}).padding())
        case .homeGallery:
            return AnyView(HomeGallerySheet(
                kinds: HomeCardKind.allCases.filter { !$0.isCombined }, placed: [.calories, .water],
                locked: { $0 == .fasting ? .fasting : nil },
                onAdd: { _ in }) { kind in
                    HomeWidgetView(kind: kind, reading: HomeWidgetReading.make(kind, Self.widgetInputs), width: .half)
                })
        case .homeWidgetLayouts:
            return AnyView(ScrollView {
                VStack(spacing: 12) {
                    ForEach(HomeCardKind.allCases.filter { !$0.isCombined }, id: \.self) { kind in
                        let reading = HomeWidgetReading.make(kind, Self.widgetInputs)
                        HStack(alignment: .top, spacing: 12) {
                            HomeWidgetView(kind: kind, reading: reading, width: .third)
                            HomeWidgetView(kind: kind, reading: reading, width: .third)
                            HomeWidgetView(kind: kind, reading: .empty(.noData), width: .third)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        HStack(alignment: .top, spacing: 12) {
                            HomeWidgetView(kind: kind, reading: reading, width: .half)
                            HomeWidgetView(kind: kind, reading: reading, width: .half)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        HomeWidgetView(kind: kind, reading: reading, width: .full)
                        HomeWidgetView(kind: kind, reading: reading, width: .full, big: true)
                    }
                }
                .padding()
            })
        case .notificationsShabbat:
            let store = NotificationPreferencesStore(defaults: TestDefaults.make())
            store.save(NotificationPrefs(quietHoursEnabled: true, shabbatModeEnabled: true))
            return AnyView(NotificationSettingsScreen(
                prefsStore: store, scheduler: NotificationScheduler(center: RecordingNotificationCenter())))
        }
    }

    // MARK: - Fixture data

    /// Every widget: the default Home, then rows of two and three, and big widgets on
    /// page 2.
    private static let allCardsHome = HomeLayout(pages: [
        HomePage(rows: HomeLayout.standard.pages[0].rows + [
            HomeRow(kinds: [.streak, .nextWorkout]),
            HomeRow(kinds: [.quickLog]),
        ]),
        HomePage(name: "אימונים", rows: [
            HomeRow([HomeCard(.weightTrend, big: true)]),
            HomeRow([HomeCard(.lastNightSleep, big: true)]),
        ]),
    ])

    /// Numbers for every widget (a fixed moment, no wall clock).
    private static let widgetInputs: HomeWidgetInputs = {
        let now = Date(timeIntervalSince1970: 1_781_870_400)
        return HomeWidgetInputs(
            now: now, hasProfile: true, kcal: 1240, protein: 82, carbs: 151, fat: 38,
            kcalGoal: 2100, proteinGoal: 130, carbsGoal: 230, fatGoal: 65,
            dailyKcal: [1850, 2240, 1990, 2050, 1720, 2130, 1240], dailyProtein: [110, 125, 98, 132, 101, 120, 82],
            dailyCarbs: [210, 240, 190, 220, 170, 230, 151], dailyFat: [60, 72, 55, 64, 50, 66, 38],
            waterGlasses: 5, waterGoal: 8, dailyWater: [6, 8, 7, 8, 5, 7, 5],
            nextWorkout: WidgetEvent(id: "w|2026-06-19", title: "רגליים וגב", type: "workout",
                                     scheduledAt: now.addingTimeInterval(5 * 3600)),
            todayDone: 2, todayPlanned: 1,
            fastStartedAt: now.addingTimeInterval(-(13 * 3600 + 42 * 60)), fastTargetMinutes: 16 * 60,
            sessions: 1, dailySessions: [1, 0, 1, 1, 0, 1, 1], streak: 4,
            sleepHours: 7.4, dailySleep: [6.8, 7.2, 7.9, 6.5, 7.1, 8.2, 7.4], sleepGoalHours: 8,
            lastNightStart: now.addingTimeInterval(-14 * 3600), lastNightEnd: now.addingTimeInterval(-6.5 * 3600),
            weightKg: 78.4, weightSeries: [79.6, 79.3, 79.4, 79.0, 78.8, 78.6, 78.4],
            healthConnected: true, steps: 6342, activeKcal: 412, heartRate: 64,
            insight: "ישנתם בממוצע 40 דקות יותר בשבוע שעבר")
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
