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
