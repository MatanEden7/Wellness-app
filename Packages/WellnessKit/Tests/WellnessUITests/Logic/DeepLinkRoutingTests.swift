import Testing
import Foundation
@testable import WellnessUI
import WellnessServices

// Widget taps (wellness:// URLs) and App Intents (a pending link) both land on the
// shared AppRouter (WID-4 / INT-1).
@Suite("Deep link routing")
struct DeepLinkRoutingTests {
    @Test @MainActor func tabLinksSelectTheTabAtItsRoot() {
        let r = AppRouter()
        r.navigate(to: .mealFoods, in: .meals)
        #expect(r.open(url: URL(string: "wellness://tab/meals")!))
        #expect(r.selectedTab == .meals && r.mealsPath.isEmpty)
        #expect(r.open(url: URL(string: "wellness://tab/workouts")!))
        #expect(r.selectedTab == .workouts)
        #expect(r.open(url: URL(string: "wellness://tab/sleep")!))
        #expect(r.selectedTab == .sleep)
    }

    @Test @MainActor func newMealOpensTheEditorOnTheMealsTab() {
        let r = AppRouter()
        r.open(.newMeal)
        r.open(.newMeal)                                              // twice must not stack
        #expect(r.selectedTab == .meals && r.mealsPath == [.mealEdit(id: nil)])
    }

    @Test @MainActor func calendarAndAnalyticsPushOnTheDashboard() {
        let r = AppRouter()
        r.open(.calendar)
        #expect(r.selectedTab == .dashboard && r.dashboardPath == [.calendar])
        r.open(.analytics)
        #expect(r.dashboardPath == [.analytics])
    }

    @Test @MainActor func weighInOpensAnalyticsAndAsksForTheSheet() {
        let r = AppRouter()
        #expect(r.open(url: URL(string: "wellness://weight/new")!))
        #expect(r.selectedTab == .dashboard && r.dashboardPath == [.analytics])
        #expect(r.weighInRequested)
    }

    @Test @MainActor func weighInWithWeightHiddenStaysHome() {
        let r = AppRouter()
        r.areas = AreaChoices(hidden: [.bodyWeight])
        r.open(.weighIn)
        #expect(r.dashboardPath.isEmpty && !r.weighInRequested)
    }

    @Test @MainActor func foreignURLsAreRejected() {
        let r = AppRouter()
        #expect(!r.open(url: URL(string: "https://example.com")!))
        #expect(r.selectedTab == .dashboard)
    }

    @Test @MainActor func pendingLinkFromAnIntentIsOpenedOnce() {
        let suite = "test.route.\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let store = PendingDeepLinkStore(suiteName: suite)
        let r = AppRouter()
        #expect(!r.openPendingLink(from: store))
        store.set(.sleep)
        #expect(r.openPendingLink(from: store))
        #expect(r.selectedTab == .sleep)
        #expect(!r.openPendingLink(from: store))
    }
}

// I-2: each insight opens the one place the user can act on it.
@Suite("Insight destinations")
struct InsightDestinationTests {
    @Test func everyKindHasTheAgreedPlace() {
        #expect(InsightDestination(.proteinShortfall) == .link(.newMeal))
        #expect(InsightDestination(.calorieDrift) == .link(.meals))
        #expect(InsightDestination(.sleepDebt) == .link(.sleep))
        #expect(InsightDestination(.plateau) == .route(.workoutTemplates, .workouts))
        #expect(InsightDestination(.neglectedMuscle) == .route(.workoutTemplates, .workouts))
        #expect(InsightDestination(.volumeDrop) == .link(.workouts))
        #expect(InsightDestination(.personalBest) == .link(.analytics))
        #expect(InsightDestination(.consistencyWin) == .link(.analytics))
    }

    @Test @MainActor func proteinShortfallOpensTheMealEditor() {
        let r = AppRouter()
        r.open(InsightDestination(.proteinShortfall))
        #expect(r.selectedTab == .meals && r.mealsPath == [.mealEdit(id: nil)])
    }

    @Test @MainActor func plateauOpensTemplatesWithoutStacking() {
        let r = AppRouter()
        r.navigate(to: .workoutExercises, in: .workouts)
        r.open(InsightDestination(.plateau))
        r.open(InsightDestination(.neglectedMuscle))
        #expect(r.selectedTab == .workouts && r.workoutsPath == [.workoutTemplates])
    }

    @Test @MainActor func sleepAndCaloriesSelectTheirTabs() {
        let r = AppRouter()
        r.open(InsightDestination(.sleepDebt))
        #expect(r.selectedTab == .sleep)
        r.open(InsightDestination(.calorieDrift))
        #expect(r.selectedTab == .meals && r.mealsPath.isEmpty)
    }

    @Test @MainActor func winsOpenAnalytics() {
        let r = AppRouter()
        r.open(InsightDestination(.personalBest))
        #expect(r.selectedTab == .dashboard && r.dashboardPath == [.analytics])
        #expect(InsightDestination(.consistencyWin).isAnalytics)
        #expect(!InsightDestination(.plateau).isAnalytics)
    }
}
