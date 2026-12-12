import Foundation
import WellnessModels

/// A window that repeats every week, set by weekday and wall-clock time — Shabbat
/// mode's "Friday 16:00 → Saturday 20:00" (W2). Weekdays use `Calendar`'s numbering
/// (1 = Sunday … 7 = Saturday). Membership is decided on the local wall clock, so a
/// daylight-saving change moves nothing: Friday 16:00 stays Friday 16:00. A window
/// whose end is before its start wraps through the end of the week.
public struct WeeklyWindow: Equatable, Sendable {
    public var startWeekday: Int
    public var startHour: Int
    public var startMinute: Int
    public var endWeekday: Int
    public var endHour: Int
    public var endMinute: Int

    public init(startWeekday: Int, startHour: Int, startMinute: Int, endWeekday: Int, endHour: Int, endMinute: Int) {
        self.startWeekday = startWeekday
        self.startHour = startHour
        self.startMinute = startMinute
        self.endWeekday = endWeekday
        self.endHour = endHour
        self.endMinute = endMinute
    }

    /// Friday 16:00 → Saturday 20:00, the default Shabbat window.
    public static let shabbatDefault = WeeklyWindow(
        startWeekday: 6, startHour: 16, startMinute: 0, endWeekday: 7, endHour: 20, endMinute: 0
    )

    static let minutesPerWeek = 7 * 24 * 60

    static func minuteOfWeek(weekday: Int, hour: Int, minute: Int) -> Int {
        let wd = min(max(weekday, 1), 7)
        return (wd - 1) * 24 * 60 + min(max(hour, 0), 23) * 60 + min(max(minute, 0), 59)
    }

    var startMinuteOfWeek: Int { Self.minuteOfWeek(weekday: startWeekday, hour: startHour, minute: startMinute) }
    var endMinuteOfWeek: Int { Self.minuteOfWeek(weekday: endWeekday, hour: endHour, minute: endMinute) }

    /// Length of the window; 0 when start and end are the same moment (an empty window).
    public var durationMinutes: Int {
        (endMinuteOfWeek - startMinuteOfWeek + Self.minutesPerWeek) % Self.minutesPerWeek
    }

    public func contains(_ date: Date, calendar: Calendar = .current) -> Bool {
        let c = calendar.dateComponents([.weekday, .hour, .minute], from: date)
        guard let wd = c.weekday, let h = c.hour, let m = c.minute else { return false }
        let now = Self.minuteOfWeek(weekday: wd, hour: h, minute: m)
        let start = startMinuteOfWeek, end = endMinuteOfWeek
        if start == end { return false }
        if start < end { return now >= start && now < end }
        return now >= start || now < end
    }

    /// The first moment at or after `date` that is outside the window: `date` itself
    /// when it is already outside, otherwise the window's end on the local wall clock.
    public func firstMomentOutside(after date: Date, calendar: Calendar = .current) -> Date {
        guard contains(date, calendar: calendar) else { return date }
        var match = DateComponents()
        match.weekday = endWeekday; match.hour = endHour; match.minute = endMinute; match.second = 0
        return calendar.nextDate(
            after: date, matching: match, matchingPolicy: .nextTime, direction: .forward
        ) ?? date
    }
}

public struct NotificationPrefs: Equatable, Sendable {
    public var mealsEnabled: Bool
    public var workoutsEnabled: Bool
    public var sleepEnabled: Bool
    public var mealLeadTime: Int
    public var workoutLeadTime: Int
    public var sleepLeadTime: Int
    public var sleepGoalHours: Double
    public var sleepReminderHour: Int
    public var sleepReminderMinute: Int
    public var quietHoursEnabled: Bool
    public var quietHoursStartHour: Int
    public var quietHoursStartMinute: Int
    public var quietHoursEndHour: Int
    public var quietHoursEndMinute: Int
    public var soundEnabled: Bool
    public var vibrationEnabled: Bool
    /// Shabbat mode (W2): off by default. Reminders that would appear inside
    /// `shabbatWindow` are skipped, not delayed.
    public var shabbatModeEnabled: Bool
    public var shabbatWindow: WeeklyWindow
    /// The weekly summary (W1): on by default.
    public var weeklySummaryEnabled: Bool

