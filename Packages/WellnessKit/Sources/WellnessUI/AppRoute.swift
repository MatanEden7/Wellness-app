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

public extension AppRoute {
    /// The area a route belongs to (L14); nil for Home, Analytics, Settings and the rest.
    var area: AppArea? {
        switch self {
        case .meals, .mealEdit, .mealFoods, .mealTemplates, .mealTemplateEdit: .meals
        case .workouts, .workoutExercises, .workoutSession, .workoutTemplates, .workoutTemplateEdit: .workouts
        case .sleep: .sleep
        case .calendar: .schedule
        default: nil
        }
    }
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
    /// The areas shown (L14). A tab, link or notification into a hidden area opens
    /// Home instead — no dead end. Setting it moves off a tab that was just hidden.
    public var areas: AreaChoices = .allOn {
        didSet { if !areas.shows(selectedTab) { selectedTab = .dashboard } }
    }
    public var dashboardPath: [AppRoute] = []
    public var mealsPath: [AppRoute] = []
    public var workoutsPath: [AppRoute] = []
    public var sleepPath: [AppRoute] = []
    /// Set by the "Weigh in" link (§25 H6); Analytics opens its weigh-in sheet and
    /// clears it.
    public var weighInRequested = false

    public init() {}

    public func navigate(to route: AppRoute, in tab: AppTab) {
        guard areas.shows(tab), route.area.map(areas.shows) ?? true else {
            popToRoot(tab: .dashboard)
            selectedTab = .dashboard
            return
        }
        selectedTab = tab
        switch tab {
        case .dashboard: dashboardPath.append(route)
        case .meals: mealsPath.append(route)
        case .workouts: workoutsPath.append(route)
        case .sleep: sleepPath.append(route)
        }
    }

    public func select(_ tab: AppTab) {
        selectedTab = areas.shows(tab) ? tab : .dashboard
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
        case .meals, .workouts, .sleep:
            let tab: AppTab = link == .meals ? .meals : link == .workouts ? .workouts : .sleep
            if areas.shows(tab) { popToRoot(tab: tab) } else { popToRoot(tab: .dashboard) }
            select(tab)
        case .newMeal:
            popToRoot(tab: .meals)
            navigate(to: .mealEdit(id: nil), in: .meals)
        case .calendar:
            popToRoot(tab: .dashboard)
            navigate(to: .calendar, in: .dashboard)
        case .analytics:
            popToRoot(tab: .dashboard)
            navigate(to: .analytics, in: .dashboard)
        case .weighIn:
            popToRoot(tab: .dashboard)
            // Weight hidden (L14): Home, no dead end.
            guard areas.bodyWeight else { select(.dashboard); return }
            navigate(to: .analytics, in: .dashboard)
            weighInRequested = true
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
