import Foundation
import SwiftUI
import Testing
@testable import WellnessUI
@testable import WellnessModels

// `AllRoutesProduceView` ("All AppRoute cases produce a view") was a literal array with
// `count >= 20`: it never produced a view. It is superseded by
// `ScreenRenderTests.routeRenders`, which hosts every route.
@Suite("Navigation routing")
struct NavigationRoutingTests {

    /// The catalog key behind a `LocalizedStringKey` (the type keeps it in a private field).
    private func catalogKey(of key: LocalizedStringKey) -> String? {
        Mirror(reflecting: key).children.first { $0.label == "key" }?.value as? String
    }

    @Test("All AppTab cases have a title key", arguments: AppTab.allCases.map(\.rawValue))
    func allTabsHaveTitleKey(rawTab: String) throws {
        let tab = try #require(AppTab(rawValue: rawTab))
        let key = try #require(catalogKey(of: tab.titleKey), "\(tab) has no readable title key")
        let entry = try #require(try SourceAudit.catalogStrings()[key], "\(tab): title key \"\(key)\" is not in the catalog")
        for language in ["en", "he"] {
            let texts = SourceAudit.localization(entry, language).map(SourceAudit.texts(of:)) ?? []
            #expect(texts.contains { !$0.trimmingCharacters(in: .whitespaces).isEmpty }, "\(tab): \"\(key)\" has no \(language) text")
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

    @Test("AppTab icons are SF Symbol names", arguments: AppTab.allCases.map(\.rawValue))
    func tabIconsAreSFSymbols(rawTab: String) throws {
        let tab = try #require(AppTab(rawValue: rawTab))
        #expect(!tab.icon.isEmpty, "Tab \(tab) should have an icon")
        #expect(!tab.icon.contains(" "), "Tab icon should be a valid SF Symbol name")
    }
}