    public init(
        mealsEnabled: Bool = true,
        workoutsEnabled: Bool = true,
        sleepEnabled: Bool = true,
        mealLeadTime: Int = 0,
        workoutLeadTime: Int = 0,
        sleepLeadTime: Int = 0,
        sleepGoalHours: Double = 8.0,
        sleepReminderHour: Int = 22,
        sleepReminderMinute: Int = 0,
        quietHoursEnabled: Bool = false,
        quietHoursStartHour: Int = 22,
        quietHoursStartMinute: Int = 0,
        quietHoursEndHour: Int = 7,
        quietHoursEndMinute: Int = 0,
        soundEnabled: Bool = true,
        vibrationEnabled: Bool = true,
        shabbatModeEnabled: Bool = false,
        shabbatWindow: WeeklyWindow = .shabbatDefault,
        weeklySummaryEnabled: Bool = true
    ) {
        self.mealsEnabled = mealsEnabled
        self.workoutsEnabled = workoutsEnabled
        self.sleepEnabled = sleepEnabled
        self.mealLeadTime = mealLeadTime
        self.workoutLeadTime = workoutLeadTime
        self.sleepLeadTime = sleepLeadTime
        self.sleepGoalHours = sleepGoalHours
        self.sleepReminderHour = sleepReminderHour
        self.sleepReminderMinute = sleepReminderMinute
        self.quietHoursEnabled = quietHoursEnabled
        self.quietHoursStartHour = quietHoursStartHour
        self.quietHoursStartMinute = quietHoursStartMinute
        self.quietHoursEndHour = quietHoursEndHour
        self.quietHoursEndMinute = quietHoursEndMinute
        self.soundEnabled = soundEnabled
        self.vibrationEnabled = vibrationEnabled
        self.shabbatModeEnabled = shabbatModeEnabled
        self.shabbatWindow = shabbatWindow
        self.weeklySummaryEnabled = weeklySummaryEnabled
    }

    /// Whether a reminder at `date` falls inside Shabbat mode's window.
    public func isShabbatTime(_ date: Date, calendar: Calendar = .current) -> Bool {
        shabbatModeEnabled && shabbatWindow.contains(date, calendar: calendar)
    }

    public func isQuietTime(_ date: Date, calendar cal: Calendar = .current) -> Bool {
        guard quietHoursEnabled else { return false }
        let current = cal.component(.hour, from: date) * 60 + cal.component(.minute, from: date)
        let start = quietHoursStartHour * 60 + quietHoursStartMinute
        let end = quietHoursEndHour * 60 + quietHoursEndMinute
        if start < end { return current >= start && current < end }
        return current >= start || current < end
    }

    public func leadTime(for type: EventType) -> Int {
        switch type {
        case .meal: mealLeadTime
        case .workout: workoutLeadTime
        case .sleep: sleepLeadTime
        }
    }

    public func isEnabled(for type: EventType) -> Bool {
        switch type {
        case .meal: mealsEnabled
        case .workout: workoutsEnabled
        case .sleep: sleepEnabled
        }
    }
}

public final class NotificationPreferencesStore: @unchecked Sendable {
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    private enum Key {
        static let mealsEnabled = "notif_meals_enabled"
        static let workoutsEnabled = "notif_workouts_enabled"
        static let sleepEnabled = "notif_sleep_enabled"
        static let mealLeadTime = "notif_meal_lead_time"
        static let workoutLeadTime = "notif_workout_lead_time"
        static let sleepLeadTime = "notif_sleep_lead_time"
        static let sleepGoalHours = "notif_sleep_goal_hours"
        static let sleepReminderHour = "notif_sleep_reminder_hour"
        static let sleepReminderMinute = "notif_sleep_reminder_minute"
        static let quietHoursEnabled = "notif_quiet_hours_enabled"
        static let quietHoursStartHour = "notif_quiet_hours_start_hour"
        static let quietHoursStartMinute = "notif_quiet_hours_start_minute"
        static let quietHoursEndHour = "notif_quiet_hours_end_hour"
        static let quietHoursEndMinute = "notif_quiet_hours_end_minute"
        static let soundEnabled = "notif_sound_enabled"
        static let vibrationEnabled = "notif_vibration_enabled"
        static let shabbatModeEnabled = "notif_shabbat_mode_enabled"
        static let shabbatStartWeekday = "notif_shabbat_start_weekday"
        static let shabbatStartHour = "notif_shabbat_start_hour"
        static let shabbatStartMinute = "notif_shabbat_start_minute"
        static let shabbatEndWeekday = "notif_shabbat_end_weekday"
        static let shabbatEndHour = "notif_shabbat_end_hour"
        static let shabbatEndMinute = "notif_shabbat_end_minute"
        static let weeklySummaryEnabled = "notif_weekly_summary_enabled"
    }

    private func int(_ key: String, _ fallback: Int, in range: ClosedRange<Int>) -> Int {
        guard let v = defaults.object(forKey: key) as? Int, range.contains(v) else { return fallback }
        return v
    }

