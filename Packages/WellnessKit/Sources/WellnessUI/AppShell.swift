import SwiftUI
import WellnessModels

public struct AppShell: View {
    @State private var selectedTab: AppTab = .dashboard

    public init() {}

    public var body: some View {
        TabView(selection: $selectedTab) {
            Tab(value: .dashboard) {
                DashboardTab()
            } label: {
                Label(String(localized: "dashboardTab", bundle: .module), systemImage: AppTab.dashboard.icon)
            }
            Tab(value: .meals) {
                MealsTab()
            } label: {
                Label(String(localized: "mealsTab", bundle: .module), systemImage: AppTab.meals.icon)
            }
            Tab(value: .workouts) {
                WorkoutsTab()
            } label: {
                Label(String(localized: "workoutsTab", bundle: .module), systemImage: AppTab.workouts.icon)
            }
            Tab(value: .sleep) {
                SleepTab()
            } label: {
                Label(String(localized: "sleepTab", bundle: .module), systemImage: AppTab.sleep.icon)
            }
        }
        .tabViewStyle(.tabBarOnly)
    }
}

// MARK: - Tab shells

struct DashboardTab: View {
    @State private var path: [AppRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            DashboardScreen()
                .navigationTitle(Text("dashboard", bundle: .module))
                .toolbar {
                    ToolbarItem(placement: .automatic) {
                        NavigationLink(value: AppRoute.settings) {
                            Image(systemName: "gearshape")
                        }
                    }
                    ToolbarItem(placement: .automatic) {
                        NavigationLink(value: AppRoute.calendar) {
                            Image(systemName: "calendar")
                        }
                    }
                    ToolbarItem(placement: .automatic) {
                        NavigationLink(value: AppRoute.analytics) {
                            Image(systemName: "chart.bar")
                        }
                    }
                }
                .navigationDestination(for: AppRoute.self) { route in
                    routeView(route)
                }
        }
    }
}

struct MealsTab: View {
    @State private var path: [AppRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            MealsScreen()
                .navigationDestination(for: AppRoute.self) { route in
                    routeView(route)
                }
        }
    }
}

struct WorkoutsTab: View {
    @State private var path: [AppRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            WorkoutsScreen()
                .navigationDestination(for: AppRoute.self) { route in
                    routeView(route)
                }
        }
    }
}

struct SleepTab: View {
    @State private var path: [AppRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            SleepScreen()
                .navigationDestination(for: AppRoute.self) { route in
                    routeView(route)
                }
        }
    }
}

struct CalendarTab: View {
    @State private var path: [AppRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            CalendarScreen()
                .navigationDestination(for: AppRoute.self) { route in
                    routeView(route)
                }
        }
    }
}

// MARK: - Route resolution

@MainActor @ViewBuilder
func routeView(_ route: AppRoute) -> some View {
    switch route {
    case .dashboard:
        DashboardScreen()
    case .meals:
        MealsScreen()
    case .mealEdit(let id):
        MealEditorScreen(mealId: id)
    case .mealFoods:
        FoodCatalogScreen()
    case .mealTemplates:
        MealTemplatesScreen()
    case .mealTemplateEdit(let id):
        MealTemplateEditorScreen(templateId: id)
    case .workouts:
        WorkoutsScreen()
    case .workoutExercises:
        ExerciseLibraryScreen()
    case .workoutSession(let id):
        WorkoutSessionScreen(sessionId: id)
    case .workoutTemplates:
        WorkoutTemplatesScreen()
    case .workoutTemplateEdit(let id):
        WorkoutTemplateEditorScreen(templateId: id)
    case .sleep:
        SleepScreen()
    case .calendar:
        CalendarScreen()
    case .calendarSchedule:
        CalendarScreen()
    case .analytics:
        AnalyticsScreen()
    case .settings:
        SettingsScreen()
    case .settingsProfile:
        ProfileSettingsScreen()
    case .settingsNotifications:
        NotificationSettingsScreen()
    case .settingsBackup:
        BackupSettingsScreen()
    case .settingsLanguage:
        LanguageSettingsScreen()
    case .settingsAppearance:
        AppearanceSettingsScreen()
    case .settingsAbout:
        AboutScreen()
    case .onboarding:
        OnboardingScreen()
    }
}

// MARK: - Placeholder

struct PlaceholderScreen: View {
    let title: String
    let icon: String

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: icon)
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text(title)
                .font(.title2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
