import Testing
import Foundation
@testable import WellnessUI
import WellnessServices

/// L14: a tab, link or notification into a hidden area opens Home — no dead end.
@Suite("Area routing")
struct AreaRoutingTests {
    @Test @MainActor func linksIntoAHiddenAreaOpenHome() {
        let r = AppRouter()
        r.areas = AreaChoices(hidden: [.meals, .schedule])
        r.open(.meals)
        #expect(r.selectedTab == .dashboard && r.mealsPath.isEmpty)
        r.open(.newMeal)
        #expect(r.selectedTab == .dashboard && r.mealsPath.isEmpty)
        r.open(.calendar)
        #expect(r.selectedTab == .dashboard && r.dashboardPath.isEmpty)
        r.open(.analytics)
        #expect(r.dashboardPath == [.analytics])
        r.open(.workouts)
        #expect(r.selectedTab == .workouts)
    }

    @Test @MainActor func notificationTapsIntoAHiddenTabOpenHome() {
        let r = AppRouter()
        r.areas = AreaChoices(hidden: [.workouts])
        r.select(.workouts)
        #expect(r.selectedTab == .dashboard)
        r.navigate(to: .workoutSession(id: "s1"), in: .workouts)
        #expect(r.selectedTab == .dashboard && r.workoutsPath.isEmpty)
        r.select(.sleep)
        #expect(r.selectedTab == .sleep)
    }

    @Test @MainActor func hidingTheOpenTabMovesToHome() {
        let r = AppRouter()
        r.select(.sleep)
        r.areas = AreaChoices(hidden: [.sleep])
        #expect(r.selectedTab == .dashboard)
    }

    @Test func routesAndTabsNameTheirArea() {
        #expect(AppRoute.mealTemplates.area == .meals)
        #expect(AppRoute.workoutExercises.area == .workouts)
        #expect(AppRoute.calendar.area == .schedule)
        #expect(AppRoute.analytics.area == nil)
        let c = AreaChoices(hidden: [.workouts])
        #expect(c.shownTabs == [.dashboard, .meals, .sleep])
        #expect(AreaChoices.allOn.shownTabs == AppTab.allCases)
    }
}
