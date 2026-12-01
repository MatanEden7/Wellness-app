import Testing
import Foundation
import WellnessTestSupport
@testable import WellnessServices

// WID-4 / INT-1

@Suite("Deep links")
struct DeepLinkTests {
    @Test func everyLinkRoundTripsThroughItsURL() {
        for link in [WellnessDeepLink.dashboard, .meals, .newMeal, .workouts, .sleep, .calendar, .analytics] {
            #expect(WellnessDeepLink(url: link.url) == link)
        }
    }

    /// The widgets build these URLs; the strings are the contract with the app's parser.
    @Test("each link has the URL the widgets build", arguments: [
        (WellnessDeepLink.dashboard, "wellness://tab/dashboard"),
        (.meals, "wellness://tab/meals"),
        (.newMeal, "wellness://meals/new"),
        (.workouts, "wellness://tab/workouts"),
        (.sleep, "wellness://tab/sleep"),
        (.calendar, "wellness://calendar"),
        (.analytics, "wellness://analytics"),
    ])
    func urlStrings(link: WellnessDeepLink, expected: String) {
        #expect(link.url.absoluteString == expected)
    }

    @Test func unknownOrForeignURLsAreIgnored() {
        #expect(WellnessDeepLink(url: URL(string: "https://example.com/tab/meals")!) == nil)
        #expect(WellnessDeepLink(url: URL(string: "wellness://tab/unknown")!) == nil)
        #expect(WellnessDeepLink(url: URL(string: "wellness://")!) == nil)
        #expect(WellnessDeepLink(url: URL(string: "WELLNESS://TAB/Meals")!) == .meals)
    }

    @Test func pendingLinkIsTakenOnce() {
        let suite = "test.pending.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        let store = PendingDeepLinkStore(suiteName: suite)
        #expect(store.take() == nil)
        store.set(.sleep)
        #expect(store.take() == .sleep)
        #expect(store.take() == nil)
    }

    @Test("a newer pending link replaces the older one")
    func pendingLinkIsOverwritten() {
        let suite = "test.pending.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        let store = PendingDeepLinkStore(suiteName: suite)
        store.set(.sleep)
        store.set(.calendar)
        #expect(store.take() == .calendar)
        #expect(store.take() == nil)
    }
}

@Suite("RefreshSchedule")
struct RefreshScheduleTests {
    @Test("the earliest refresh is twelve hours after the given time", arguments: [
        at(2026, 3, 10, 8), at(2026, 3, 10, 23, 30),
    ])
    func earliestBeginDate(now: Date) {
        #expect(RefreshSchedule.earliestBeginDate(after: now) == now.addingTimeInterval(12 * 3600))
    }

    @Test("it crosses midnight into the next day")
    func crossesMidnight() {
        #expect(RefreshSchedule.earliestBeginDate(after: at(2026, 3, 10, 23, 30)) == at(2026, 3, 11, 11, 30))
    }

    @Test("the minimum interval is twelve hours")
    func interval() {
        #expect(RefreshSchedule.minimumInterval == 43_200)
    }
}