    public func load() -> NotificationPrefs {
        NotificationPrefs(
            mealsEnabled: defaults.object(forKey: Key.mealsEnabled) as? Bool ?? true,
            workoutsEnabled: defaults.object(forKey: Key.workoutsEnabled) as? Bool ?? true,
            sleepEnabled: defaults.object(forKey: Key.sleepEnabled) as? Bool ?? true,
            mealLeadTime: defaults.object(forKey: Key.mealLeadTime) as? Int ?? 0,
            workoutLeadTime: defaults.object(forKey: Key.workoutLeadTime) as? Int ?? 0,
            sleepLeadTime: defaults.object(forKey: Key.sleepLeadTime) as? Int ?? 0,
            sleepGoalHours: defaults.object(forKey: Key.sleepGoalHours) as? Double ?? 8.0,
            sleepReminderHour: defaults.object(forKey: Key.sleepReminderHour) as? Int ?? 22,
            sleepReminderMinute: defaults.object(forKey: Key.sleepReminderMinute) as? Int ?? 0,
            quietHoursEnabled: defaults.object(forKey: Key.quietHoursEnabled) as? Bool ?? false,
            quietHoursStartHour: defaults.object(forKey: Key.quietHoursStartHour) as? Int ?? 22,
            quietHoursStartMinute: defaults.object(forKey: Key.quietHoursStartMinute) as? Int ?? 0,
            quietHoursEndHour: defaults.object(forKey: Key.quietHoursEndHour) as? Int ?? 7,
            quietHoursEndMinute: defaults.object(forKey: Key.quietHoursEndMinute) as? Int ?? 0,
            soundEnabled: defaults.object(forKey: Key.soundEnabled) as? Bool ?? true,
            vibrationEnabled: defaults.object(forKey: Key.vibrationEnabled) as? Bool ?? true,
            shabbatModeEnabled: defaults.object(forKey: Key.shabbatModeEnabled) as? Bool ?? false,
            shabbatWindow: WeeklyWindow(
                startWeekday: int(Key.shabbatStartWeekday, WeeklyWindow.shabbatDefault.startWeekday, in: 1...7),
                startHour: int(Key.shabbatStartHour, WeeklyWindow.shabbatDefault.startHour, in: 0...23),
                startMinute: int(Key.shabbatStartMinute, WeeklyWindow.shabbatDefault.startMinute, in: 0...59),
                endWeekday: int(Key.shabbatEndWeekday, WeeklyWindow.shabbatDefault.endWeekday, in: 1...7),
                endHour: int(Key.shabbatEndHour, WeeklyWindow.shabbatDefault.endHour, in: 0...23),
                endMinute: int(Key.shabbatEndMinute, WeeklyWindow.shabbatDefault.endMinute, in: 0...59)
            ),
            weeklySummaryEnabled: defaults.object(forKey: Key.weeklySummaryEnabled) as? Bool ?? true
        )
    }

    public func save(_ prefs: NotificationPrefs) {
        defaults.set(prefs.mealsEnabled, forKey: Key.mealsEnabled)
        defaults.set(prefs.workoutsEnabled, forKey: Key.workoutsEnabled)
        defaults.set(prefs.sleepEnabled, forKey: Key.sleepEnabled)
        defaults.set(prefs.mealLeadTime, forKey: Key.mealLeadTime)
        defaults.set(prefs.workoutLeadTime, forKey: Key.workoutLeadTime)
        defaults.set(prefs.sleepLeadTime, forKey: Key.sleepLeadTime)
        defaults.set(prefs.sleepGoalHours, forKey: Key.sleepGoalHours)
        defaults.set(prefs.sleepReminderHour, forKey: Key.sleepReminderHour)
        defaults.set(prefs.sleepReminderMinute, forKey: Key.sleepReminderMinute)
        defaults.set(prefs.quietHoursEnabled, forKey: Key.quietHoursEnabled)
        defaults.set(prefs.quietHoursStartHour, forKey: Key.quietHoursStartHour)
        defaults.set(prefs.quietHoursStartMinute, forKey: Key.quietHoursStartMinute)
        defaults.set(prefs.quietHoursEndHour, forKey: Key.quietHoursEndHour)
        defaults.set(prefs.quietHoursEndMinute, forKey: Key.quietHoursEndMinute)
        defaults.set(prefs.soundEnabled, forKey: Key.soundEnabled)
        defaults.set(prefs.vibrationEnabled, forKey: Key.vibrationEnabled)
        defaults.set(prefs.shabbatModeEnabled, forKey: Key.shabbatModeEnabled)
        defaults.set(prefs.shabbatWindow.startWeekday, forKey: Key.shabbatStartWeekday)
        defaults.set(prefs.shabbatWindow.startHour, forKey: Key.shabbatStartHour)
        defaults.set(prefs.shabbatWindow.startMinute, forKey: Key.shabbatStartMinute)
        defaults.set(prefs.shabbatWindow.endWeekday, forKey: Key.shabbatEndWeekday)
        defaults.set(prefs.shabbatWindow.endHour, forKey: Key.shabbatEndHour)
        defaults.set(prefs.shabbatWindow.endMinute, forKey: Key.shabbatEndMinute)
        defaults.set(prefs.weeklySummaryEnabled, forKey: Key.weeklySummaryEnabled)
    }
}
