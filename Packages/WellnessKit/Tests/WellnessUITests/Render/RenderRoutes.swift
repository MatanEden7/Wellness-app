#if canImport(AppKit)
import Foundation
import Testing
@testable import WellnessUI

/// Every `AppRoute` the render suite hosts, and the ones it cannot.
///
/// Adding a case to `AppRoute` stops this file compiling (see `acknowledgeEveryRoute`)
/// until the case is handled here, and the new route must then be listed in `all`.
enum RenderRoutes {
    /// Each case at least once. The editor routes appear with `nil` (new) and with an id
    /// that exists in `RenderDataset.populated`; under the empty dataset the same ids are
    /// unknown, which exercises the "row not found" path.
    // `AppRoute` is not `Sendable`; these tables are immutable.
    nonisolated(unsafe) static let all: [AppRoute] = [
        .dashboard,
        .meals,
        .mealEdit(id: nil),
        .mealEdit(id: RenderDataset.mealId),
        .mealFoods,
        .mealTemplates,
        .mealTemplateEdit(id: nil),
        .mealTemplateEdit(id: RenderDataset.mealTemplateId),
        .recipes,
        .recipeEdit(id: nil),
        .recipeEdit(id: RenderDataset.recipeId),
        .workouts,
        .workoutExercises,
        .workoutSession(id: RenderDataset.openSessionId),
        .workoutSession(id: RenderDataset.finishedSessionId),
        .workoutTemplates,
        .workoutTemplateEdit(id: nil),
        .workoutTemplateEdit(id: RenderDataset.workoutTemplateId),
        .sleep,
        .calendar,
        .analytics,
        .settings,
        .settingsProfile,
        .settingsNotifications,
        .settingsBackup,
        .settingsLanguage,
        .settingsAppearance,
        .settingsAdvancedTheme,
        .settingsAbout, .settingsPrivacyPolicy, .settingsAccessibilityStatement, .settingsHealth,
        .onboarding,
    ]

    /// Routes that cannot be hosted in a test process, with the reason. A route goes here
    /// only after it was seen failing, never on a guess; a new entry is a visible decision
    /// (`ScreenRenderTests` pins this table).
    nonisolated(unsafe) static let unhostable: [AppRoute: String] = [:]

    /// Routes that trap or throw while rendering with valid data: real bugs, skipped here
    /// so the rest of the suite runs, and reported rather than fixed by the test change.
    nonisolated(unsafe) static let knownCrashes: [AppRoute: String] = [:]

    static var hosted: [AppRoute] {
        all.filter { unhostable[$0] == nil && knownCrashes[$0] == nil }
    }

    /// One test case per hosted route × language × dataset, so a failure names all three.
    static var cases: [RouteCase] {
        hosted.flatMap { route in
            RenderLanguage.allCases.flatMap { language in
                RenderDatasetKind.allCases.map { RouteCase(route: route, language: language, dataset: $0) }
            }
        }
    }

    /// Compile-time guard: an exhaustive `switch` with no `default`. A new `AppRoute` case
    /// is a compile error here until it is acknowledged, which is the prompt to add it to
    /// `all` (and to `unhostable` if it cannot be hosted).
    static func acknowledgeEveryRoute(_ route: AppRoute) {
        switch route {
        case .dashboard, .meals, .mealEdit, .mealFoods, .mealTemplates, .mealTemplateEdit, .recipes, .recipeEdit,
             .workouts, .workoutExercises, .workoutSession, .workoutTemplates, .workoutTemplateEdit,
             .sleep, .calendar, .analytics,
             .settings, .settingsProfile, .settingsNotifications, .settingsBackup, .settingsLanguage,
             .settingsAppearance, .settingsAdvancedTheme, .settingsAbout, .settingsPrivacyPolicy, .settingsAccessibilityStatement, .settingsHealth,
             .onboarding:
            break
        }
    }
}

struct RouteCase: @unchecked Sendable, CustomTestStringConvertible {
    let route: AppRoute
    let language: RenderLanguage
    let dataset: RenderDatasetKind
    var testDescription: String { "\(route) · \(language.testDescription) · \(dataset.testDescription)" }
}
#endif
