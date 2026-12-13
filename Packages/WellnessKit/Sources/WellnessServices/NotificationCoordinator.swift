#if canImport(UserNotifications)
import Foundation
import WellnessModels

/// The single notification pipeline (Improvement #6). Owns scheduling for every
/// `ScheduledEvent`, expanding recurring events into concrete occurrences within
/// iOS's 64-pending-request cap. Meant to be called again wholesale — on launch,
/// on `scenePhase == .active`, after any calendar mutation and on
/// notification-preference change — rather than have callers track individual
/// pending requests.
///
/// A reschedule cancels only the requests this pipeline owns (identifier prefix
/// `occ_`), so pending snoozes and the rest-timer notification survive (FIX-1).
public struct NotificationCoordinator: Sendable {
    private let scheduler: NotificationScheduler
    private let prefsStore: NotificationPreferencesStore
    /// The shown areas (L14): a hidden area's reminders are not scheduled.
    private let areas: @Sendable () -> AreaChoices

    /// iOS silently drops requests past this many pending notifications.
    public static let maxPending = 64
    /// How far ahead to expand recurring occurrences.
    public static let horizonDays = 60
    /// Id of the synthetic daily sleep reminder (GAP-9).
    public static let sleepReminderEventId = "sleep-reminder"

    public init(
        scheduler: NotificationScheduler = NotificationScheduler(),
        prefsStore: NotificationPreferencesStore = NotificationPreferencesStore(),
        areas: @escaping @Sendable () -> AreaChoices = { AreaChoices.effective(stored: Preferences().areaChoices) }
    ) {
        self.scheduler = scheduler
        self.prefsStore = prefsStore
        self.areas = areas
    }

    /// The areas reminders are built for now, so a caller can tell whether they changed.
    public func currentAreas() -> AreaChoices { areas() }

    /// Drops every pending request for one event (occurrences, legacy id and
    /// any snoozes) — used when the event is deleted (NTF-7).
    public func cancel(forEvent eventId: String) async {
        await scheduler.cancelAllRequests(forEvent: eventId)
    }

    /// Drops every pending request this pipeline owns — used when all data is
    /// deleted (NTF-7).
    /// The saved reminder preferences, so a caller can tell whether they changed.
    public func currentPrefs() -> NotificationPrefs { prefsStore.load() }

    public func cancelAllEventRequests() async {
        await scheduler.cancelEventRequests()
    }

    public struct Occurrence: Sendable {
        public let event: ScheduledEvent
        public let day: LocalDate
        public let fireDate: Date
    }

    /// Cancels this pipeline's pending requests and reschedules from scratch
    /// against the current events, per-occurrence state and preferences.
    /// `language` is required so no caller silently schedules English copy
    /// (FIX-3).
    @discardableResult
    public func rescheduleAll(
        events: [ScheduledEvent],
        occurrences state: [EventOccurrence],
        language: AppLanguage,
        now: Date = .now,
        cal: Calendar = .wellnessGregorian
    ) async -> Int {
        await scheduler.cancelEventRequests(legacyEventIds: Set(events.map(\.id)))
        let prefs = prefsStore.load()
        let planned = Self.expand(
            events: events, occurrences: state, prefs: prefs, areas: areas(),
            language: language, now: now, cal: cal
        )
        .sorted { $0.fireDate < $1.fireDate }
        .prefix(Self.maxPending)

        var scheduled = 0
        for occ in planned {
            do {
                try await scheduler.scheduleOccurrence(
                    occ.event, occurrenceDate: occ.day, fireDate: occ.fireDate,
                    soundEnabled: prefs.soundEnabled, language: language
                )
                scheduled += 1
            } catch {
                Log.notifications.error("schedule failed: \(error.localizedDescription, privacy: .public)")
            }
        }
        return scheduled
    }

    // MARK: - Weekly summary (W1)

    /// Saturday 21:00: after Shabbat ends for most of the year.
    public static let weeklySummaryHour = 21

    public struct WeeklySummarySlot: Equatable, Sendable {
        /// The Saturday whose week the summary covers.
        public let saturday: LocalDate
        public let fireDate: Date
    }

    /// The next weekly summary strictly after `now`: Saturday 21:00, moved to the
    /// end of quiet hours if they cover it, and never inside the Shabbat window
    /// (a later end of Shabbat moves it to that end). nil when the summary is off.
    public static func nextWeeklySummary(
        after now: Date, prefs: NotificationPrefs, cal: Calendar = .wellnessGregorian
    ) -> WeeklySummarySlot? {
        guard prefs.weeklySummaryEnabled else { return nil }
        var match = DateComponents()
        match.weekday = 7; match.hour = weeklySummaryHour; match.minute = 0; match.second = 0
        guard let saturday = cal.nextDate(
            after: now, matching: match, matchingPolicy: .nextTime, direction: .forward
        ) else { return nil }
        // Every adjustment below only moves the time later, so it stays after `now`.
        var fire = saturday
        if prefs.shabbatModeEnabled {
            fire = prefs.shabbatWindow.firstMomentOutside(after: fire, calendar: cal)
        }
        fire = NotificationScheduler.adjustForQuietHours(fire, prefs: prefs, cal: cal)
        if prefs.isShabbatTime(fire, calendar: cal) {
            fire = prefs.shabbatWindow.firstMomentOutside(after: fire, calendar: cal)
        }
        return WeeklySummarySlot(saturday: LocalDate(saturday, calendar: cal), fireDate: fire)
    }

