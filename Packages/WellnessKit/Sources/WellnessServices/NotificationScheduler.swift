#if canImport(UserNotifications)
@preconcurrency import UserNotifications
import WellnessModels

public enum NotificationAction: String, Sendable {
    case mealApprove = "meal_approve"
    case mealRemove = "meal_remove"
    case mealSnooze = "meal_snooze"
    case workoutStart = "workout_start"
    case workoutSnooze = "workout_snooze"
    /// "I trained": marks today's occurrence done without opening a session (P2).
    case workoutDone = "workout_done"
    /// Skips today's occurrence only (P2).
    case workoutSkip = "workout_skip"
    case sleepStart = "sleep_start"
    case sleepStop = "sleep_stop"
    case sleepSnooze = "sleep_snooze"
    /// Skips tonight's occurrence only (P2).
    case sleepSkip = "sleep_skip"
    case open
}

/// The slice of `UNUserNotificationCenter` the scheduler uses. The only seam between
/// the notification pipeline and the operating system, so tests can record what would
/// have been scheduled instead of touching the real center (which cannot be reached
/// from a test process).
public protocol NotificationCenterClient: Sendable {
    func add(_ request: UNNotificationRequest) async throws
    func pendingRequestIdentifiers() async -> [String]
    func removePendingRequests(withIdentifiers ids: [String])
    func removeAllPendingRequests()
    func setCategories(_ categories: Set<UNNotificationCategory>)
    func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool
}

/// Production adapter. Holds nothing and asks for `.current()` on each call, so
/// constructing a `NotificationScheduler` never touches the center until a method runs.
public struct SystemNotificationCenter: NotificationCenterClient {
    public init() {}

    private var center: UNUserNotificationCenter { .current() }

    public func add(_ request: UNNotificationRequest) async throws {
        try await center.add(request)
    }

    public func pendingRequestIdentifiers() async -> [String] {
        await center.pendingNotificationRequests().map(\.identifier)
    }

    public func removePendingRequests(withIdentifiers ids: [String]) {
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    public func removeAllPendingRequests() {
        center.removeAllPendingNotificationRequests()
    }

    public func setCategories(_ categories: Set<UNNotificationCategory>) {
        center.setNotificationCategories(categories)
    }

    public func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool {
        try await center.requestAuthorization(options: options)
    }
}

public struct NotificationScheduler: @unchecked Sendable {
    private let center: any NotificationCenterClient
    /// nil = `Calendar.current` at the moment of scheduling (what the app has always
    /// done); tests pass a fixed calendar so trigger components are deterministic.
    private let calendar: Calendar?

    public init(center: any NotificationCenterClient = SystemNotificationCenter(), calendar: Calendar? = nil) {
        self.center = center
        self.calendar = calendar
    }

    // MARK: - Categories

    public static let mealCategoryId = "meal_category"
    public static let workoutCategoryId = "workout_category"
    public static let sleepCategoryId = "sleep_category"
    public static let sleepStopCategoryId = "sleep_stop_category"
    /// No actions; registered so the weekly summary's numbers (weight included)
    /// hide behind the placeholder on a locked screen, like every reminder (SEC-4).
    public static let weeklySummaryCategoryId = "weekly_summary_category"

    /// Built-in copy (the services layer can't reach the WellnessUI catalog); the
    /// app passes `NotificationCategoryCopy.catalog` from WellnessUI instead.
    public func registerCategories(language: AppLanguage = .english) {
        registerCategories(copy: .builtIn(language: language))
    }

