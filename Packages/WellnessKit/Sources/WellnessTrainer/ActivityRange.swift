import Foundation

/// The window a coach is looking at on a client's detail screen.
///
/// Presets are **trailing windows**, not calendar periods: "last week" means the
/// last seven days, not Sunday-to-today. A coach opening a client on a Monday
/// wants the week behind them, and a calendar week would show one day and call
/// it a week.
public enum ActivityRange: Hashable, Sendable {
    case day
    case week
    case month
    case year
    case custom(start: Date, end: Date)

    /// What the screen opens on. A week is long enough to be a real signal and
    /// short enough to still be actionable.
    public static let `default` = ActivityRange.week

    public static let presets: [ActivityRange] = [.day, .week, .month, .year]

    public var isCustom: Bool {
        if case .custom = self { return true }
        return false
    }

    /// The interval covered, ending now for presets.
    ///
    /// Both ends are day-aligned in the given calendar so a range never slices a
    /// day in half — a workout logged this morning belongs to today whichever
    /// hour the coach happens to open the app.
    public func interval(now: Date = .now, calendar: Calendar = .autoupdatingCurrent) -> DateInterval {
        var cal = calendar
        cal.timeZone = calendar.timeZone
        let endOfToday = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now))!

        switch self {
        case .day:
            return DateInterval(start: cal.startOfDay(for: now), end: endOfToday)
        case .week:
            return DateInterval(
                start: cal.date(byAdding: .day, value: -6, to: cal.startOfDay(for: now))!,
                end: endOfToday
            )
        case .month:
            return DateInterval(
                start: cal.date(byAdding: .day, value: -29, to: cal.startOfDay(for: now))!,
                end: endOfToday
            )
        case .year:
            return DateInterval(
                start: cal.date(byAdding: .day, value: -364, to: cal.startOfDay(for: now))!,
                end: endOfToday
            )
        case let .custom(start, end):
            // Tolerate a backwards range rather than trapping — a date picker
            // can easily produce one mid-edit.
            let lower = min(start, end)
            let upper = max(start, end)
            return DateInterval(
                start: cal.startOfDay(for: lower),
                end: cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: upper))!
            )
        }
    }

    public func contains(_ date: Date, now: Date = .now, calendar: Calendar = .autoupdatingCurrent) -> Bool {
        interval(now: now, calendar: calendar).containsHalfOpen(date)
    }
}

public extension ClientActivity {
    /// The same activity, restricted to a window — **all of it**, upcoming work
    /// included.
    ///
    /// An earlier version exempted upcoming items on the theory that they are
    /// the plan rather than a metric. That was wrong: a period filter that
    /// quietly keeps future rows is not a period filter, and the plan ahead is
    /// already reachable from the client's plan screen. To see upcoming work,
    /// pick a custom range whose end is in the future.
    func filtered(
        to range: ActivityRange, now: Date = .now, calendar: Calendar = .autoupdatingCurrent
    ) -> ClientActivity {
        let interval = range.interval(now: now, calendar: calendar)
        return ClientActivity(items: items.filter { interval.containsHalfOpen($0.date) })
    }

    /// Adherence over a window. Distinct from `adherence()`, which covers
    /// everything — a coach filtering to last week must see last week's number,
    /// or the list and the metric contradict each other. Weigh-ins are not
    /// adherence (§8). Day counting follows `calendar`'s time zone — pass the
    /// trainee's calendar, not the trainer's.
    func adherence(
        in range: ActivityRange, now: Date = .now, calendar: Calendar = .autoupdatingCurrent
    ) -> Adherence {
        let scoped = filtered(to: range, now: now, calendar: calendar)
        let assigned = scoped.items.filter {
            Self.adherenceKinds.contains($0.kind)
                && ($0.status == .completed || $0.status == .missed)
        }
        return Adherence(
            assigned: assigned.count,
            completed: assigned.filter { $0.status == .completed }.count,
            // Staleness is a property of the client, not of the window: a client
            // silent for nine days is still silent when you filter to today.
            daysSinceLastLog: daysSinceLastLog(now: now, timeZone: calendar.timeZone)
        )
    }
}
