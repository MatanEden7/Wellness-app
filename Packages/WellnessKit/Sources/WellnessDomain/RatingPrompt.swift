import Foundation
import WellnessModels

/// L9: when to show Apple's own review sheet (`requestReview`). Only after a good
/// moment, never in the first days after install, never during onboarding or a
/// workout, at most once per app version and `maxPerYear` times a year. iOS adds its
/// own cap on top; this one keeps us well inside it. There is no "do you like us?"
/// pre-prompt (App Store guideline 5.6.1): the system sheet is the only thing shown.
public enum RatingPrompt {

    /// A moment worth asking after.
    public enum Moment: String, Codable, Sendable, CaseIterable {
        /// A finished workout with a new personal best.
        case personalBest
        /// The workout that reached the week's training-days goal.
        case weeklyGoalMet
        /// The 7th day with any log.
        case loggedDaysMilestone
    }

    /// What has been asked so far, kept on the device.
    public struct History: Codable, Equatable, Sendable {
        /// First launch with this feature: the install day for the quiet period.
        public var firstSeenAt: Date?
        /// Every request in the last year, oldest first.
        public var requestedAt: [Date]
        /// The app version the last request was made in.
        public var lastVersion: String?
        /// The logged-days milestone is a one-off: true once it has led to a request.
        public var celebratedLoggedDays: Bool

        public init(firstSeenAt: Date? = nil, requestedAt: [Date] = [], lastVersion: String? = nil,
                    celebratedLoggedDays: Bool = false) {
            self.firstSeenAt = firstSeenAt
            self.requestedAt = requestedAt
            self.lastVersion = lastVersion
            self.celebratedLoggedDays = celebratedLoggedDays
        }
    }

    /// No request in the first days after install.
    public static let quietDays = 3
    /// Our own cap per `yearDays`.
    public static let maxPerYear = 3
    public static let yearDays = 365
    /// Logged days that make the milestone.
    public static let loggedDaysMilestone = 7

    private static let day: TimeInterval = 86_400

    /// Whether `moment` may lead to a request now.
    public static func shouldRequest(
        _ moment: Moment, history: History, version: String, now: Date,
        isOnboarding: Bool, isInWorkout: Bool
    ) -> Bool {
        guard !isOnboarding, !isInWorkout else { return false }
        guard let firstSeen = history.firstSeenAt,
              now.timeIntervalSince(firstSeen) >= Double(quietDays) * day else { return false }
        if moment == .loggedDaysMilestone && history.celebratedLoggedDays { return false }
        if history.lastVersion == version { return false }
        return recent(history.requestedAt, now: now).count < maxPerYear
    }

    /// `history` with a request made at `now` in `version`, and requests older than a
    /// year dropped.
    public static func recording(_ moment: Moment, in history: History, version: String, now: Date) -> History {
        var next = history
        next.requestedAt = recent(history.requestedAt, now: now) + [now]
        next.lastVersion = version
        if moment == .loggedDaysMilestone { next.celebratedLoggedDays = true }
        return next
    }

    /// The moment a just-finished workout makes, if any: a personal best first, then
    /// the session that brought the week's count to the training-days goal (exactly,
    /// so later sessions that week are not new moments).
    public static func workoutMoment(recap: SessionRecap, completedThisWeek: Int, weeklyGoal: Int) -> Moment? {
        if !recap.personalBests.isEmpty { return .personalBest }
        if weeklyGoal > 0 && completedThisWeek == weeklyGoal { return .weeklyGoalMet }
        return nil
    }

    /// Finished sessions in the Sunday-to-Saturday week of `finished`, counting it once
    /// even when `sessions` still holds it unfinished.
    public static func completedInWeek(
        of finished: WorkoutSession, sessions: [WorkoutSession], calendar: Calendar = .wellnessGregorian
    ) -> Int {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: finished.startedAt) else { return 1 }
        let others = sessions.filter {
            $0.id != finished.id && $0.isCompleted && $0.startedAt >= week.start && $0.startedAt < week.end
        }
        return others.count + 1
    }

    /// The milestone moment once `loggedDays` reaches `loggedDaysMilestone`.
    public static func loggedDaysMoment(loggedDays: Int) -> Moment? {
        loggedDays >= loggedDaysMilestone ? .loggedDaysMilestone : nil
    }

    private static func recent(_ dates: [Date], now: Date) -> [Date] {
        dates.filter { now.timeIntervalSince($0) < Double(yearDays) * day }
    }
}

public extension AnalyticsSnapshot {
    /// The local days with any log: a meal, a workout, a night of sleep or a weigh-in.
    func loggedDays(calendar: Calendar = .current) -> Set<Date> {
        var days = Set<Date>()
        for day in nutrition where day.logged {
            days.insert(calendar.startOfDay(for: DateHelpers.intToDate(day.dateInt)))
        }
        for session in sessions { days.insert(calendar.startOfDay(for: session.startedAt)) }
        for night in sleep { days.insert(calendar.startOfDay(for: night.day)) }
        for weighIn in weighIns { days.insert(calendar.startOfDay(for: weighIn.day)) }
        return days
    }
}