    public func registerCategories(copy: NotificationCategoryCopy) {
        // Lock-screen previews would otherwise spell out health activity (SEC-4).
        func category(_ id: String, _ actions: [UNNotificationAction]) -> UNNotificationCategory {
            UNNotificationCategory(
                identifier: id, actions: actions, intentIdentifiers: [],
                hiddenPreviewsBodyPlaceholder: copy.hiddenPreview,
                options: .customDismissAction
            )
        }
        func action(_ id: NotificationAction, _ title: String, _ options: UNNotificationActionOptions = []) -> UNNotificationAction {
            UNNotificationAction(identifier: id.rawValue, title: title, options: options)
        }
        // Background actions (no `.foreground`) run without opening the app, so
        // they work from the Apple Watch and the lock screen: iOS mirrors these
        // categories to a paired Watch, no Watch app needed (P2). Only "Start
        // workout" opens the app: it needs the session screen. The destructive
        // "skip" goes last on each, so the wrist shows the common answer first.
        let meal = category(Self.mealCategoryId, [
            action(.mealApprove, copy.mealDone),
            action(.mealSnooze, copy.snooze10),
            action(.mealRemove, copy.skipToday, [.destructive]),
        ])
        let workout = category(Self.workoutCategoryId, [
            action(.workoutStart, copy.workoutStart, .foreground),
            action(.workoutDone, copy.workoutDone),
            action(.workoutSnooze, copy.snooze10),
            action(.workoutSkip, copy.skipToday, [.destructive]),
        ])
        let sleep = category(Self.sleepCategoryId, [
            action(.sleepStart, copy.sleepStart),
            action(.sleepSnooze, copy.snooze30),
            action(.sleepSkip, copy.skipTonight, [.destructive]),
        ])
        let sleepStop = category(Self.sleepStopCategoryId, [
            action(.sleepStop, copy.sleepStop),
        ])
        let weekly = category(Self.weeklySummaryCategoryId, [])
        center.setCategories([meal, workout, sleep, sleepStop, weekly])
    }

    // MARK: - Permission

    public func requestPermission() async throws -> Bool {
        try await center.requestAuthorization(options: [.alert, .badge, .sound])
    }

    // MARK: - Schedule (single occurrence, non-recurring events)

    /// Fire time can land in the past even though the event itself hasn't
    /// happened yet — the lead time is larger than the remaining time to the
    /// event (NTF-8). Previously this silently dropped the reminder; now it
    /// falls back to firing at the event's own time instead of not firing at
    /// all. Only actually-past events are skipped.
    static func effectiveFireDate(scheduledAt: Date, leadTimeMinutes: Int, now: Date) -> Date? {
        let requested = scheduledAt.addingTimeInterval(-Double(leadTimeMinutes * 60))
        if requested > now { return requested }
        if scheduledAt > now { return scheduledAt }
        return nil
    }

    /// Quiet hours are meant to silence the moment the notification would
    /// actually appear, not the moment the underlying event is scheduled for
    /// (NTF-8 also flagged checking `scheduledAt` instead of the fire date).
    /// Rather than dropping a quiet-hours notification outright, defer it to
    /// the end of the quiet window on the same relative day.
    static func adjustForQuietHours(_ fireDate: Date, prefs: NotificationPrefs, cal: Calendar = .current) -> Date {
        guard prefs.isQuietTime(fireDate, calendar: cal) else { return fireDate }
        var comps = cal.dateComponents([.year, .month, .day], from: fireDate)
        comps.hour = prefs.quietHoursEndHour
        comps.minute = prefs.quietHoursEndMinute
        comps.second = 0
        guard var end = cal.date(from: comps) else { return fireDate }
        if end <= fireDate {
            end = cal.date(byAdding: .day, value: 1, to: end) ?? end
        }
        return end
    }

    public func scheduleEvent(
        _ event: ScheduledEvent,
        leadTimeMinutes: Int = 0,
        soundEnabled: Bool = true,
        language: AppLanguage,
        now: Date = .now
    ) async throws {
        guard let fireDate = Self.effectiveFireDate(
            scheduledAt: event.scheduledAt, leadTimeMinutes: leadTimeMinutes, now: now
        ) else { return }

        try await schedule(
            identifier: Self.occurrenceIdentifier(eventId: event.id, date: LocalDate(event.scheduledAt)),
            fireDate: fireDate,
            title: notificationTitle(for: event.type, eventTitle: event.title, language: language),
            body: notificationBody(for: event.type, eventTitle: event.title, language: language),
            categoryId: categoryId(for: event.type),
            soundEnabled: soundEnabled,
            userInfo: [
                "eventId": event.id,
                "eventType": event.type.rawValue,
                "templateId": event.templateId ?? "",
                "eventTitle": event.title,
            ]
        )
    }

    // MARK: - Schedule (one specific occurrence of a recurring event)

    /// Every request this pipeline owns starts with this prefix, so a
    /// reschedule can cancel exactly those and leave snooze and rest-timer
    /// requests alone (FIX-1).
    public static let occurrencePrefix = "occ_"
    public static let snoozePrefix = "snooze_"

