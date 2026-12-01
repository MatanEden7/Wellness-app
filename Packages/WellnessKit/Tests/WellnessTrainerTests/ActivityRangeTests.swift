import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessTrainer

@Suite("ActivityRange")
struct ActivityRangeTests {
    @Test("the default period is the last week")
    func defaultRangeIsWeek() {
        #expect(ActivityRange.default == .week)
    }

    @Test("presets are trailing windows ending today, not calendar periods", arguments: dayClocks)
    func presetsAreTrailingWindows(_ clock: DayClock) {
        let label = clock.label, now = clock.now
        for (range, days) in [(ActivityRange.day, 1), (.week, 7), (.month, 30), (.year, 365)] {
            let iv = interval(range, now: now)
            let span = civilCal.dateComponents([.day], from: iv.start, to: iv.end).day ?? 0
            #expect(span == days, "\(range) spans \(span) days at \(label)")
            #expect(iv.containsHalfOpen(now), "\(range) does not contain today at \(label)")
        }
    }

    @Test("the interval is half-open: an item at exactly the end belongs to the next day (TR-8)", arguments: dayClocks)
    func intervalIsHalfOpen(_ clock: DayClock) {
        let now = clock.now
        let iv = interval(.day, now: now)
        #expect(iv.containsHalfOpen(iv.start))
        #expect(!iv.containsHalfOpen(iv.end))
        let atMidnight = ClientActivityItem(
            id: "midnight", date: iv.end, kind: .workout, title: "m", status: .completed)
        let a = ClientActivity(items: [atMidnight])
        #expect(a.filtered(to: .day, now: now, calendar: civilCal).items.isEmpty)
    }

    @Test("a day range covers today only", arguments: dayClocks)
    func dayRangeIsToday(_ clock: DayClock) {
        let label = clock.label, now = clock.now
        let a = ClientActivity(items: [
            ranged(.completed, daysAgo: 0, id: "today", from: now),
            ranged(.completed, daysAgo: 1, id: "yesterday", from: now),
        ])
        #expect(a.filtered(to: .day, now: now, calendar: civilCal).completed.map(\.id) == ["today"],
                "at \(label)")
    }

    @Test("a week range includes six days back and excludes the seventh", arguments: dayClocks)
    func weekRangeBoundary(_ clock: DayClock) {
        let now = clock.now
        let a = ClientActivity(items: [
            ranged(.missed, daysAgo: 6, id: "inside", from: now),
            ranged(.missed, daysAgo: 7, id: "outside", from: now),
        ])
        let missed = a.filtered(to: .week, now: now, calendar: civilCal).missed.map(\.id)
        #expect(missed.contains("inside"))
        #expect(!missed.contains("outside"))
    }

    @Test("month and year widen the window without changing what they contain")
    func widerRangesAreSupersets() {
        let a = ClientActivity(items: (0..<200).map {
            ranged(.completed, daysAgo: $0, id: "d\($0)")
        })
        func ids(_ r: ActivityRange) -> Set<String> {
            Set(a.filtered(to: r, now: morning, calendar: civilCal).completed.map(\.id))
        }
        #expect(ids(.week).isSubset(of: ids(.month)))
        #expect(ids(.month).isSubset(of: ids(.year)))
        #expect(ids(.month).count > ids(.week).count)
    }

    @Test("a custom range covers exactly the days chosen, inclusive of both ends")
    func customRangeIsInclusive() {
        let a = ClientActivity(items: [
            ranged(.completed, daysAgo: 11, id: "before"),
            ranged(.completed, daysAgo: 10, id: "startDay"),
            ranged(.completed, daysAgo: 5, id: "endDay"),
            ranged(.completed, daysAgo: 4, id: "after"),
        ])
        let range = ActivityRange.custom(start: dayAligned(10), end: dayAligned(5))
        let ids = Set(a.filtered(to: range, now: morning, calendar: civilCal).completed.map(\.id))
        #expect(ids == ["startDay", "endDay"])
    }

    @Test("a backwards custom range is tolerated rather than trapping")
    func backwardsCustomRangeWorks() {
        // A date picker produces one of these the moment a user drags the end date
        // past the start.
        let a = ClientActivity(items: [ranged(.completed, daysAgo: 7, id: "x")])
        let reversed = ActivityRange.custom(start: dayAligned(3), end: dayAligned(10))
        #expect(a.filtered(to: reversed, now: morning, calendar: civilCal).completed.map(\.id) == ["x"])
    }

    @Test("adherence recomputes for the window, so list and metric agree", arguments: dayClocks)
    func adherenceFollowsTheWindow(_ clock: DayClock) {
        let label = clock.label, now = clock.now
        let a = ClientActivity(items: [
            ranged(.completed, daysAgo: 1, id: "recentDone", from: now),
            ranged(.missed, daysAgo: 2, id: "recentMissed", from: now),
            ranged(.completed, daysAgo: 40, id: "oldDone1", from: now),
            ranged(.completed, daysAgo: 41, id: "oldDone2", from: now),
            ranged(.completed, daysAgo: 42, id: "oldDone3", from: now),
        ])
        let week = a.adherence(in: .week, now: now, calendar: civilCal)
        #expect(a.adherence(now: now, timeZone: tz).rate == 0.8, "everything, at \(label)")
        #expect(week.rate == 0.5, "last week, at \(label)")
        #expect(week.assigned == 2)
    }

    @Test("upcoming work is filtered out by a past-facing window")
    func upcomingIsFilteredOut() {
        // A period filter that silently keeps future rows is not a period filter.
        let future = ClientActivityItem(
            id: "next", date: morning.addingTimeInterval(86_400 * 3),
            kind: .workout, title: "next", status: .upcoming
        )
        let a = ClientActivity(items: [future, ranged(.completed, daysAgo: 2, id: "recent")])
        for r in [ActivityRange.day, .week, .year] {
            #expect(a.filtered(to: r, now: morning, calendar: civilCal).upcoming.isEmpty)
        }
    }

    @Test("a custom range reaching into the future does show upcoming work")
    func customRangeCanReachForward() {
        // This is how a coach looks at the week ahead.
        let future = ClientActivityItem(
            id: "next", date: morning.addingTimeInterval(86_400 * 3),
            kind: .workout, title: "next", status: .upcoming
        )
        let a = ClientActivity(items: [future])
        let forward = ActivityRange.custom(
            start: morning, end: morning.addingTimeInterval(86_400 * 7)
        )
        #expect(a.filtered(to: forward, now: morning, calendar: civilCal).upcoming.map(\.id) == ["next"])
    }

    @Test("an empty window yields empty lists rather than falling back to everything")
    func emptyWindowIsEmpty() {
        let a = ClientActivity(items: [ranged(.completed, daysAgo: 300, id: "ancient")])
        let scoped = a.filtered(to: .week, now: morning, calendar: civilCal)
        #expect(scoped.completed.isEmpty)
        let adherence = scoped.adherence(in: .week, now: morning, calendar: civilCal)
        #expect(adherence.assigned == 0)
    }

    @Test("filtering real generated data narrows it sensibly")
    func filteringRealData() {
        let d = sample("sample-4")
        let a = d.activity(now: morning)
        func f(_ r: ActivityRange) -> ClientActivity { a.filtered(to: r, now: morning, calendar: civilCal) }
        #expect(f(.week).items.count < f(.month).items.count)
        #expect(f(.month).items.count < a.items.count)
        // Dana logs every day, so a week's window must not be empty.
        #expect(!f(.week).completed.isEmpty)
    }
}
