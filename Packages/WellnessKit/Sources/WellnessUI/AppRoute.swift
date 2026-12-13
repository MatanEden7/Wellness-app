import SwiftUI
import Observation
import WellnessModels
import WellnessServices

public enum AppRoute: Hashable {
    case dashboard
    case meals
    case mealEdit(id: String?)
    case mealFoods
    case mealTemplates
    case mealTemplateEdit(id: String?)
    case recipes
    case recipeEdit(id: String?)
    case workouts
    case workoutExercises
    case workoutSession(id: String)
    case workoutTemplates
    case workoutTemplateEdit(id: String?)
    case sleep
    case calendar
    case analytics
    case settings
    case settingsProfile
    case settingsNotifications
    case settingsBackup
    case settingsLanguage
    case settingsAppearance
    case settingsAdvancedTheme
    case settingsAbout
    case settingsPrivacyPolicy
    case settingsAccessibilityStatement
    case settingsHealth
    case onboarding
}

public enum AppTab: String, CaseIterable, Identifiable {
    case dashboard, meals, workouts, sleep

    public var id: String { rawValue }

    public var titleKey: LocalizedStringKey {
        switch self {
        case .dashboard: "dashboardTab"
        case .meals: "mealsTab"
        case .workouts: "workoutsTab"
        case .sleep: "sleepTab"
        }
    }

    public var icon: String {
        switch self {
        case .dashboard: "square.grid.2x2"
        case .meals: "fork.knife"
        case .workouts: "dumbbell"
        case .sleep: "moon.zzz"
        }
    }
}

// MARK: - Router

/// Owns the selected tab and each tab's navigation path, so anything outside a
/// view (a tapped notification, a notification action) can move the user to the
/// right place instead of the paths living in per-view `@State` nobody else can
/// reach (NTF-4).
@MainActor @Observable
public final class AppRouter {
    public var selectedTab: AppTab = .dashboard
    public var dashboardPath: [AppRoute] = []
    public var mealsPath: [AppRoute] = []
    public var workoutsPath: [AppRoute] = []
    public var sleepPath: [AppRoute] = []

    public init() {}

    public func navigate(to route: AppRoute, in tab: AppTab) {
        selectedTab = tab
        switch tab {
        case .dashboard: dashboardPath.append(route)
        case .meals: mealsPath.append(route)
        case .workouts: workoutsPath.append(route)
        case .sleep: sleepPath.append(route)
        }
    }

    public func select(_ tab: AppTab) {
        selectedTab = tab
    }

    public func popToRoot(tab: AppTab) {
        switch tab {
        case .dashboard: dashboardPath.removeAll()
        case .meals: mealsPath.removeAll()
        case .workouts: workoutsPath.removeAll()
        case .sleep: sleepPath.removeAll()
        }
    }

    // MARK: - Deep links (widgets, App Intents)

    /// Moves to `link`. Starts from the tab's root so the same link opened twice
    /// doesn't stack duplicate screens.
    public func open(_ link: WellnessDeepLink) {
        switch link {
        case .dashboard: popToRoot(tab: .dashboard); select(.dashboard)
        case .meals: popToRoot(tab: .meals); select(.meals)
        case .workouts: popToRoot(tab: .workouts); select(.workouts)
        case .sleep: popToRoot(tab: .sleep); select(.sleep)
        case .newMeal:
            popToRoot(tab: .meals)
            navigate(to: .mealEdit(id: nil), in: .meals)
        case .calendar:
            popToRoot(tab: .dashboard)
            navigate(to: .calendar, in: .dashboard)
        case .analytics:
            popToRoot(tab: .dashboard)
            navigate(to: .analytics, in: .dashboard)
        }
    }

    /// Handles a `wellness://` URL; returns false for anything else.
    @discardableResult
    public func open(url: URL) -> Bool {
        guard let link = WellnessDeepLink(url: url) else { return false }
        open(link)
        return true
    }

    /// Opens whatever an App Intent left for the app (INT-1).
    @discardableResult
    public func openPendingLink(from store: PendingDeepLinkStore = PendingDeepLinkStore()) -> Bool {
        guard let link = store.take() else { return false }
        open(link)
        return true
    }
}
