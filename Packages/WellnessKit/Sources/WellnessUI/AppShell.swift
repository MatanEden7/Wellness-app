import SwiftUI
import WellnessModels

public struct AppShell: View {
    @Environment(AppRouter.self) private var router
    /// Hidden areas (L14) leave the tab bar; Home always stays.
    @Environment(\.areaChoices) private var areas

    public init() {}

    public var body: some View {
        @Bindable var router = router
        TabView(selection: $router.selectedTab) {
            Tab(value: .dashboard) {
                DashboardTab()
            } label: {
                Label(String(localized: "dashboardTab", bundle: .module), systemImage: AppTab.dashboard.icon)
            }
            if areas.meals {
                Tab(value: .meals) {
                    MealsTab()
                } label: {
                    Label(String(localized: "mealsTab", bundle: .module), systemImage: AppTab.meals.icon)
                }
            }
            if areas.workouts {
                Tab(value: .workouts) {
                    WorkoutsTab()
                } label: {
                    Label(String(localized: "workoutsTab", bundle: .module), systemImage: AppTab.workouts.icon)
                }
            }
            if areas.sleep {
                Tab(value: .sleep) {
                    SleepTab()
                } label: {
                    Label(String(localized: "sleepTab", bundle: .module), systemImage: AppTab.sleep.icon)
                }
            }
        }
        .tabViewStyle(.tabBarOnly)
        .modifier(AppearanceModifier())
        // "Your plan is ready" once, after onboarding's setup (O-7).
        .modifier(PlanRevealPresenter())
        // Apple's review sheet after the 7th logged day (L9).
        .modifier(LoggedDaysRatingTrigger())
    }
}

// MARK: - Tab shells

struct DashboardTab: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.areaChoices) private var areas

    var body: some View {
        @Bindable var router = router
        return NavigationStack(path: $router.dashboardPath) {
            DashboardScreen()
                .navigationTitle(Text("dashboard", bundle: .module))
                .toolbar {
                    ToolbarItem(placement: .automatic) {
                        NavigationLink(value: AppRoute.settings) {
                            Image(systemName: "gearshape")
                                .accessibilityLabel(Text("settings", bundle: .module))
                        }
                    }
                    // The schedule hidden (L14): no calendar button.
                    if areas.schedule {
                        ToolbarItem(placement: .automatic) {
                            NavigationLink(value: AppRoute.calendar) {
                                Image(systemName: "calendar")
                                    .accessibilityLabel(Text("calendar", bundle: .module))
                            }
                        }
                    }
                    ToolbarItem(placement: .automatic) {
                        NavigationLink(value: AppRoute.analytics) {
                            Image(systemName: "chart.bar")
                                .accessibilityLabel(Text("analyticsTitle", bundle: .module))
                        }
                    }
                }
                .themedScreen()
                .navigationDestination(for: AppRoute.self) { route in
                    routeView(route).themedScreen()
                }
        }
    }
}

struct MealsTab: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        @Bindable var router = router
        return NavigationStack(path: $router.mealsPath) {
            MealsScreen()
                .themedScreen()
                .navigationDestination(for: AppRoute.self) { route in
                    routeView(route).themedScreen()
                }
        }
    }
}

struct WorkoutsTab: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        @Bindable var router = router
        return NavigationStack(path: $router.workoutsPath) {
            WorkoutsScreen()
                .themedScreen()
                .navigationDestination(for: AppRoute.self) { route in
                    routeView(route).themedScreen()
                }
        }
    }
}

struct SleepTab: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        @Bindable var router = router
        return NavigationStack(path: $router.sleepPath) {
            SleepScreen()
                .themedScreen()
                .navigationDestination(for: AppRoute.self) { route in
                    routeView(route).themedScreen()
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
    case .recipes:
        RecipesScreen()
    case .recipeEdit(let id):
        RecipeEditorScreen(recipeId: id)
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
    case .settingsAdvancedTheme:
        AdvancedThemeScreen()
    case .settingsAbout:
        AboutScreen()
    case .settingsPrivacyPolicy:
        LegalDocumentScreen(document: .privacy)
    case .settingsAccessibilityStatement:
        LegalDocumentScreen(document: .accessibility)
    case .settingsHealth:
        AppleHealthSettingsScreen()
    case .onboarding:
        OnboardingScreen()
    }
}

// MARK: - First-run setup gate

/// Progress of first-run content generation. The shell stays covered by
/// `SetupOverlay` until setup has fully succeeded (SET-1), so nobody sees an app
/// with no plan.
@MainActor @Observable
public final class SetupProgress {
    public enum Phase: Equatable { case idle, running, failed }
    public var phase: Phase = .idle
    public init() {}
}

public struct SetupOverlay: View {
    let progress: SetupProgress
    let retry: () -> Void

    public init(progress: SetupProgress, retry: @escaping () -> Void) {
        self.progress = progress
        self.retry = retry
    }

    public var body: some View {
        if progress.phase != .idle {
            VStack(spacing: 16) {
                if progress.phase == .running {
                    ProgressView()
                    Text("settingUpPlan", bundle: .module)
                        .foregroundStyle(.secondary)
                } else {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.largeTitle)
                        .foregroundStyle(.yellow)
                    Text("setupFailedTitle", bundle: .module)
                        .font(.headline)
                    Text("setupFailedMessage", bundle: .module)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button(action: retry) { Text("retry", bundle: .module) }
                        .buttonStyle(.borderedProminent)
                }
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.background)
            .accessibilityIdentifier("setup.overlay")
        }
    }
}

// MARK: - Content regeneration (injected by the app)

/// What Settings screens call when a change should rebuild generated content:
/// a profile edit (SET-5) or a content-language switch (SET-4). The app builds
/// it from the real stores; UI code never touches persistence directly.
public struct ContentRegenerator: Sendable {
    public var profileChanged: @MainActor @Sendable (UserProfile) async -> Bool
    public var switchLanguage: @MainActor @Sendable (AppLanguage) async -> Bool

    public init(
        profileChanged: @escaping @MainActor @Sendable (UserProfile) async -> Bool,
        switchLanguage: @escaping @MainActor @Sendable (AppLanguage) async -> Bool
    ) {
        self.profileChanged = profileChanged
        self.switchLanguage = switchLanguage
    }

    public static let unavailable = ContentRegenerator(
        profileChanged: { _ in false }, switchLanguage: { _ in false }
    )
}

private struct ContentRegeneratorKey: EnvironmentKey {
    static let defaultValue = ContentRegenerator.unavailable
}

public extension EnvironmentValues {
    var contentRegenerator: ContentRegenerator {
        get { self[ContentRegeneratorKey.self] }
        set { self[ContentRegeneratorKey.self] = newValue }
    }
}

private struct ProFeaturesKey: EnvironmentKey {
    static let defaultValue = ProFeatures.current
}

public extension EnvironmentValues {
    /// Which paid features this build shows (`ReleaseScope` `pro…` flags).
    var proFeatures: ProFeatures {
        get { self[ProFeaturesKey.self] }
        set { self[ProFeaturesKey.self] = newValue }
    }
}

private struct LaterFeaturesKey: EnvironmentKey {
    static let defaultValue = LaterFeatures.current
}

public extension EnvironmentValues {
    /// Which free features built ahead this build shows (`ReleaseScope` water / label flags).
    var laterFeatures: LaterFeatures {
        get { self[LaterFeaturesKey.self] }
        set { self[LaterFeaturesKey.self] = newValue }
    }
}