    /// The next weekly summary slot under the saved preferences; nil when it is off.
    public func nextWeeklySummary(now: Date = .now, cal: Calendar = .wellnessGregorian) -> WeeklySummarySlot? {
        Self.nextWeeklySummary(after: now, prefs: prefsStore.load(), cal: cal)
    }

    /// Replaces the pending weekly summary with `copy` at `slot`, or leaves none
    /// pending when either is nil (summary off, or a week with too little to say).
    /// Returns whether one was scheduled.
    @discardableResult
    public func scheduleWeeklySummary(
        _ slot: WeeklySummarySlot?, title: String?, body: String?, now: Date = .now
    ) async -> Bool {
        guard let slot, let title, let body else {
            await scheduler.cancelWeeklySummary()
            return false
        }
        do {
            try await scheduler.scheduleWeeklySummary(
                week: slot.saturday, at: slot.fireDate, title: title, body: body,
                soundEnabled: prefsStore.load().soundEnabled, now: now
            )
            return true
        } catch {
            Log.notifications.error("weekly summary failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    /// Pure expansion, exposed for testing: which occurrences within the horizon
    /// should fire and when, honoring per-type enablement, lead time, quiet hours,
    /// Shabbat mode and per-occurrence completion/skip records — without touching
    /// `UNUserNotificationCenter`. A hidden area (L14) is quiet: none of its
    /// reminders are planned, and with the schedule hidden no event reminders at all.
    public static func expand(
        events: [ScheduledEvent],
        occurrences state: [EventOccurrence] = [],
        prefs: NotificationPrefs,
        areas: AreaChoices = .allOn,
        language: AppLanguage,
        now: Date,
        cal: Calendar = .wellnessGregorian,
        horizonDays: Int = horizonDays
    ) -> [Occurrence] {
        var all = events
        // GAP-9: the sleep reminder time drives a daily reminder unless the user
        // already has a sleep event on the calendar (which then owns it, so the
        // two never double up).
        if prefs.sleepEnabled, areas.remindsSleepDaily, !events.contains(where: { $0.type == .sleep }) {
            var c = cal.dateComponents([.year, .month, .day], from: now)
            c.hour = prefs.sleepReminderHour; c.minute = prefs.sleepReminderMinute
            if let at = cal.date(from: c) {
                all.append(ScheduledEvent(
                    id: sleepReminderEventId,
                    title: language == .hebrew ? "שינה" : "Sleep",
                    type: .sleep, scheduledAt: at, recurrenceType: .daily
                ))
            }
        }

        let blocked = Set(state.filter { $0.isCompleted || $0.status == .skipped }.map(\.id))
        var results: [Occurrence] = []
        let today = LocalDate(now, calendar: cal)

        for event in all {
            guard event.status == .planned || event.status == .active else { continue }
            guard prefs.isEnabled(for: event.type) else { continue }
            // The synthetic daily sleep reminder belongs to Settings, not the schedule.
            if event.id == sleepReminderEventId {
                guard areas.remindsSleepDaily else { continue }
            } else {
                guard areas.remindsFor(event.type) else { continue }
            }
            let lead = prefs.leadTime(for: event.type)

            for offset in 0...horizonDays {
                let day = today.adding(days: offset, calendar: cal)
                guard RecurrenceMatcher.occurs(event, on: day, calendar: cal) else { continue }
                guard !blocked.contains(EventOccurrence.key(eventId: event.id, date: day)) else { continue }
                guard let at = RecurrenceMatcher.startDate(of: event, on: day, calendar: cal),
                      let fire = NotificationScheduler.effectiveFireDate(scheduledAt: at, leadTimeMinutes: lead, now: now)
                else { continue }
                let adjusted = NotificationScheduler.adjustForQuietHours(fire, prefs: prefs, cal: cal)
                // Shabbat mode (W2): a reminder that would appear inside the window
                // is skipped, not delayed — whether it lands there on its own or
                // quiet hours pushed it in.
                if prefs.isShabbatTime(fire, calendar: cal) || prefs.isShabbatTime(adjusted, calendar: cal) {
                    continue
                }
                results.append(Occurrence(event: event, day: day, fireDate: adjusted))
            }
        }
        return results
    }
}
#endif
