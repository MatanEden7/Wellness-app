import Foundation
import WellnessModels

/// The least data each deep insight (I-7, Pro: `ReleaseScope.proDeepInsights`) needs.
/// Deep insights connect two areas — sleep and training, food and strength, training
/// and body weight — over a long window, so they stay silent until there are enough
/// weeks behind them. Their wording only ever says "tends to": a pattern in the
/// user's own logs, never a medical claim.
public enum DeepInsightRules {
    /// How far back the deep rules look: twelve weeks.
    public static let windowDays = 84
    /// The data a rule uses must span at least eight weeks (first to last day).
    public static let minSpanDays = 49
    /// Workouts on each side of a comparison (good vs. short sleep, best slot vs. the rest).
    public static let minSessionsPerGroup = 4
    /// The smallest difference worth mentioning (5%).
    public static let minLift = 0.05
    /// Complete days (`DailyNutrition.isComplete`) behind a protein share.
    public static let minCompleteDays = 20
    /// Sessions of one exercise in each half of the window behind a strength trend.
    public static let minSessionsPerHalf = 2
    /// Weekly weight changes on each side of the training-consistency comparison.
    public static let minConsistentWeeks = 3
    public static let minOtherWeeks = 2
    /// Nights counted as "good sleep": at least this many hours, or the user's sleep
    /// goal if it is lower.
    public static let goodSleepHours = 7.0
    /// Protein counts as reached on a complete day at 90% of the goal.
    public static let proteinMetShare = 0.9
    /// Fastest weekly loss the app will ever call progress: 1% of body weight.
    public static let maxPraisedLossShare = 0.01
}

/// Time-of-day slots for "best training time".
public enum TrainingTimeSlot: String, Sendable, CaseIterable {
    case morning, afternoon, evening

    public init(hour: Int) {
        switch hour {
        case ..<12: self = .morning
        case 12..<17: self = .afternoon
        default: self = .evening
        }
    }
}

public enum DeepInsights {
    /// The twelve-week window ending with today, whole calendar days.
    public static func window(now: Date, calendar: Calendar = .wellnessGregorian) -> DateRange {
        let today = calendar.startOfDay(for: now)
        let end = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        let start = calendar.date(byAdding: .day, value: -DeepInsightRules.windowDays, to: end) ?? today
        return DateRange(start, end)
    }

    /// Every deep insight the rules find over the window ending with `now`, unranked.
    /// `snapshot` may hold more than the window; anything outside it is ignored.
    public static func find(
        snapshot: AnalyticsSnapshot, targets: GoalTargets, now: Date, calendar: Calendar = .wellnessGregorian
    ) -> [Insight] {
        let range = window(now: now, calendar: calendar)
        let data = DeepData(snapshot: snapshot, range: range, targets: targets, calendar: calendar)
        var found: [Insight] = []
        if let i = sleepPerformance(data) { found.append(i) }
        if let i = proteinStrength(data) { found.append(i) }
        if let i = consistencyWeight(data) { found.append(i) }
        if let i = bestTrainingSlot(data) { found.append(i) }
        return found
    }

    // MARK: - Sleep vs. next-day training

    /// Workouts after a good night against workouts after a short one, compared by
    /// the top set (`SessionScore`). Speaks only when good sleep comes out ahead:
    /// the reverse is almost always noise and would read as "sleep less".
    static func sleepPerformance(_ data: DeepData) -> Insight? {
        let threshold = min(DeepInsightRules.goodSleepHours, data.targets.sleepGoalHours)
        var good: [(Date, Double)] = []
        var short: [(Date, Double)] = []
        for (session, score) in data.scoredSessions {
            guard let night = data.nightBefore(session) else { continue }
            if night.hours >= threshold { good.append((session.startedAt, score)) }
            else { short.append((session.startedAt, score)) }
        }
        guard good.count >= DeepInsightRules.minSessionsPerGroup,
              short.count >= DeepInsightRules.minSessionsPerGroup,
              spans(good.map(\.0) + short.map(\.0)) else { return nil }
        let lift = mean(good.map(\.1)) / mean(short.map(\.1)) - 1
        guard lift >= DeepInsightRules.minLift else { return nil }
        return Insight(kind: .sleepPerformance, tone: .neutral,
                       values: ["hours": threshold, "lift": lift], priority: 58)
    }

    // MARK: - Protein vs. strength

