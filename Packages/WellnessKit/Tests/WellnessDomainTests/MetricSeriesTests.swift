import Testing
import Foundation
import WellnessModels
@testable import WellnessDomain

@Suite("MetricSeries")
struct MetricSeriesTests {
    private let now = sundayMorning

    @Test func metricSeriesToleratesNonPositiveWindows() {
        let pts = (0..<5).map { TimeSeriesPoint(t: now.addingTimeInterval(Double($0) * 86400), value: Double($0)) }
        let s = MetricSeries(pts)
        #expect(s.movingAverage(0).points.count == 5)
        #expect(s.movingAverage(-3).points.count == 5)
        #expect(s.tailAverage(0) == nil)
        #expect(s.tailAverage(-1) == nil)
        #expect(s.tailAverage(2) == 3.5)
        #expect(s.tailAverage(50) == 2)
    }

    // MARK: - Aggregates (empty, single point, gaps)

    /// One point a day from `sundayMorning`; `nil` is a day with no reading.
    private func daily(_ values: [Double?]) -> MetricSeries {
        MetricSeries(values.enumerated().map {
            TimeSeriesPoint(t: now.addingTimeInterval(Double($0.offset) * 86400), value: $0.element)
        })
    }

    @Test("an empty series has no value of any kind")
    func emptySeriesHasNothing() {
        let s = MetricSeries()
        #expect(s.isEmpty && !s.isNotEmpty)
        #expect(s.observedCount == 0)
        #expect(s.average == nil && s.total == nil)
        #expect(s.minimum == nil && s.maximum == nil)
        #expect(s.earliest == nil && s.latest == nil)
        #expect(s.slopePerDay == nil)
        #expect(s.tailAverage(3) == nil)
        #expect(s.movingAverage(3).points.isEmpty)
        #expect(s.exponentialMovingAverage(0.5).points.isEmpty)
    }

    @Test("a series of days with no reading is empty, even though it has points")
    func allGapsIsEmpty() {
        let s = daily([nil, nil, nil])
        #expect(s.points.count == 3)
        #expect(s.isEmpty && !s.isNotEmpty)
        #expect(s.observedCount == 0)
        #expect(s.average == nil && s.total == nil && s.latest == nil && s.earliest == nil)
        #expect(s.slopePerDay == nil)
        #expect(s.exponentialMovingAverage(0.5).points.allSatisfy { $0.value == nil })
    }

    @Test("one reading is every aggregate at once, and has no trend")
    func singlePoint() {
        let s = daily([5])
        #expect(s.isNotEmpty && !s.isEmpty)
        #expect(s.observedCount == 1)
        #expect(s.average == 5 && s.total == 5)
        #expect(s.minimum == 5 && s.maximum == 5)
        #expect(s.earliest == 5 && s.latest == 5)
        #expect(s.slopePerDay == nil, "a slope needs two readings")
        #expect(s.tailAverage(1) == 5)
        #expect(s.movingAverage(3).points.map(\.value) == [nil], "a window of one reading is not an average")
        #expect(s.exponentialMovingAverage(0.5).points.map(\.value) == [5])
    }

    @Test("gaps are skipped: aggregates count only the days with a reading")
    func gapsAreSkipped() {
        let s = daily([nil, 2, nil, 4, nil])
        #expect(s.points.count == 5)
        #expect(s.observedCount == 2)
        #expect(s.values == [2, 4])
        #expect(s.average == 3)
        #expect(s.total == 6)
        #expect(s.minimum == 2 && s.maximum == 4)
        #expect(s.earliest == 2, "leading gap is skipped")
        #expect(s.latest == 4, "trailing gap is skipped")
    }

    @Test("minimum and maximum are not the first or last reading")
    func extremesAreNotTheEnds() {
        let s = daily([3, 9, -2, 5])
        #expect(s.minimum == -2 && s.maximum == 9)
        #expect(s.earliest == 3 && s.latest == 5)
        #expect(s.total == 15 && s.average == 3.75)
    }

