import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessDomain

@Suite("Aggregators")
struct AggregatorsTests {
    private func range(_ from: Date, _ to: Date) -> DateRange { DateRange(from, to) }

    // MARK: - bucketize

    @Test("a daily series has one point per day and a gap where nothing was logged")
    func dailyBucketsKeepGaps() {
        let byDay: [Date: Double] = [at(2026, 9, 28, 0, 0): 10, at(2026, 9, 30, 0, 0): 30]
        let series = Aggregators.bucketize(
            byDay, range: range(at(2026, 9, 28, 0, 0), at(2026, 10, 1, 0, 0)), bucket: .day, reducer: .mean)
        #expect(series.points.map(\.t) == [at(2026, 9, 28, 0, 0), at(2026, 9, 29, 0, 0), at(2026, 9, 30, 0, 0)])
        #expect(series.points.map(\.value) == [10, nil, 30])
    }

    @Test("months reduce by mean or by sum, and a month with no days has no value")
    func monthBucketsReduce() {
        let byDay: [Date: Double] = [
            at(2026, 9, 28, 0, 0): 1, at(2026, 9, 29, 0, 0): 2, at(2026, 9, 30, 0, 0): 3,
            at(2026, 10, 1, 0, 0): 10,
        ]
        let span = range(at(2026, 9, 28, 0, 0), at(2026, 10, 3, 0, 0))
        let sum = Aggregators.bucketize(byDay, range: span, bucket: .month, reducer: .sum)
        let mean = Aggregators.bucketize(byDay, range: span, bucket: .month, reducer: .mean)
        #expect(sum.points.map(\.t) == [at(2026, 9, 1, 0, 0), at(2026, 10, 1, 0, 0)])
        #expect(sum.points.map(\.value) == [6, 10])
        #expect(mean.points.map(\.value) == [2, 10])
        let none = Aggregators.bucketize([:], range: span, bucket: .month, reducer: .sum)
        #expect(none.points.map(\.value) == [nil, nil])
        #expect(none.isEmpty)
    }

    @Test("a week bucket holds seven consecutive days, and the next day opens the next bucket")
    func weekBucketsHoldSevenDays() {
        let start = DateHelpers.startOfWeek(at(2026, 9, 30, 12, 0))
        let calendar = Calendar.wellnessGregorian
        for offset in 0..<7 {
            let day = calendar.date(byAdding: .day, value: offset, to: start)!
            #expect(bucketStartFor(day.addingTimeInterval(23.5 * 3600), .week) == start, "day \(offset)")
        }
        let next = calendar.date(byAdding: .day, value: 7, to: start)!
        #expect(bucketStartFor(next, .week) == next)
        let twoWeeks = range(start, calendar.date(byAdding: .day, value: 14, to: start)!)
        #expect(bucketStarts(twoWeeks, .week) == [start, next])
    }

    @Test("a day or month bucket starts at that day's or month's local midnight")
    func dayAndMonthBucketStarts() {
        #expect(bucketStartFor(at(2026, 9, 30, 23, 30), .day) == at(2026, 9, 30, 0, 0))
        #expect(bucketStartFor(at(2026, 9, 30, 23, 30), .month) == at(2026, 9, 1, 0, 0))
        #expect(bucketStartFor(at(2026, 10, 1, 8, 0), .month) == at(2026, 10, 1, 0, 0))
    }

    @Test("bucket starts are listed once each, in date order")
    func bucketStartsAreUnique() {
        let starts = bucketStarts(range(at(2026, 9, 28, 0, 0), at(2026, 10, 3, 0, 0)), .month)
        #expect(starts == [at(2026, 9, 1, 0, 0), at(2026, 10, 1, 0, 0)])
        #expect(bucketStarts(range(at(2026, 9, 28, 0, 0), at(2026, 9, 28, 0, 0)), .day).isEmpty)
    }

    // MARK: - per-day series

    @Test("nutrition by day keeps only logged days, keyed by their local midnight")
    func nutritionByDayDropsUnloggedDays() {
        let rows = [
            DailyNutrition(dateInt: 20_260_928, kcal: 2000, protein: 120, carbs: 200, fat: 60, logged: true),
            DailyNutrition(dateInt: 20_260_929, kcal: 0, protein: 0, carbs: 0, fat: 0, logged: false),
        ]
        #expect(Aggregators.nutritionByDay(rows) { $0.kcal } == [at(2026, 9, 28, 0, 0): 2000])
        #expect(Aggregators.nutritionByDay(rows) { $0.protein } == [at(2026, 9, 28, 0, 0): 120])
    }