    /// Identifier for one occurrence of an event, so it can be cancelled or
    /// rescheduled independently of the series.
    public static func occurrenceIdentifier(eventId: String, date: LocalDate) -> String {
        "\(occurrencePrefix)\(eventId)_\(date)"
    }

    public func scheduleOccurrence(
        _ event: ScheduledEvent,
        occurrenceDate: LocalDate,
        fireDate: Date,
        soundEnabled: Bool = true,
        language: AppLanguage
    ) async throws {
        try await schedule(
            identifier: Self.occurrenceIdentifier(eventId: event.id, date: occurrenceDate),
            fireDate: fireDate,
            title: notificationTitle(for: event.type, eventTitle: event.title, language: language),
            body: notificationBody(for: event.type, eventTitle: event.title, language: language),
            categoryId: categoryId(for: event.type),
            soundEnabled: soundEnabled,
            userInfo: [
                "eventId": event.id,
                "eventType": event.type.rawValue,
                "templateId": event.templateId ?? "",
                "eventTitle": event.title,
            ]
        )
    }

    private func schedule(
        identifier: String,
        fireDate: Date,
        title: String,
        body: String,
        categoryId: String,
        soundEnabled: Bool,
        userInfo: [String: Any]
    ) async throws {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.categoryIdentifier = categoryId
        content.sound = soundEnabled ? .default : nil
        content.interruptionLevel = .active
        content.userInfo = userInfo

        let comps = (calendar ?? .current).dateComponents(
            [.year, .month, .day, .hour, .minute, .second], from: fireDate
        )
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)

        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        try await center.add(request)
    }

    public func cancelEvent(_ eventId: String) {
        center.removePendingRequests(withIdentifiers: [eventId])
    }

    /// Cancels only the requests this pipeline owns — occurrence requests plus
    /// any legacy request whose identifier is a bare event id — never snooze or
    /// rest-timer requests (FIX-1).
    public func cancelEventRequests(legacyEventIds: Set<String> = []) async {
        let pending = await center.pendingRequestIdentifiers()
        let ids = pending.filter {
            $0.hasPrefix(Self.occurrencePrefix) || legacyEventIds.contains($0)
        }
        guard !ids.isEmpty else { return }
        center.removePendingRequests(withIdentifiers: ids)
    }

    /// Cancels every pending request for one event (occurrences, legacy id and
    /// snoozes) — used when an event is deleted.
    /// The event a request id belongs to: `occ_<event>_<yyyy-MM-dd>` or
    /// `snooze_<event>_<UUID>`. Parsed from the end (the suffix has a fixed shape),
    /// so an event id containing "_" can't swallow another event's requests (TS-5).
    static func eventId(inRequest id: String) -> String? {
        if id.hasPrefix(occurrencePrefix) {
            let rest = id.dropFirst(occurrencePrefix.count)
            guard let cut = rest.lastIndex(of: "_") else { return nil }
            let date = rest[rest.index(after: cut)...]
            guard date.count == 10, date.allSatisfy({ $0.isNumber || $0 == "-" }) else { return nil }
            return String(rest[..<cut])
        }
        if id.hasPrefix(snoozePrefix) {
            let rest = id.dropFirst(snoozePrefix.count)
            // The suffix is a UUID (never contains "_").
            guard let cut = rest.lastIndex(of: "_"), rest.index(after: cut) < rest.endIndex else { return nil }
            return String(rest[..<cut])
        }
        return nil
    }

    public func cancelAllRequests(forEvent eventId: String) async {
        let pending = await center.pendingRequestIdentifiers()
        let ids = pending.filter { $0 == eventId || Self.eventId(inRequest: $0) == eventId }
        guard !ids.isEmpty else { return }
        center.removePendingRequests(withIdentifiers: ids)
    }

    // MARK: - Rest timer

    /// Single slot: a new rest replaces the pending one.
    public static let restEndIdentifier = "rest_end"

