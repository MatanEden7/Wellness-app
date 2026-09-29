import Foundation
import WellnessModels

/// How finely a chart is bucketed.
///
/// A year of daily bars is 365 columns on a phone — unreadable, and it hides
/// the trend it exists to show. Granularity follows the span so a chart always
/// has a legible number of columns.
public enum SeriesGranularity: String, Sendable {
    case daily
    case weekly
    case monthly

    /// Roughly 8–30 columns for any span.
    public static func forSpan(days: Int) -> SeriesGranularity {
        switch days {
        case ..<22:  .daily
        case ..<120: .weekly
        default:     .monthly
        }
    }

    var component: Calendar.Component {
        switch self {
        case .daily:   .day
        case .weekly:  .weekOfYear
        case .monthly: .month
        }
    }
}

/// One column of every chart on the client screen.
public struct ActivityDailyPoint: Identifiable, Sendable, Hashable {
    public var id: Date { bucketStart }
    public let bucketStart: Date
    public let completed: Int
    public let missed: Int
    /// Calories from meals that were part of the plan.
    public let planKcal: Double
    /// Calories the client added themselves — the number a plain adherence
    /// percentage cannot show.
    public let offPlanKcal: Double
    public let volumeKg: Double
    public let sleepHours: Double?
    public let weightKg: Double?
    /// The days of this bucket that fall inside the requested window. A
    /// week/month bucket at either edge of the window is only partly covered,
    /// and drawing it like a full one shows a false dip (TR-6).
    public let coveredStart: Date
    public let coveredEndExclusive: Date
    public let isPartial: Bool

    public init(
        bucketStart: Date, completed: Int, missed: Int, planKcal: Double,
        offPlanKcal: Double, volumeKg: Double, sleepHours: Double?, weightKg: Double?,
        coveredStart: Date? = nil, coveredEndExclusive: Date? = nil, isPartial: Bool = false
    ) {
        self.bucketStart = bucketStart; self.completed = completed; self.missed = missed
        self.planKcal = planKcal; self.offPlanKcal = offPlanKcal; self.volumeKg = volumeKg
        self.sleepHours = sleepHours; self.weightKg = weightKg
        self.coveredStart = coveredStart ?? bucketStart
        self.coveredEndExclusive = coveredEndExclusive ?? bucketStart
        self.isPartial = isPartial
    }

    public var assigned: Int { completed + missed }
    public var adherenceRate: Double {
        assigned == 0 ? 0 : Double(completed) / Double(assigned)
    }
    public var totalKcal: Double { planKcal + offPlanKcal }
}

public extension ClientDataset {