    @Test("sessions are grouped by the day they started, and late evening stays on its own day")
    func sessionSeriesGroupByStartDay() {
        let evening = TrainingSession(id: "e", startedAt: at(2026, 9, 28, 23, 30), duration: 1800,
                                      sets: [TrainingSet(exerciseId: "x", reps: 10, weightKg: 50)])
        let morning = TrainingSession(id: "m", startedAt: at(2026, 9, 28, 8, 0), duration: 3600,
                                      sets: [TrainingSet(exerciseId: "x", reps: 5, weightKg: 100)])
        let next = TrainingSession(id: "n", startedAt: at(2026, 9, 29, 8, 0), duration: 600, sets: [])
        let day = at(2026, 9, 28, 0, 0), after = at(2026, 9, 29, 0, 0)
        #expect(Aggregators.volumeByDay([evening, morning, next]) == [day: 1000, after: 0])
        #expect(Aggregators.sessionCountByDay([evening, morning, next]) == [day: 2, after: 1])
        #expect(Aggregators.trainingMinutesByDay([evening, morning, next]) == [day: 90, after: 10])
    }

    @Test("sleep hours and weigh-ins are keyed by day, the last entry of a day winning")
    func sleepAndWeightByDay() {
        let nights = [
            SleepNight(day: at(2026, 9, 28, 15, 0), hours: 7, startedAt: at(2026, 9, 27, 23, 0)),
            SleepNight(day: at(2026, 9, 29, 6, 0), hours: 8, startedAt: at(2026, 9, 28, 23, 0)),
        ]
        #expect(Aggregators.sleepHoursByDay(nights) == [at(2026, 9, 28, 0, 0): 7, at(2026, 9, 29, 0, 0): 8])
        let weights = [
            WeighIn(day: at(2026, 9, 28, 7, 0), kg: 80.4), WeighIn(day: at(2026, 9, 28, 21, 0), kg: 80.0),
        ]
        #expect(Aggregators.weightByDay(weights) == [at(2026, 9, 28, 0, 0): 80.0])
    }

    // MARK: - sets per muscle

    @Test("sets are counted per muscle, trimming the label and pooling the unlabelled")
    func setsPerMuscleTrimsAndPools() {
        let exercises = [
            "a": ExerciseRef(id: "a", name: "A", primaryMuscle: " Chest "),
            "b": ExerciseRef(id: "b", name: "B", primaryMuscle: "Chest"),
            "c": ExerciseRef(id: "c", name: "C", primaryMuscle: ""),
            "d": ExerciseRef(id: "d", name: "D", primaryMuscle: nil),
        ]
        func set(_ id: String) -> TrainingSet { TrainingSet(exerciseId: id, reps: 5, weightKg: 50) }
        let session = TrainingSession(id: "s", startedAt: at(2026, 9, 28, 8, 0), duration: 600,
                                      sets: [set("a"), set("b"), set("c"), set("d"), set("unknown")])
        #expect(Aggregators.setsPerMuscle([session], exercises) == ["Chest": 2, Aggregators.unlabelledMuscle: 3])
    }

    // MARK: - bedtime consistency

    @Test("bedtime consistency is the spread of bedtimes, with after-midnight bedtimes counted as late")
    func bedtimeConsistency() throws {
        // 23:00 and 01:00 are two hours apart, not twenty-two: samples 23 and 25, a spread of 1 h.
        let nights = [
            SleepNight(day: at(2026, 9, 27, 0, 0), hours: 8, startedAt: at(2026, 9, 26, 23, 0)),
            SleepNight(day: at(2026, 9, 28, 0, 0), hours: 8, startedAt: at(2026, 9, 28, 1, 0)),
        ]
        #expect(try #require(Aggregators.bedtimeConsistencyHours(nights)) == 1)
        let identical = nights.map { SleepNight(day: $0.day, hours: 8, startedAt: at(2026, 9, 27, 22, 30)) }
        #expect(Aggregators.bedtimeConsistencyHours(identical) == 0)
    }

    @Test("bedtime consistency needs two nights")
    func bedtimeConsistencyNeedsTwoNights() {
        #expect(Aggregators.bedtimeConsistencyHours([]) == nil)
        let one = [SleepNight(day: at(2026, 9, 27, 0, 0), hours: 8, startedAt: at(2026, 9, 26, 23, 0))]
        #expect(Aggregators.bedtimeConsistencyHours(one) == nil)
    }
}
