import SwiftUI
import Observation
import WellnessModels

public enum AppRoute: Hashable {
    case dashboard
    case meals
    case mealEdit(id: String?)
    case mealFoods
    case mealTemplates
    case mealTemplateEdit(id: String?)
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
    case settingsAbout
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
}