    /// Protein reached on most complete days alongside rising top sets (positive), or
    /// protein mostly short alongside flat top sets (a gentle nudge). Anything in
    /// between says nothing.
    static func proteinStrength(_ data: DeepData) -> Insight? {
        guard let goal = data.targets.proteinGoal, goal > 0 else { return nil }
        let days = data.completeDays
        guard days.count >= DeepInsightRules.minCompleteDays,
              spans(days.map(\.date)) else { return nil }
        guard let change = data.strengthChange else { return nil }
        let metShare = Double(days.filter { $0.day.protein >= goal * DeepInsightRules.proteinMetShare }.count)
            / Double(days.count)
        let weeks = Double(DeepInsightRules.windowDays / 7)
        if metShare >= 0.7, change >= 0.03 {
            return Insight(kind: .proteinStrength, tone: .positive, subjectId: "met",
                           values: ["share": metShare, "change": change, "weeks": weeks], priority: 80)
        }
        if metShare < 0.5, change <= 0.01 {
            let average = mean(days.map(\.day.protein))
            return Insight(kind: .proteinStrength, tone: .neutral, subjectId: "short",
                           values: ["actual": average, "goal": goal, "weeks": weeks], priority: 52)
        }
        return nil
    }

    // MARK: - Training consistency vs. body weight

    /// Weeks with the planned number of workouts against the other weeks, by how far
    /// body weight moved toward the goal. Silent for maintenance, and never praises a
    /// loss faster than 1% of body weight a week.
    static func consistencyWeight(_ data: DeepData) -> Insight? {
        let direction = WeightGoalDirection(goal: data.targets.profileGoal)
        guard direction != .hold else { return nil }
        let target = data.targets.trainingDaysPerWeek > 0 ? data.targets.trainingDaysPerWeek : 3
        let weeks = data.weeks
        var consistent: [Double] = []
        var other: [Double] = []
        var bodyWeight: [Double] = []
        for i in 1..<weeks.count {
            guard let now = weeks[i].meanWeight, let before = weeks[i - 1].meanWeight else { continue }
            let change = now - before
            let progress = direction == .down ? -change : change
            bodyWeight.append(now)
            if weeks[i].sessions >= target { consistent.append(progress) } else { other.append(progress) }
        }
        guard consistent.count >= DeepInsightRules.minConsistentWeeks,
              other.count >= DeepInsightRules.minOtherWeeks,
              consistent.count + other.count >= 7 else { return nil }
        let rate = mean(consistent)
        guard rate > 0, rate - mean(other) >= 0.1 else { return nil }
        if direction == .down, rate > mean(bodyWeight) * DeepInsightRules.maxPraisedLossShare { return nil }
        return Insight(kind: .consistencyWeight, tone: .positive,
                       values: ["days": Double(target), "rate": rate], priority: 78)
    }

    // MARK: - Best training day / time

    /// The time of day — or failing that, the weekday — whose workouts have the
    /// strongest top sets. Only the clearer of the two is reported.
    static func bestTrainingSlot(_ data: DeepData) -> Insight? {
        let scored = data.scoredSessions
        guard spans(scored.map(\.0.startedAt)) else { return nil }
        let byTime = best(scored, key: { TrainingTimeSlot(hour: data.calendar.component(.hour, from: $0.startedAt)).rawValue })
        let byDay = best(scored, key: { String(data.calendar.component(.weekday, from: $0.startedAt)) })
        switch (byTime, byDay) {
        case let (t?, d?):
            return t.lift >= d.lift ? timeInsight(t) : dayInsight(d)
        case let (t?, nil): return timeInsight(t)
        case let (nil, d?): return dayInsight(d)
        case (nil, nil): return nil
        }
    }

    private static func timeInsight(_ b: (key: String, lift: Double)) -> Insight {
        Insight(kind: .bestTrainingTime, tone: .neutral, subjectId: b.key,
                values: ["lift": b.lift], priority: 45)
    }

    private static func dayInsight(_ b: (key: String, lift: Double)) -> Insight {
        Insight(kind: .bestTrainingDay, tone: .neutral, subjectId: b.key,
                values: ["lift": b.lift, "weekday": Double(b.key) ?? 0], priority: 44)
    }

    /// The bucket whose mean score beats the mean of all other workouts by the most,
    /// when both sides have enough workouts and the gap is worth mentioning.
    private static func best(
        _ scored: [(TrainingSession, Double)], key: (TrainingSession) -> String
    ) -> (key: String, lift: Double)? {
        let groups = Dictionary(grouping: scored, by: { key($0.0) })
        var winner: (key: String, lift: Double)?
        for (k, inside) in groups.sorted(by: { $0.key < $1.key }) {
            let outside = scored.filter { key($0.0) != k }
            guard inside.count >= DeepInsightRules.minSessionsPerGroup,
                  outside.count >= DeepInsightRules.minSessionsPerGroup else { continue }
            let lift = mean(inside.map(\.1)) / mean(outside.map(\.1)) - 1
            if lift >= DeepInsightRules.minLift, lift > (winner?.lift ?? -.infinity) { winner = (k, lift) }
        }
        return winner
    }

    // MARK: - Helpers

    static func spans(_ dates: [Date]) -> Bool {
        guard let first = dates.min(), let last = dates.max() else { return false }
        return last.timeIntervalSince(first) >= Double(DeepInsightRules.minSpanDays) * 86_400 - 3_600
    }

    static func mean(_ values: [Double]) -> Double {
        values.isEmpty ? 0 : values.reduce(0, +) / Double(values.count)
    }
}

