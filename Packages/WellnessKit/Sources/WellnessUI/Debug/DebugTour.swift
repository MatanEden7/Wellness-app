#if DEBUG
import SwiftUI
import WellnessModels
import WellnessStores

/// DEBUG-only: open any page or sheet straight from a launch argument
/// (`--tour <name>`), so the screenshot tour (UITests/ScreenshotTourTests) reaches
/// every screen without tapping by coordinates. Never compiled into Release.
public enum DebugTour {
    /// Pages: the route and the tab whose stack it is pushed on. `ids` supplies a
    /// real record for routes that edit one (first meal, template, session).
    public static func route(
        named name: String, mealId: String?, mealTemplateId: String?,
        workoutTemplateId: String?, sessionId: String?
    ) -> (AppRoute, AppTab)? {
        switch name {
        case "dashboard": (.dashboard, .dashboard)
        case "calendar": (.calendar, .dashboard)
        case "analytics": (.analytics, .dashboard)
        case "settings": (.settings, .dashboard)
        case "settingsProfile": (.settingsProfile, .dashboard)
        case "settingsNotifications": (.settingsNotifications, .dashboard)
        case "settingsBackup": (.settingsBackup, .dashboard)
        case "settingsLanguage": (.settingsLanguage, .dashboard)
        case "settingsAppearance": (.settingsAppearance, .dashboard)
        case "settingsAdvancedTheme": (.settingsAdvancedTheme, .dashboard)
        case "settingsAbout": (.settingsAbout, .dashboard)
        case "settingsPrivacyPolicy": (.settingsPrivacyPolicy, .dashboard)
        case "settingsAccessibilityStatement": (.settingsAccessibilityStatement, .dashboard)
        case "settingsHealth": (.settingsHealth, .dashboard)
        case "meals": (.meals, .meals)
        case "mealNew": (.mealEdit(id: nil), .meals)
        case "mealEdit": mealId.map { (.mealEdit(id: $0), .meals) }
        case "mealFoods": (.mealFoods, .meals)
        case "mealTemplates": (.mealTemplates, .meals)
        case "mealTemplateNew": (.mealTemplateEdit(id: nil), .meals)
        case "mealTemplateEdit": mealTemplateId.map { (.mealTemplateEdit(id: $0), .meals) }
        case "recipes": (.recipes, .meals)
        case "recipeNew": (.recipeEdit(id: nil), .meals)
        case "workouts": (.workouts, .workouts)
        case "workoutExercises": (.workoutExercises, .workouts)
        case "workoutTemplates": (.workoutTemplates, .workouts)
        case "workoutTemplateNew": (.workoutTemplateEdit(id: nil), .workouts)
        case "workoutTemplateEdit": workoutTemplateId.map { (.workoutTemplateEdit(id: $0), .workouts) }
        case "workoutSession": sessionId.map { (.workoutSession(id: $0), .workouts) }
        case "sleep": (.sleep, .sleep)
        default: nil
        }
    }

    public static let sheetNames = [
        "foodEditorNew", "foodSelector", "micronutrientsDay", "setEdit", "exercisePicker",
        "exerciseEditorNew", "workoutHistory", "exerciseProgressList", "eventSchedulingNew",
        "addSleepNew", "bodyWeightSheet", "barcodeScanner", "labelScan", "foodSearchOnline",
    ]
}

/// A sheet by name, built the way its presenter builds it.
public struct DebugTourSheet: View {
    let name: String
    public init(name: String) { self.name = name }

    public var body: some View {
        // Presenters wrap these sheets in a NavigationStack (title, Cancel / Save).
        NavigationStack { content }
    }

    @ViewBuilder private var content: some View {
        switch name {
        case "foodEditorNew": FoodEditorSheet(food: nil)
        case "foodSelector": FoodSelectorSheet(onSelect: { _ in })
        case "micronutrientsDay": MicronutrientsDayHost()
        case "setEdit":
            SetEditSheet(entry: SetEntry(id: "tour", sessionId: "tour", exerciseId: "tour", orderIndex: 0, reps: 8, weight: 60),
                         unit: "kg", onSave: { _ in }, onDelete: { _ in })
        case "exercisePicker": ExercisePickerSheet(onAdd: { _ in })
        case "exerciseEditorNew": ExerciseEditorSheet(exercise: nil)
        case "workoutHistory": WorkoutHistoryScreen()
        case "exerciseProgressList": ExerciseProgressListScreen()
        case "eventSchedulingNew": EventSchedulingSheet(event: nil, date: Date())
        case "addSleepNew": AddSleepSheet()
        case "bodyWeightSheet": BodyWeightSheet()
        case "barcodeScanner": BarcodeScannerSheet(onScan: { _ in })
        // L10: a search with few local matches, sent online (the app uses the DEBUG fake under --tour).
        case "foodSearchOnline":
            FoodSelectorSheet(onSelect: { _ in }, initialSearch: "חומוס", startsOnlineSearch: true)
        // Q5 with its flag on: a not-found barcode, then the sample label read.
        case "labelScan":
            FoodEditorSheet(
                draft: FoodItem(id: "tour-label", name: "", unit: FoodServingUnit.per100g.rawValue,
                                kcalPerUnit: 0, proteinPerUnit: 0, carbsPerUnit: 0, fatPerUnit: 0,
                                barcode: "7290000066318"),
                notice: .notFound, autoReadLabel: DebugLabel.sampleImage())
                .environment(\.laterFeatures, .allOn)
                .environment(\.labelTextReader, DebugLabel.Reader())
        default: Text(verbatim: "Unknown tour sheet \(name)")
        }
    }
}

private struct MicronutrientsDayHost: View {
    @Environment(MealFeatureStore.self) private var meals
    var body: some View {
        MicronutrientsScreen(meals: meals.todayMeals, isWeek: false)
    }
}
#endif