    /// Chart data for a window, bucketed to keep the column count legible.
    ///
    /// Computed from the real `WorkoutSession`, `Meal`, `SleepEntry` and
    /// `BodyWeightEntry` objects rather than from the activity rows, so the
    /// numbers are the actual logged values and not re-parsed display strings.
    func series(
        in range: ActivityRange,
        now: Date = .now,
        calendar: Calendar? = nil
    ) -> [ActivityDailyPoint] {
        let cal = calendar ?? tzCalendar
        let interval = range.interval(now: now, calendar: cal)
        let spanDays = cal.dateComponents([.day], from: interval.start, to: interval.end).day ?? 1
        let granularity = SeriesGranularity.forSpan(days: spanDays)

        func bucket(_ date: Date) -> Date {
            switch granularity {
            case .daily:
                return cal.startOfDay(for: date)
            case .weekly:
                return cal.dateInterval(of: .weekOfYear, for: date)?.start
                    ?? cal.startOfDay(for: date)
            case .monthly:
                return cal.dateInterval(of: .month, for: date)?.start
                    ?? cal.startOfDay(for: date)
            }
        }

        // Seed every bucket in the window, so a gap reads as a real zero rather
        // than as a missing column the eye skips over.
        var buckets: [Date: Accumulator] = [:]
        var cursor = bucket(interval.start)
        while cursor < interval.end {
            buckets[cursor] = Accumulator()
            guard let next = cal.date(byAdding: granularity.component, value: 1, to: cursor)
            else { break }
            cursor = next
        }
        func add(_ date: Date, _ change: (inout Accumulator) -> Void) {
            guard interval.containsHalfOpen(date) else { return }
            let key = bucket(date)
            var acc = buckets[key] ?? Accumulator()
            change(&acc)
            buckets[key] = acc
        }

        let activityItems = activity(now: now).items
        for item in activityItems {
            switch item.status {
            case .completed: add(item.date) { $0.completed += 1 }
            case .missed:    add(item.date) { $0.missed += 1 }
            case .offPlan, .upcoming: break
            }
        }

        for session in workouts {
            let volume = session.sets.reduce(0.0) { $0 + (($1.weight ?? 0) * Double($1.reps)) }
            add(session.startedAt) { $0.volumeKg += volume }
        }

        for meal in meals {
            let kcal = totals(for: meal).kcal
            let isOffPlan = meal.isOffPlanSample
            let at = meal.loggedAt ?? meal.createdAt
            // The day this meal falls on, so a bucket can average per day rather
            // than per meal — four meals on one day is one day of eating.
            let dayKey = DayKey(at, timeZone: cal.timeZone).intValue
            add(at) {
                if isOffPlan { $0.offPlanKcal += kcal } else { $0.planKcal += kcal }
                $0.mealDayKeys.insert(dayKey)
            }
        }

        for entry in sleep {
            guard let end = entry.endedAt else { continue }
            let hours = end.timeIntervalSince(entry.startedAt) / 3600
            add(entry.startedAt) { $0.sleepHours += hours; $0.sleepNights += 1 }
        }

        for w in weights {
            add(w.recordedAt) { $0.weightSum += w.kg; $0.weightCount += 1 }
        }

        return buckets.keys.sorted().map { key in
            let a = buckets[key]!
            let bucketEnd = cal.date(byAdding: granularity.component, value: 1, to: key) ?? key
            let coveredStart = max(key, interval.start)
            let coveredEnd = min(bucketEnd, interval.end)
            return ActivityDailyPoint(
                bucketStart: key,
                completed: a.completed,
                missed: a.missed,
                // Averaged per bucket, not summed: a weekly column summing seven
                // days of calories would dwarf a daily one and the y-axis would
                // change meaning as the range changes.
                planKcal: a.mealDays > 0 ? a.planKcal / Double(a.mealDays) : a.planKcal,
                offPlanKcal: a.mealDays > 0 ? a.offPlanKcal / Double(a.mealDays) : a.offPlanKcal,
                volumeKg: a.volumeKg,
                sleepHours: a.sleepNights > 0 ? a.sleepHours / Double(a.sleepNights) : nil,
                weightKg: a.weightCount > 0 ? a.weightSum / Double(a.weightCount) : nil,
                coveredStart: coveredStart, coveredEndExclusive: coveredEnd,
                isPartial: coveredStart > key || coveredEnd < bucketEnd
            )
        }
    }

    /// Granularity chosen for a range — the chart labels its own buckets with it.
    func granularity(
        for range: ActivityRange, now: Date = .now, calendar: Calendar? = nil
    ) -> SeriesGranularity {
        let calendar = calendar ?? tzCalendar
        let interval = range.interval(now: now, calendar: calendar)
        let days = calendar.dateComponents([.day], from: interval.start, to: interval.end).day ?? 1
        return .forSpan(days: days)
    }
}

public extension Array where Element == ActivityDailyPoint {
    /// The column whose bar is under a position on the x-axis.
    ///
    /// A bar spans `[bucketStart, next bucketStart)`, so the column is the last
    /// one starting at or before the position. Snapping to the *nearest start*
    /// put the boundary at each bar's midpoint, so touching the right half of a
    /// bar selected its neighbour (TR-5). Positions outside the series clamp to
    /// the nearest end.
    func nearest(to date: Date) -> ActivityDailyPoint? {
        let sorted = self.sorted { $0.bucketStart < $1.bucketStart }
        guard let first = sorted.first else { return nil }
        return sorted.last { $0.bucketStart <= date } ?? first
    }
}

extension DateInterval {
    /// Half-open `[start, end)`. `DateInterval.contains` is end-inclusive, which
    /// put an item at exactly midnight into an extra bucket (TR-8).
    func containsHalfOpen(_ date: Date) -> Bool { date >= start && date < end }
}

extension ClientDataset {
    /// A Gregorian calendar in the trainee's zone.
    public var tzCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        return cal
    }
}

private struct Accumulator {
    var completed = 0
    var missed = 0
    var planKcal = 0.0
    var offPlanKcal = 0.0
    var volumeKg = 0.0
    var sleepHours = 0.0
    var sleepNights = 0
    var weightSum = 0.0
    var weightCount = 0
    /// Distinct days in this bucket that had any meal, so averaging is per day
    /// rather than per meal.
    var mealDayKeys = Set<Int>()
    var mealDays: Int { max(mealDayKeys.count, 0) }
}
