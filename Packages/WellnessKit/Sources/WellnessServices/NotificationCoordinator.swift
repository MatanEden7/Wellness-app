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

    /// iOS silently drops requests past this many pending notifications.
    public static let maxPending = 64
    /// How far ahead to expand recurring occurrences.
    public static let horizonDays = 60
    /// Id of the synthetic daily sleep reminder (GAP-9).
    public static let sleepReminderEventId = "sleep-reminder"

    public init(
        scheduler: NotificationScheduler = NotificationScheduler(),
        prefsStore: NotificationPreferencesStore = NotificationPreferencesStore()
    ) {
        self.scheduler = scheduler
        self.prefsStore = prefsStore
    }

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
            events: events, occurrences: state, prefs: prefs, language: language, now: now, cal: cal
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

    /// Pure expansion, exposed for testing: which occurrences within the horizon
    /// should fire and when, honoring per-type enablement, lead time, quiet hours
    /// and per-occurrence completion/skip records — without touching
    /// `UNUserNotificationCenter`.
    public static func expand(
        events: [ScheduledEvent],
        occurrences state: [EventOccurrence] = [],
        prefs: NotificationPrefs,
        language: AppLanguage,
        now: Date,
        cal: Calendar = .wellnessGregorian,
        horizonDays: Int = horizonDays
    ) -> [Occurrence] {
        var all = events
        // GAP-9: the sleep reminder time drives a daily reminder unless the user
        // already has a sleep event on the calendar (which then owns it, so the
        // two never double up).
        if prefs.sleepEnabled, !events.contains(where: { $0.type == .sleep }) {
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
            let lead = prefs.leadTime(for: event.type)

            for offset in 0...horizonDays {
                let day = today.adding(days: offset, calendar: cal)
                guard RecurrenceMatcher.occurs(event, on: day, calendar: cal) else { continue }
                guard !blocked.contains(EventOccurrence.key(eventId: event.id, date: day)) else { continue }
                guard let at = RecurrenceMatcher.startDate(of: event, on: day, calendar: cal),
                      let fire = NotificationScheduler.effectiveFireDate(scheduledAt: at, leadTimeMinutes: lead, now: now)
                else { continue }
                let adjusted = NotificationScheduler.adjustForQuietHours(fire, prefs: prefs, cal: cal)
                results.append(Occurrence(event: event, day: day, fireDate: adjusted))
            }
        }
        return results
    }
}
#endif