    /// A real delayed request, so the rest-over alert arrives even when the app
    /// is suspended (WO-3). Not an event request: `cancelEventRequests` leaves it.
    public func scheduleRestEnd(
        at fireDate: Date, title: String, body: String, soundEnabled: Bool, now: Date = .now
    ) async throws {
        center.removePendingRequests(withIdentifiers: [Self.restEndIdentifier])
        guard fireDate > now else { return }
        try await schedule(
            identifier: Self.restEndIdentifier, fireDate: fireDate,
            title: title, body: body, categoryId: "",
            soundEnabled: soundEnabled, userInfo: [:]
        )
    }

    public func cancelRestEnd() {
        center.removePendingRequests(withIdentifiers: [Self.restEndIdentifier])
    }

    // MARK: - Fasting (Pro, F5)

    /// Single slot: the one running fast's "fast complete" alert.
    public static let fastingEndIdentifier = "fasting_end"

    /// "Your fast is complete" at the fast's target end. Replaces any pending one.
    /// Skipped when the end is already past, or when it falls in Shabbat mode's
    /// window (`quietWindow`): Shabbat mode silences reminders, it doesn't delay them.
    /// Not an event request, so `cancelEventRequests` leaves it.
    public func scheduleFastingEnd(
        at fireDate: Date, title: String, body: String, soundEnabled: Bool,
        quietWindow: WeeklyWindow? = nil, now: Date = .now
    ) async throws {
        center.removePendingRequests(withIdentifiers: [Self.fastingEndIdentifier])
        guard fireDate > now else { return }
        if let quietWindow, quietWindow.contains(fireDate, calendar: calendar ?? .current) { return }
        try await schedule(
            identifier: Self.fastingEndIdentifier, fireDate: fireDate,
            title: title, body: body, categoryId: "",
            soundEnabled: soundEnabled, userInfo: [:]
        )
    }

    public func cancelFastingEnd() {
        center.removePendingRequests(withIdentifiers: [Self.fastingEndIdentifier])
    }

    // MARK: - Weekly summary (W1)

    /// One pending summary at a time: `weekly_<yyyy-MM-dd>` of the Saturday it
    /// sums up. Not an event request, so `cancelEventRequests` leaves it.
    public static let weeklySummaryPrefix = "weekly_"
    /// `userInfo` key carrying a `wellness://` link the tap opens.
    public static let deepLinkKey = "deepLink"

    public static func weeklySummaryIdentifier(week: LocalDate) -> String {
        "\(weeklySummaryPrefix)\(week)"
    }

    /// Replaces any pending weekly summary with this one. Copy comes from the
    /// caller (the UI layer owns the string catalog); a tap opens Analytics.
    public func scheduleWeeklySummary(
        week: LocalDate, at fireDate: Date, title: String, body: String,
        soundEnabled: Bool, now: Date = .now
    ) async throws {
        await cancelWeeklySummary()
        guard fireDate > now else { return }
        try await schedule(
            identifier: Self.weeklySummaryIdentifier(week: week), fireDate: fireDate,
            title: title, body: body, categoryId: Self.weeklySummaryCategoryId,
            soundEnabled: soundEnabled,
            userInfo: [Self.deepLinkKey: WellnessDeepLink.analytics.url.absoluteString]
        )
    }

    public func cancelWeeklySummary() async {
        let ids = await center.pendingRequestIdentifiers().filter { $0.hasPrefix(Self.weeklySummaryPrefix) }
        guard !ids.isEmpty else { return }
        center.removePendingRequests(withIdentifiers: ids)
    }

    /// The link a tapped notification asks to open, if any (the weekly summary's).
    public static func deepLink(in userInfo: [AnyHashable: Any]) -> WellnessDeepLink? {
        guard let raw = userInfo[deepLinkKey] as? String, let url = URL(string: raw) else { return nil }
        return WellnessDeepLink(url: url)
    }

    public func cancelAll() {
        center.removeAllPendingRequests()
    }

    public func pendingCount() async -> Int {
        await center.pendingRequestIdentifiers().count
    }

    // MARK: - Immediate

    public func showImmediate(
        title: String,
        body: String,
        type: EventType,
        soundEnabled: Bool = true,
        categoryId: String? = nil
    ) async throws {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = soundEnabled ? .default : nil
        if let cat = categoryId {
            content.categoryIdentifier = cat
        }

        let request = UNNotificationRequest(
            identifier: UUID().uuidString, content: content, trigger: nil
        )
        try await center.add(request)
    }