    // MARK: - Trend

    @Test("slope is the least-squares change per day")
    func slopeIsPerDay() throws {
        #expect(try #require(daily([1, 3, 5]).slopePerDay) == 2)
        #expect(try #require(daily([5, 3, 1]).slopePerDay) == -2)
        #expect(try #require(daily([4, 4, 4, 4]).slopePerDay) == 0)
        // A noisy line: least squares over (0,0) (1,3) (2,3) is 1.5/day.
        #expect(abs(try #require(daily([0, 3, 3]).slopePerDay) - 1.5) < 1e-9)
    }

    @Test("slope uses the real spacing between readings, so a gap does not distort it")
    func slopeUsesRealTime() throws {
        // Readings on day 0 and day 2 only: still 2 per day, not 4 per reading.
        #expect(try #require(daily([0, nil, 4]).slopePerDay) == 2)
        let weekly = MetricSeries([
            TimeSeriesPoint(t: now, value: 70),
            TimeSeriesPoint(t: now.addingTimeInterval(7 * 86400), value: 77),
        ])
        #expect(try #require(weekly.slopePerDay) == 1)
    }

    @Test("two readings at the same instant have no slope")
    func slopeNeedsTwoInstants() {
        let s = MetricSeries([TimeSeriesPoint(t: now, value: 1), TimeSeriesPoint(t: now, value: 9)])
        #expect(s.observedCount == 2)
        #expect(s.slopePerDay == nil)
    }

    // MARK: - Smoothing

    @Test("a moving average starts once its window holds two readings")
    func movingAverageWindow() {
        let s = daily([1, 2, 3, 4, 5])
        #expect(s.movingAverage(3).points.map(\.value) == [nil, 1.5, 2, 3, 4])
        #expect(s.movingAverage(2).points.map(\.value) == [nil, 1.5, 2.5, 3.5, 4.5])
        #expect(s.movingAverage(3).points.map(\.t) == s.points.map(\.t), "keeps the timestamps")
    }

    @Test("a moving average ignores gaps inside its window")
    func movingAverageSkipsGaps() {
        let ma = daily([1, nil, 3, 4]).movingAverage(3)
        // i0: [1] -> nil; i1: [1] -> nil; i2: [1, 3] -> 2; i3: [3, 4] -> 3.5
        #expect(ma.points.map(\.value) == [nil, nil, 2, 3.5])
    }

    @Test("an exponential average weighs the newest reading by alpha and carries across gaps")
    func exponentialAverage() {
        let ema = daily([10, 20, nil, 40]).exponentialMovingAverage(0.25)
        // 10; 0.25*20 + 0.75*10 = 12.5; gap keeps 12.5; 0.25*40 + 0.75*12.5 = 19.375
        #expect(ema.points.map(\.value) == [10, 12.5, 12.5, 19.375])
        #expect(daily([nil, 8]).exponentialMovingAverage(0.25).points.map(\.value) == [nil, 8],
                "nothing to carry before the first reading")
    }

    @Test("the tail average covers the last n readings, skipping gaps")
    func tailAverageSkipsGaps() {
        let s = daily([1, nil, 3, 5])
        #expect(s.tailAverage(2) == 4)
        #expect(s.tailAverage(3) == 3)
        #expect(s.tailAverage(99) == 3, "asking for more than exist averages them all")
    }

    // MARK: - Spread

    @Test("standard deviation is the population figure and needs two samples")
    func standardDeviationOfSamples() throws {
        #expect(standardDeviation([]) == nil)
        #expect(standardDeviation([5]) == nil)
        #expect(standardDeviation([4, 4, 4]) == 0)
        #expect(try #require(standardDeviation([2, 4, 4, 4, 5, 5, 7, 9])) == 2)
        #expect(try #require(standardDeviation([1, 3])) == 1)
    }
}
