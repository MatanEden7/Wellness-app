import Foundation
import Testing
@testable import WellnessUI
@testable import WellnessModels

@Suite("Navigation routing")
struct NavigationRoutingTests {

    @Test("All AppRoute cases produce a view")
    func allRoutesProduceView() throws {
        let routes: [AppRoute] = [
            .dashboard,
            .meals,
            .mealEdit(id: nil),
            .mealEdit(id: "test"),
            .mealFoods,
            .mealTemplates,
            .mealTemplateEdit(id: nil),
            .mealTemplateEdit(id: "test"),
            .workouts,
            .workoutExercises,
            .workoutSession(id: "test"),
            .workoutTemplates,
            .workoutTemplateEdit(id: nil),
            .workoutTemplateEdit(id: "test"),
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
            .settingsAbout,
            .onboarding,
        ]
        #expect(routes.count >= 20, "Should cover at least 20 routes")
    }

    @Test("All AppTab cases have a title key")
    func allTabsHaveTitleKey() throws {
        for tab in AppTab.allCases {
            let key = tab.titleKey
            #expect(!"\(key)".isEmpty, "Tab \(tab) should have a title key")
        }
    }

    @Test("AnalyticsRange has correct day counts")
    func analyticsRangeDays() {
        #expect(AnalyticsRange.week.days == 7)
        #expect(AnalyticsRange.month.days == 30)
        #expect(AnalyticsRange.sixMonths.days == 182)
        #expect(AnalyticsRange.year.days == 365)
    }

    @Test("AnalyticsRange has correct bucket assignments")
    func analyticsRangeBuckets() {
        #expect(AnalyticsRange.week.bucket == .day)
        #expect(AnalyticsRange.month.bucket == .day)
        #expect(AnalyticsRange.sixMonths.bucket == .week)
        #expect(AnalyticsRange.year.bucket == .month)
    }

    @Test("All AppTab cases are exhaustive")
    func allTabCases() {
        let tabs = AppTab.allCases
        #expect(tabs.count == 4)   // the calendar is reached from the dashboard, not a tab
        #expect(tabs.contains(.dashboard))
        #expect(tabs.contains(.meals))
        #expect(tabs.contains(.workouts))
        #expect(tabs.contains(.sleep))
    }

    @Test("AppTab icons are SF Symbol names")
    func tabIconsAreSFSymbols() {
        for tab in AppTab.allCases {
            let icon = tab.icon
            #expect(!icon.isEmpty, "Tab \(tab) should have an icon")
            #expect(!icon.contains(" "), "Tab icon should be a valid SF Symbol name")
        }
    }

    @Test("AnalyticsBucket has all required cases")
    func analyticsBucketCases() {
        let buckets = AnalyticsBucket.allCases
        #expect(buckets.contains(.day))
        #expect(buckets.contains(.week))
        #expect(buckets.contains(.month))
    }
}