    public static let restTimerNotificationId = "rest_timer"

    public func showRestTimerNotification(
        title: String, body: String, soundEnabled: Bool = true
    ) async throws {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = soundEnabled ? .default : nil

        let request = UNNotificationRequest(
            identifier: Self.restTimerNotificationId, content: content, trigger: nil
        )
        try await center.add(request)
    }

    // MARK: - Snooze (NTF-5)

    /// A snooze used to show an immediate "Snoozed" banner and schedule
    /// nothing further, so the reminder effectively vanished. This schedules a
    /// real delayed request, carrying the original event's category/userInfo
    /// forward so its actions (approve/start/stop/snooze again) keep working.
    public func scheduleSnooze(
        eventId: String,
        eventType: EventType,
        eventTitle: String,
        templateId: String?,
        delayMinutes: Int,
        soundEnabled: Bool = true,
        language: AppLanguage,
        quietWindow: WeeklyWindow? = nil,
        now: Date = .now
    ) async throws {
        // Shabbat mode (W2): a snooze that would come back inside the window is
        // dropped, like any other reminder there.
        let delay = max(60, Double(delayMinutes * 60))
        if let quietWindow, quietWindow.contains(now.addingTimeInterval(delay), calendar: calendar ?? .current) {
            return
        }
        let content = UNMutableNotificationContent()
        content.title = notificationTitle(for: eventType, eventTitle: eventTitle, language: language)
        content.body = notificationBody(for: eventType, eventTitle: eventTitle, language: language)
        content.categoryIdentifier = categoryId(for: eventType)
        content.sound = soundEnabled ? .default : nil
        content.interruptionLevel = .active
        content.userInfo = [
            "eventId": eventId,
            "eventType": eventType.rawValue,
            "templateId": templateId ?? "",
            "eventTitle": eventTitle,
        ]

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
        let request = UNNotificationRequest(
            identifier: "\(Self.snoozePrefix)\(eventId)_\(UUID().uuidString)", content: content, trigger: trigger
        )
        try await center.add(request)
    }

    // MARK: - Payload parsing

    public static func parsePayload(_ userInfo: [AnyHashable: Any]) -> (type: EventType, eventId: String, templateId: String?, title: String?)? {
        guard let typeRaw = userInfo["eventType"] as? String,
              let type = EventType(rawValue: typeRaw),
              let eventId = userInfo["eventId"] as? String else { return nil }
        let templateId = userInfo["templateId"] as? String
        let title = userInfo["eventTitle"] as? String
        return (type, eventId, templateId?.isEmpty == true ? nil : templateId, title?.isEmpty == true ? nil : title)
    }

    // MARK: - Helpers

    public static func categoryId(for type: EventType) -> String {
        switch type {
        case .meal: mealCategoryId
        case .workout: workoutCategoryId
        case .sleep: sleepCategoryId
        }
    }

    private func categoryId(for type: EventType) -> String {
        Self.categoryId(for: type)
    }

    /// The services layer can't reach the WellnessUI String Catalog (WellnessUI
    /// depends on WellnessServices, not the reverse), so bilingual notification
    /// copy is threaded explicitly the same way `CalendarScheduleGenerator` and
    /// `ContentLanguageService` already do it, rather than left English-only
    /// (NTF-9).
    private func text(_ english: String, _ hebrew: String, language: AppLanguage) -> String {
        language == .hebrew ? hebrew : english
    }

    private func notificationTitle(for type: EventType, eventTitle: String, language: AppLanguage) -> String {
        switch type {
        case .meal: "🍽️ \(eventTitle)"
        case .workout: text("💪 Workout Time", "💪 זמן להתאמן", language: language)
        case .sleep: text("😴 Time for Sleep", "😴 זמן לישון", language: language)
        }
    }

    private func notificationBody(for type: EventType, eventTitle: String, language: AppLanguage) -> String {
        switch type {
        case .meal: text("Time for \(eventTitle)", "הגיע הזמן ל\(eventTitle)", language: language)
        case .workout: text("Time for \(eventTitle)", "הגיע הזמן ל\(eventTitle)", language: language)
        case .sleep: text(
            "Start winding down for a good night's sleep",
            "זה הזמן להתחיל להירגע לקראת שינה טובה",
            language: language
        )
        }
    }
}
#endif
