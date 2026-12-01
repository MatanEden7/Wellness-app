import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessTrainer

@Suite("ActivitySeries")
struct ActivitySeriesTests {
    @Test("a midnight item does not create an extra chart bucket (TR-8)")
    func midnightItemAddsNoBucket() {
        let d = sample("sample-4", now: morning)
        let week = d.series(in: .week, now: morning)
        #expect(week.count == 7)
        #expect(Set(week.map { civilCal.startOfDay(for: $0.bucketStart) }).count == 7,
                "each column is its own calendar day")
        #expect(week.last.map { $0.bucketStart < interval(.week, now: morning).end } == true)
    }

    @Test("granularity follows the span so a chart never has hundreds of columns")
    func granularityFollowsSpan() {
        #expect(SeriesGranularity.forSpan(days: 1) == .daily)
        #expect(SeriesGranularity.forSpan(days: 7) == .daily)
        #expect(SeriesGranularity.forSpan(days: 30) == .weekly)
        #expect(SeriesGranularity.forSpan(days: 365) == .monthly)
    }

    @Test("a year of data produces a readable number of columns, not 365")
    func yearIsBucketed() {
        let d = sample("sample-4")
        let year = d.series(in: .year, now: morning)
        // 11 whole months (Oct 2025 – Aug 2026) plus a partial month at each end.
        #expect(year.count == 13, "a year came out as \(year.count) columns")
    }

    @Test("a week produces one column per day, including empty ones")
    func weekIsDaily() {
        let d = sample("sample-4")
        let week = d.series(in: .week, now: morning)
        // Seven columns, even if a day had nothing — a missing column reads as a
        // gap the eye skips rather than as a zero.
        #expect(week.count == 7)
    }

    @Test("every bucket in the window exists, so gaps are real zeros")
    func gapsAreZerosNotMissingColumns() {
        let d = sample("sample-1")   // stopped logging 9 days ago
        let week = d.series(in: .week, now: morning)
        #expect(week.count == 7)
        // Yossi logged nothing this week, so the columns exist but are empty.
        #expect(week.allSatisfy { $0.completed == 0 })
        #expect(week.contains { $0.missed > 0 })
    }

    @Test("calories are averaged per day, not summed, so the axis keeps its meaning")
    func caloriesAveragePerDay() {
        // A weekly column summing seven days of eating would dwarf a daily column
        // and the y-axis would silently change units as the range changed.
        let d = sample("sample-4")
        let daily = d.series(in: .week, now: morning).filter { $0.totalKcal > 0 }
        let weekly = d.series(in: .month, now: morning).filter { $0.totalKcal > 0 }
        let dailyAvg = daily.map(\.totalKcal).reduce(0,+) / Double(max(daily.count,1))
        let weeklyAvg = weekly.map(\.totalKcal).reduce(0,+) / Double(max(weekly.count,1))
        // Same order of magnitude — a day's eating either way.
        #expect(weeklyAvg < dailyAvg * 2.5)
        #expect(weeklyAvg > dailyAvg / 2.5)
    }

    @Test("off-plan calories are tracked separately from planned ones")
    func offPlanCaloriesSeparate() {
        let d = sample("sample-2")   // eats off-plan often
        let month = d.series(in: .month, now: morning)
        #expect(month.contains { $0.offPlanKcal > 0 })
        #expect(month.contains { $0.planKcal > 0 })
        // And they are not double counted.
        for p in month {
            #expect(abs(p.totalKcal - (p.planKcal + p.offPlanKcal)) < 0.01)
        }
    }

    @Test("volume, sleep and weight come through the series")
    func otherMetricsPresent() {
        let d = sample("sample-4")
        let month = d.series(in: .month, now: morning)
        #expect(month.contains { $0.volumeKg > 0 })
        #expect(month.contains { $0.sleepHours != nil })
        #expect(month.contains { $0.weightKg != nil })
    }

    @Test("sleep is averaged per night, not summed across a bucket")
    func sleepAveragesPerNight() {
        let d = sample("sample-4")
        for p in d.series(in: .month, now: morning) {
            if let h = p.sleepHours {
                #expect(h > 3 && h < 14, "a bucket averaged \(h)h of sleep")
            }
        }
    }

    @Test("series respects the window and never leaks data from outside it", arguments: dayClocks)
    func seriesRespectsWindow(_ clock: DayClock) {
        let now = clock.now
        let d = sample("sample-4", now: now)
        let iv = interval(.week, now: now)
        for p in d.series(in: .week, now: now) {
            #expect(p.bucketStart >= civilCal.startOfDay(for: iv.start))
            #expect(p.bucketStart < iv.end)
        }
    }

    @Test("an empty window yields empty columns rather than nil")
    func emptyWindowStillHasColumns() {
        let far = ActivityRange.custom(
            start: Date(timeIntervalSince1970: 0),
            end: Date(timeIntervalSince1970: 86_400 * 3)
        )
        let points = sample("sample-4").series(in: far, now: morning)
        #expect(!points.isEmpty)
        #expect(points.allSatisfy { $0.assigned == 0 && $0.totalKcal == 0 })
    }

    @Test("a tap anywhere inside a bar selects that bar, not its neighbour (TR-5)")
    func selectionSelectsTheBarUnderTheTap() {
        let day = 86_400.0
        let base = Date(timeIntervalSince1970: 1_760_000_000)
        let points = (0..<5).map { i in
            ActivityDailyPoint(
                bucketStart: base.addingTimeInterval(Double(i) * day),
                completed: i, missed: 0, planKcal: 0, offPlanKcal: 0,
                volumeKg: 0, sleepHours: nil, weightKg: nil
            )
        }

        // A bar spans [start, next start): every position inside it is that bar.
        #expect(points.nearest(to: base.addingTimeInterval(day * 2))?.completed == 2)
        #expect(points.nearest(to: base.addingTimeInterval(day * 2 + 3600))?.completed == 2)
        #expect(points.nearest(to: base.addingTimeInterval(day * 2 + day * 0.7))?.completed == 2)
        #expect(points.nearest(to: base.addingTimeInterval(day * 3 - 1))?.completed == 2)
        // The next bar starts exactly at its own start.
        #expect(points.nearest(to: base.addingTimeInterval(day * 3))?.completed == 3)
        // Outside the range clamps to an end rather than returning nil.
        #expect(points.nearest(to: base.addingTimeInterval(-day * 10))?.completed == 0)
        #expect(points.nearest(to: base.addingTimeInterval(day * 99))?.completed == 4)
    }

    @Test("selection does not depend on the order the points arrive in")
    func selectionIgnoresInputOrder() {
        let base = Date(timeIntervalSince1970: 1_760_000_000)
        let pts = (0..<3).map {
            ActivityDailyPoint(bucketStart: base.addingTimeInterval(Double($0) * 86_400),
                               completed: $0, missed: 0, planKcal: 0, offPlanKcal: 0,
                               volumeKg: 0, sleepHours: nil, weightKg: nil)
        }
        #expect(pts.reversed().nearest(to: base.addingTimeInterval(86_400 * 1.9))?.completed == 1)
    }

    @Test("snapping an empty series returns nothing rather than trapping")
    func selectionOnEmptySeries() {
        let empty: [ActivityDailyPoint] = []
        #expect(empty.nearest(to: morning) == nil)
    }

    @Test("edge week/month buckets are marked partial and report the days they cover (TR-6)", arguments: dayClocks)
    func edgeBucketsArePartial(_ clock: DayClock) {
        let label = clock.label, now = clock.now
        let d = sample("sample-4", now: now)
        let iv = interval(.month, now: now)
        let month = d.series(in: .month, now: now)
        #expect(month.first?.isPartial == true, "first bucket at \(label)")
        for p in month {
            #expect(p.coveredStart >= iv.start && p.coveredEndExclusive <= iv.end)
            #expect(p.coveredStart < p.coveredEndExclusive)
        }
        #expect(month.dropFirst().dropLast().allSatisfy { !$0.isPartial || $0.coveredEndExclusive < iv.end })
    }

    @Test("a daily series has no partial buckets")
    func dailyBucketsAreWhole() {
        #expect(sample("sample-4").series(in: .week, now: morning).allSatisfy { !$0.isPartial })
    }
}