/// One window's data, prepared once for every deep rule.
struct DeepData {
    let range: DateRange
    let targets: GoalTargets
    let calendar: Calendar
    let sessions: [TrainingSession]
    let sleep: [SleepNight]
    let completeDays: [(date: Date, day: DailyNutrition)]
    let weighIns: [WeighIn]

    init(snapshot: AnalyticsSnapshot, range: DateRange, targets: GoalTargets, calendar: Calendar) {
        self.range = range
        self.targets = targets
        self.calendar = calendar
        sessions = snapshot.sessions.filter { range.contains($0.startedAt) }.sorted { $0.startedAt < $1.startedAt }
        sleep = snapshot.sleep.filter { range.contains($0.day) }
        completeDays = snapshot.nutrition.compactMap { day in
            guard day.isComplete(calorieGoal: targets.calorieGoal) else { return nil }
            let date = DeepData.date(day.dateInt, calendar: calendar)
            return range.contains(date) ? (date, day) : nil
        }
        weighIns = snapshot.weighIns.filter { range.contains($0.day) }
    }

    static func date(_ dateInt: Int, calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(
            year: dateInt / 10_000, month: (dateInt / 100) % 100, day: dateInt % 100)) ?? .distantPast
    }

    /// Each workout's strength score: for every loaded exercise in it that appears in
    /// at least two workouts of the window, its top set (estimated 1RM) against that
    /// exercise's average top set; the score is the mean of those ratios. Comparing an
    /// exercise to itself keeps a leg day and an arm day on the same scale.
    var scoredSessions: [(TrainingSession, Double)] {
        var tops: [String: [String: Double]] = [:]          // exercise -> session -> top e1RM
        for session in sessions {
            for set in session.sets {
                guard let w = set.weightKg, w > 0, set.reps > 0 else { continue }
                let e = estimatedOneRepMax(w, reps: set.reps)
                tops[set.exerciseId, default: [:]][session.id] = max(tops[set.exerciseId]?[session.id] ?? 0, e)
            }
        }
        let averages = tops.compactMapValues { bySession -> Double? in
            bySession.count >= 2 ? DeepInsights.mean(Array(bySession.values)) : nil
        }
        return sessions.compactMap { session in
            let ratios = averages.compactMap { exercise, average -> Double? in
                guard average > 0, let top = tops[exercise]?[session.id] else { return nil }
                return top / average
            }
            return ratios.isEmpty ? nil : (session, DeepInsights.mean(ratios))
        }
    }

    /// The night that ended on the morning of `session`'s day, before it started.
    func nightBefore(_ session: TrainingSession) -> SleepNight? {
        sleep.filter {
            calendar.isDate($0.day, inSameDayAs: session.startedAt) && $0.day <= session.startedAt
        }.max { $0.day < $1.day }
    }

    /// The median change in each exercise's best top set, second half of the window
    /// against the first; nil without an exercise trained enough in both halves.
    var strengthChange: Double? {
        let mid = range.start.addingTimeInterval(range.endExclusive.timeIntervalSince(range.start) / 2)
        var halves: [String: (first: [Double], second: [Double])] = [:]
        for session in sessions {
            var tops: [String: Double] = [:]
            for set in session.sets {
                guard let w = set.weightKg, w > 0, set.reps > 0 else { continue }
                tops[set.exerciseId] = max(tops[set.exerciseId] ?? 0, estimatedOneRepMax(w, reps: set.reps))
            }
            for (exercise, top) in tops {
                if session.startedAt < mid { halves[exercise, default: ([], [])].first.append(top) }
                else { halves[exercise, default: ([], [])].second.append(top) }
            }
        }
        let changes = halves.values.compactMap { h -> Double? in
            guard h.first.count >= DeepInsightRules.minSessionsPerHalf,
                  h.second.count >= DeepInsightRules.minSessionsPerHalf,
                  let a = h.first.max(), let b = h.second.max(), a > 0 else { return nil }
            return b / a - 1
        }.sorted()
        guard !changes.isEmpty else { return nil }
        let n = changes.count
        return n % 2 == 1 ? changes[n / 2] : (changes[n / 2 - 1] + changes[n / 2]) / 2
    }

    /// The window cut into seven-day blocks from its start: workouts and mean weight.
    var weeks: [(sessions: Int, meanWeight: Double?)] {
        let count = DeepInsightRules.windowDays / 7
        return (0..<count).map { i in
            let start = calendar.date(byAdding: .day, value: i * 7, to: range.start) ?? range.start
            let end = calendar.date(byAdding: .day, value: 7, to: start) ?? start
            let block = DateRange(start, end)
            let kg = weighIns.filter { block.contains($0.day) }.map(\.kg)
            return (sessions.filter { block.contains($0.startedAt) }.count,
                    kg.isEmpty ? nil : DeepInsights.mean(kg))
        }
    }
}
