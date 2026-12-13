import Foundation
import SwiftData
import WellnessModels
import WellnessPersistence
import WellnessServices
import UserNotifications

/// Launch-argument hooks so UI tests can put the app in a known state.
///
/// E2E tests that depend on whatever the simulator happened to contain are the
/// flaky kind. Every test declares the state it needs and gets exactly that.
///
/// Compiled into DEBUG builds only — none of this ships.
#if DEBUG
enum UITestSupport {

    enum Argument {
        static let uiTesting   = "--ui-testing"
        /// Wipe everything: no profile, no data, no chosen start path.
        static let resetState  = "--reset-state"
        /// Seed the demo dataset, so the app opens on a populated shell.
        /// Slow — it writes months of history one row at a time. Fine for
        /// manual use, wrong for a test.
        static let demoSeed    = "--demo-seed"
        /// A profile plus a handful of records: enough for the app to open on
        /// the populated shell, fast and deterministic enough for E2E.
        static let seedMinimal = "--seed-minimal"
    }

    static var isUITesting: Bool {
        ProcessInfo.processInfo.arguments.contains(Argument.uiTesting)
    }

    static var shouldResetState: Bool {
        ProcessInfo.processInfo.arguments.contains(Argument.resetState)
    }

    static var shouldDemoSeed: Bool {
        ProcessInfo.processInfo.arguments.contains(Argument.demoSeed)
    }

    /// `--demo-days <n>` with `--demo-seed`: how many days of history (default
    /// `DemoSeedService.historyDays`). `--demo-days 365` seeds a year for load testing.
    static var demoDays: Int? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "--demo-days"), args.indices.contains(i + 1),
              let n = Int(args[i + 1]), n > 0 else { return nil }
        return n
    }

    /// `--tour <name>`: open that page or sheet once loaded (DebugTour).
    static var tourName: String? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "--tour"), args.indices.contains(i + 1) else { return nil }
        return args[i + 1]
    }

    /// `--all-features`: every feature built ahead switched on — all Pro features
    /// unlocked and the free ones (water, label photo) shown — for manual testing.
    /// DEBUG only; the shipped flags in `ReleaseScope` stay as they are. Sticks across
    /// relaunches through the `debugAllFeatures` default
    /// (`xcrun simctl spawn <device> defaults write <bundle> debugAllFeatures -bool YES`).
    static var allFeatures: Bool {
        ProcessInfo.processInfo.arguments.contains("--all-features")
            || UserDefaults.standard.bool(forKey: "debugAllFeatures")
    }

    static var shouldSeedMinimal: Bool {
        ProcessInfo.processInfo.arguments.contains(Argument.seedMinimal)
    }


    /// Runs before any store is opened, so a test starts from a clean slate.
    static func applyPreLaunchState(defaults: UserDefaults = .standard) {
        guard isUITesting else { return }

        if shouldResetState {
            // Only the keys the app owns — wiping the whole domain would take
            // simulator-level settings with it.
            for key in ["content_language", "calorie_goal",
                        "protein_goal", "carbs_goal", "fat_goal",
                        "schedule_preferences", "did_generate_schedule",
                        "did_generate_templates", "global_timeframe_mode",
                        SetupFlags.versionKey, SetupFlags.wantsScheduleKey,
                        "calorie_goal_override", "protein_goal_override",
                        "carbs_goal_override", "fat_goal_override"] {
                defaults.removeObject(forKey: key)
            }
        }

        // Deliberately NOT disabling animations: SwiftUI sheet presentation
        // goes through the animation path, and turning it off globally stops
        // `.sheet` from presenting at all. XCUITest waits for the UI to settle
        // on its own, so there is nothing to gain here and a whole surface to
        // lose.
    }

    /// Runs once the container exists. Clears persisted data for a reset run,
    /// then applies a minimal seed if one was asked for.
    static func applyPostLaunchState(container: ModelContainer) async {
        guard isUITesting else { return }
        let store = SwiftDataStore(modelContainer: container)

        if shouldResetState {
            // Reminders for wiped events must not keep firing (NTF-7).
            UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
            try? await store.deleteAllData()
        }

        guard shouldSeedMinimal else { return }
        await seedMinimal(into: store)
    }

    /// The smallest dataset that makes the app behave as "populated": a profile
    /// (which is what sends RootView to the app shell), a food, and a logged
    /// meal referencing it.
    private static func seedMinimal(into store: SwiftDataStore) async {
        // A minimal seed stands in for a finished setup; without this the
        // coordinator would generate the full plan under the test.
        SetupFlags.markSetupComplete()
        let profile = UserProfile(
            sex: "male", ageYears: 30, heightCm: 180, weightKg: 80,
            goal: "maintenance", activityLevel: "moderate", trainingDaysPerWeek: 3
        )
        try? await store.saveProfile(profile)

        let food = FoodItem(
            id: "uitest-food", name: "Test Food", unit: "100g",
            kcalPerUnit: 100, proteinPerUnit: 10, carbsPerUnit: 20, fatPerUnit: 5
        )
        try? await store.insertFood(food)

        let cal = Calendar(identifier: .gregorian)
        let c = cal.dateComponents([.year, .month, .day], from: .now)
        let dateInt = c.year! * 10000 + c.month! * 100 + c.day!
        let meal = Meal(
            id: "uitest-meal", date: dateInt, name: "Test Meal",
            loggedAt: .now,
            items: [MealItem(id: "uitest-item", mealId: "uitest-meal",
                             foodId: food.id, amount: 1.5,
                             kcal: 150, protein: 15, carbs: 30, fat: 7.5)]
        )
        try? await store.insertMeal(meal)
    }
}

#endif
