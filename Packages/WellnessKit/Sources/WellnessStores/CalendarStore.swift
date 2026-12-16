import Foundation
import Observation
import WellnessModels
import WellnessDomain
import WellnessPersistence
import WellnessServices

@MainActor @Observable
public final class CalendarFeatureStore {
    public private(set) var events: [ScheduledEvent] = []
    public private(set) var occurrenceRecords: [EventOccurrence] = [] {
        didSet { recordsByKey = Dictionary(occurrenceRecords.map { ($0.id, $0) }, uniquingKeysWith: { $1 }) }
    }
    /// Built once per change, not on every read (it was rebuilt from every record
    /// ever on each `eventsForDate` call: PERF-3).
    @ObservationIgnored private var recordsByKey: [String: EventOccurrence] = [:]
    /// What the last full reschedule was built from; an unchanged foreground skips it.
    @ObservationIgnored private var lastScheduledInputs: ScheduleInputs?
    /// The earliest day whose records are loaded; every record on or after it is
    /// in `occurrenceRecords` (BR-4). nil before the first load.
    public private(set) var recordsFrom: LocalDate?
    /// A page of older records on its way, from this day.
    @ObservationIgnored private var pagingFrom: LocalDate?
    /// What was actually logged, by day, for the loaded window (CAL-20).
    public private(set) var history: [LocalDate: [CalendarLog]] = [:]
    public private(set) var isLoading = false
    /// Set when a load or save failed; the UI surfaces it and clears it (ARC-7).
    public var errorMessage: String?

    private let store: any ScheduledEventStore
    private let occurrenceStore: any EventOccurrenceStore
    private let coordinator: NotificationCoordinator?
    private let languageProvider: @MainActor () -> AppLanguage
    private let now: @Sendable () -> Date
    private let historySource: CalendarHistorySource?

    /// Bumped whenever `events`/`occurrenceRecords` change, invalidating the
    /// cached month map (PERF-3).
    private var dataVersion = 0
    @ObservationIgnored private var monthCache: (month: LocalDate, version: Int, map: [LocalDate: [ScheduledEvent]])?

    public init(
        store: any ScheduledEventStore,
        occurrenceStore: any EventOccurrenceStore,
        coordinator: NotificationCoordinator? = nil,
        language: @escaping @MainActor () -> AppLanguage = { Preferences().contentLanguage },
        now: @escaping @Sendable () -> Date = { Date() },
        history: CalendarHistorySource? = nil
    ) {
        self.historySource = history
        self.store = store
        // Required (TS-6): a silent in-memory fallback lost every completion on relaunch.
        self.occurrenceStore = occurrenceStore
        self.coordinator = coordinator
        self.languageProvider = language
        self.now = now
    }

    public func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            events = try await store.allScheduledEvents()
            // A window, not every record ever (BR-4): the launch cost stays flat as the
            // history grows. Older months page in when they're shown. A reload after a
            // change keeps whatever was paged in already.
            let window = Self.windowStart(today: LocalDate(now(), calendar: .wellnessGregorian))
            let from = min(recordsFrom ?? window, window)
            occurrenceRecords = try await occurrenceStore.eventOccurrences(from: from, before: nil)
            recordsFrom = from
            dataVersion += 1
        } catch {
            fail("load", error)
        }
    }

    /// Where the launch window starts: the first of last month, less a week, so this
    /// month's and last month's grids (with their edge days), the week strip and Home
    /// show without paging.
    public static func windowStart(today: LocalDate) -> LocalDate {
        let cal = Calendar.wellnessGregorian
        let thisMonth = LocalDate(year: today.year, month: today.month, day: 1).startOfDay(calendar: cal)
        let lastMonth = cal.date(byAdding: .month, value: -1, to: thisMonth) ?? thisMonth
        return LocalDate(lastMonth, calendar: cal).adding(days: -7, calendar: cal)
    }

    /// Loads the records from `day` up to what's loaded already (BR-4). Nothing to do
    /// when `day` is inside the loaded range, or before the first load.
    public func loadRecords(from day: LocalDate) async {
        guard let loaded = recordsFrom, day < loaded else { return }
        do {
            let older = try await occurrenceStore.eventOccurrences(from: day, before: loaded)
            // Another page or a reload may have moved on meanwhile.
            guard let current = recordsFrom, day < current else { return }
            let have = Set(occurrenceRecords.map(\.id))
            occurrenceRecords = older.filter { !have.contains($0.id) && $0.date < current } + occurrenceRecords
            recordsFrom = day
            dataVersion += 1
        } catch {
            fail("records", error)
        }
    }

    /// A read reached before the loaded records: fetch them and redraw (the reading
    /// methods are synchronous). The calendar pages ahead in `loadHistory(around:)`.
    private func pageIfNeeded(from day: LocalDate) {
        guard let loaded = recordsFrom, day < loaded else { return }
        if let pending = pagingFrom, pending <= day { return }
        pagingFrom = day
        Task { [weak self] in
            await self?.loadRecords(from: day)
            if self?.pagingFrom == day { self?.pagingFrom = nil }
        }
    }

    // MARK: - Reading


    /// The event as it appears on `day`: one copy per event whose rule lands on
    /// that day, with `status`/`completedAt` reflecting *that day's* occurrence
    /// (CAL-2), skipped occurrences omitted (CAL-3). Not de-duplicated by
    /// type/title: two different events sharing a title are both real (CAL-4).
    private func occurrences(on day: LocalDate, records: [String: EventOccurrence], cal: Calendar) -> [ScheduledEvent] {
        let today = LocalDate(now(), calendar: cal)
        let loggedFrom = Set((history[day] ?? []).compactMap(\.sourceEventId))
        let list = events.compactMap { event -> ScheduledEvent? in
            guard RecurrenceMatcher.occurs(event, on: day, calendar: cal) else { return nil }
            let record = records[EventOccurrence.key(eventId: event.id, date: day)]
            if record?.status == .skipped { return nil }
            var copy = event
            if record?.isCompleted == true || loggedFrom.contains(event.id)
                || (event.recurrenceType == .none && event.status == .completed) {
                // Done: ticked, linked to a log, or a log was made from it (CAL-20).
                copy.status = .completed
                copy.completedAt = event.completedAt ?? day.startOfDay(calendar: cal)
            } else {
                // A day that has passed without it is missed, not still planned (CAL-21).
                copy.status = day < today ? .missed : .planned
                copy.completedAt = nil
            }
            return copy
        }
        return list.sorted {
            let a = cal.dateComponents([.hour, .minute], from: $0.scheduledAt)
            let b = cal.dateComponents([.hour, .minute], from: $1.scheduledAt)
            return ((a.hour ?? 0), (a.minute ?? 0), $0.id) < ((b.hour ?? 0), (b.minute ?? 0), $1.id)
        }
    }

    /// What `date` holds, for the month grid's dots and its spoken day: the events it
    /// shows plus the day's unplanned logs (both done), and the occurrences skipped
    /// that day, which the day's list leaves out (CAL-3).
    public func daySummary(on date: Date) -> CalendarDaySummary {
        let cal = Calendar.wellnessGregorian
        let day = LocalDate(date, calendar: cal)
        let shown = eventsForDate(date)
        let logs = unplannedLogs(on: date)
        let skipped = events.filter {
            RecurrenceMatcher.occurs($0, on: day, calendar: cal)
                && recordsByKey[EventOccurrence.key(eventId: $0.id, date: day)]?.status == .skipped
        }
        var summary = CalendarDaySummary()
        for event in shown {
            summary.counts[event.type, default: 0] += 1
            switch event.status {
            case .completed: summary.done += 1
            case .missed: summary.missed += 1
            default: summary.planned += 1
            }
        }
        for log in logs {
            summary.counts[log.kind, default: 0] += 1
            summary.done += 1
        }
        summary.skipped = skipped.count
        return summary
    }

    /// The day's logs that no planned event shown that day already stands for
    /// (CAL-20): a meal eaten off-plan, an extra workout, a night with no plan.
    public func unplannedLogs(on date: Date) -> [CalendarLog] {
        let day = LocalDate(date, calendar: .wellnessGregorian)
        let shown = eventsForDate(date)
        let linked = Set(shown.compactMap { recordsByKey[EventOccurrence.key(eventId: $0.id, date: day)]?.linkedLogId })
        return CalendarHistory.unplanned(history[day] ?? [], shownEventIds: Set(shown.map(\.id)), linkedLogIds: linked)
    }

    /// Loads what was logged in `date`'s month, with a week either side for the
    /// grid's edge days and the week strip. Cheap: three range queries.
    public func loadHistory(around date: Date) async {
        guard let source = historySource else { return }
        let cal = Calendar.wellnessGregorian
        let d = LocalDate(date, calendar: cal)
        let first = LocalDate(year: d.year, month: d.month, day: 1).adding(days: -7, calendar: cal)
        let monthStart = LocalDate(year: d.year, month: d.month, day: 1).startOfDay(calendar: cal)
        let nextMonth = LocalDate(cal.date(byAdding: .month, value: 1, to: monthStart) ?? monthStart, calendar: cal)
        let last = nextMonth.adding(days: 7, calendar: cal)
        let start = first.startOfDay(calendar: cal), end = last.startOfDay(calendar: cal)
        await loadRecords(from: first)
        do {
            async let meals = source.meals.mealsInRange(start: start, end: end)
            async let sessions = source.sessions.workoutSessionsInRange(start: start, end: end)
            async let nights = source.sleep.sleepEntriesInRange(start: start, end: end)
            let logs = CalendarHistory.logs(meals: try await meals, sessions: try await sessions,
                                            sleep: try await nights, calendar: cal)
            history = logs.filter { $0.key >= first && $0.key < last }
            dataVersion += 1
        } catch {
            fail("history", error)
        }
    }

    public func eventsForDate(_ date: Date) -> [ScheduledEvent] {
        let cal = Calendar.wellnessGregorian
        let day = LocalDate(date, calendar: cal)
        pageIfNeeded(from: day)
        if let cache = monthCache, cache.version == dataVersion, cache.month.year == day.year, cache.month.month == day.month {
            return cache.map[day] ?? []
        }
        return occurrences(on: day, records: recordsByKey, cal: cal)
    }

    /// Every day of `month`'s occurrences, computed once per month / data change
    /// instead of once per grid cell per render (PERF-3).
    public func monthMap(for month: Date) -> [LocalDate: [ScheduledEvent]] {
        let cal = Calendar.wellnessGregorian
        let first = LocalDate(month, calendar: cal)
        let key = LocalDate(year: first.year, month: first.month, day: 1)
        pageIfNeeded(from: key)
        if let cache = monthCache, cache.version == dataVersion, cache.month == key { return cache.map }
        let records = recordsByKey
        let count = cal.range(of: .day, in: .month, for: key.startOfDay(calendar: cal))?.count ?? 31
        var map: [LocalDate: [ScheduledEvent]] = [:]
        for d in 1...count {
            let day = LocalDate(year: key.year, month: key.month, day: d)
            map[day] = occurrences(on: day, records: records, cal: cal)
        }
        monthCache = (key, dataVersion, map)
        return map
    }

    // MARK: - Mutations

    public func addEvent(_ event: ScheduledEvent) async throws {
        try await perform("add") { try await store.insertScheduledEvent(event) }
    }

    public func updateEvent(_ event: ScheduledEvent) async throws {
        try await perform("update") { try await store.updateScheduledEvent(event) }
    }

    /// "From this day on" (CAL-22): a recurring series edited on `date` is split so
    /// the days before keep exactly what they were. The old series ends the day
    /// before; a new one with the edits (at `edited`'s time of day) starts on
    /// `date`, keeping the old end date. That day's and later per-day records
    /// (completions, skips) move to the new series. On or before the series' first
    /// day there is nothing to keep, so it is a plain update.
    public func updateEvent(_ edited: ScheduledEvent, fromDay date: Date) async throws {
        let cal = Calendar.wellnessGregorian
        let day = LocalDate(date, calendar: cal)
        guard let original = events.first(where: { $0.id == edited.id }),
              original.recurrenceType != .none,
              day > LocalDate(original.scheduledAt, calendar: cal) else {
            try await updateEvent(edited)
            return
        }
        let time = cal.dateComponents([.hour, .minute], from: edited.scheduledAt)
        var next = edited
        next.id = UUID().uuidString
        next.scheduledAt = cal.date(bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: 0,
                                    of: day.startOfDay(calendar: cal)) ?? day.startOfDay(calendar: cal)
        next.recurrenceEndDate = original.recurrenceEndDate
        next.status = .planned
        next.completedAt = nil
        var ended = original
        ended.recurrenceEndDate = day.adding(days: -1, calendar: cal).startOfDay(calendar: cal)
        await loadRecords(from: day)
        let moving = occurrenceRecords.filter { $0.eventId == original.id && $0.date >= day }
        try await perform("split") {
            try await store.updateScheduledEvent(ended)
            try await store.insertScheduledEvent(next)
            for record in moving {
                var moved = record
                moved.eventId = next.id
                try await occurrenceStore.upsertEventOccurrence(moved)
                try await occurrenceStore.deleteEventOccurrence(eventId: original.id, date: record.date)
            }
        }
        await coordinator?.cancel(forEvent: original.id)
    }

    /// Deletes an event. For a recurring event `scope` decides whether just the
    /// tapped day is removed (a `.skipped` occurrence record; the series stays)
    /// or the whole series goes (CAL-3).
    public func deleteEvent(id: String, scope: EventDeleteScope = .series, on date: Date? = nil) async throws {
        let day = LocalDate(date ?? now(), calendar: .wellnessGregorian)
        let recurring = events.first { $0.id == id }.map { $0.recurrenceType != .none } ?? false
        try await perform("delete") {
            if scope == .occurrence && recurring {
                try await occurrenceStore.upsertEventOccurrence(
                    EventOccurrence(eventId: id, date: day, status: .skipped)
                )
            } else {
                try await store.deleteScheduledEvent(id: id)
                try await occurrenceStore.deleteEventOccurrences(forEvent: id)
            }
        }
        if scope == .series || !recurring { await coordinator?.cancel(forEvent: id) }
    }

    /// Marks one occurrence complete. For a non-recurring event this also sets
    /// the row's own status (it is its only occurrence). A recurring series is
    /// never touched: only `date`'s record is written, so every other day keeps
    /// showing and reminding (CAL-2).
    public func completeEvent(_ id: String, on date: Date? = nil) async throws {
        guard var event = try await findEvent(id) else { return }
        let date = date ?? now()
        let day = LocalDate(date, calendar: .wellnessGregorian)
        await loadRecords(from: day)
        try await perform("complete") {
            if event.recurrenceType == .none {
                event.completedAt = date
                event.status = .completed
                try await store.updateScheduledEvent(event)
            }
            let existing = recordsByKey[EventOccurrence.key(eventId: id, date: day)]
            try await occurrenceStore.upsertEventOccurrence(
                EventOccurrence(eventId: id, date: day, status: .completed, linkedLogId: existing?.linkedLogId)
            )
        }
    }

    /// Undo of `completeEvent`.
    public func reopenEvent(_ id: String, on date: Date? = nil) async throws {
        guard var event = try await findEvent(id) else { return }
        let date = date ?? now()
        let day = LocalDate(date, calendar: .wellnessGregorian)
        try await perform("reopen") {
            if event.recurrenceType == .none {
                event.completedAt = nil
                event.status = .planned
                try await store.updateScheduledEvent(event)
            }
            try await occurrenceStore.deleteEventOccurrence(eventId: id, date: day)
        }
    }

    /// Events on `date`'s day within `window` of its time, for the new-event sheet's
    /// soft "also around then" note. Done and skipped ones don't count; nor does the
    /// event being edited.
    public func nearbyEvents(at date: Date, within window: TimeInterval = 3600,
                             excluding id: String? = nil) -> [ScheduledEvent] {
        let cal = Calendar.wellnessGregorian
        let minutes = { (d: Date) -> Int in
            let c = cal.dateComponents([.hour, .minute], from: d)
            return (c.hour ?? 0) * 60 + (c.minute ?? 0)
        }
        let target = minutes(date)
        return eventsForDate(date).filter {
            $0.id != id && $0.status != .completed
                && Double(abs(minutes($0.scheduledAt) - target)) * 60 < window
        }
    }

    /// The day's occurrences that were skipped (CAL-3), which `eventsForDate` leaves
    /// out: the day view lists them so a skip can be undone.
    public func skippedEvents(on date: Date) -> [ScheduledEvent] {
        let cal = Calendar.wellnessGregorian
        let day = LocalDate(date, calendar: cal)
        pageIfNeeded(from: day)
        return events.filter {
            RecurrenceMatcher.occurs($0, on: day, calendar: cal)
                && recordsByKey[EventOccurrence.key(eventId: $0.id, date: day)]?.status == .skipped
        }
        .sorted { ($0.scheduledAt, $0.id) < ($1.scheduledAt, $1.id) }
    }

    /// Skips one day of an event (recurring or not): the series and every other day
    /// stay. Undone by `restoreOccurrence`. A day's completion gives way to the skip.
    public func skipOccurrence(_ id: String, on date: Date) async throws {
        let day = LocalDate(date, calendar: .wellnessGregorian)
        await loadRecords(from: day)
        try await perform("skip") {
            try await occurrenceStore.upsertEventOccurrence(EventOccurrence(eventId: id, date: day, status: .skipped))
        }
    }

    /// Undoes a skip: the day shows the event again, planned (or missed, if past).
    public func restoreOccurrence(_ id: String, on date: Date) async throws {
        let day = LocalDate(date, calendar: .wellnessGregorian)
        await loadRecords(from: day)
        guard recordsByKey[EventOccurrence.key(eventId: id, date: day)]?.status == .skipped else { return }
        try await perform("restore") {
            try await occurrenceStore.deleteEventOccurrence(eventId: id, date: day)
        }
    }

    /// Moves one day's occurrence to another day, at the same time of day. A one-off
    /// event changes its date; a recurring one skips `from` and gets a one-off copy on
    /// `to`, so the series keeps its rule. Returns what `undoMove` needs.
    @discardableResult
    public func moveOccurrence(_ id: String, from: Date, to: Date) async throws -> CalendarMove? {
        let cal = Calendar.wellnessGregorian
        let fromDay = LocalDate(from, calendar: cal), toDay = LocalDate(to, calendar: cal)
        guard fromDay != toDay, let event = try await findEvent(id) else { return nil }
        await loadRecords(from: min(fromDay, toDay))
        let time = cal.dateComponents([.hour, .minute], from: event.scheduledAt)
        let start = toDay.startOfDay(calendar: cal)
        let at = cal.date(bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: 0, of: start) ?? start
        if event.recurrenceType == .none {
            var moved = event
            moved.scheduledAt = at
            moved.status = .planned
            moved.completedAt = nil
            try await perform("move") { try await store.updateScheduledEvent(moved) }
            await coordinator?.cancel(forEvent: id)
            await rescheduleNotifications()
            return CalendarMove(eventId: id, from: fromDay, to: toDay, copyId: nil, originalAt: event.scheduledAt)
        }
        var copy = event
        copy.id = UUID().uuidString
        copy.scheduledAt = at
        copy.recurrenceType = .none
        copy.recurrenceDays = []
        copy.customInterval = nil
        copy.recurrenceEndDate = nil
        copy.status = .planned
        copy.completedAt = nil
        try await perform("move") {
            try await occurrenceStore.upsertEventOccurrence(EventOccurrence(eventId: id, date: fromDay, status: .skipped))
            try await store.insertScheduledEvent(copy)
        }
        return CalendarMove(eventId: id, from: fromDay, to: toDay, copyId: copy.id, originalAt: event.scheduledAt)
    }

    /// Puts a move back: the copy goes and the day is restored, or the one-off event
    /// returns to its date.
    public func undoMove(_ move: CalendarMove) async throws {
        if let copyId = move.copyId {
            try await perform("undo move") {
                try await store.deleteScheduledEvent(id: copyId)
                try await occurrenceStore.deleteEventOccurrences(forEvent: copyId)
                try await occurrenceStore.deleteEventOccurrence(eventId: move.eventId, date: move.from)
            }
            await coordinator?.cancel(forEvent: copyId)
        } else if var event = try await findEvent(move.eventId) {
            event.scheduledAt = move.originalAt
            try await perform("undo move") { try await store.updateScheduledEvent(event) }
        }
    }

    /// Links a logged meal / workout session / sleep entry to an occurrence, so
    /// "done" is derived from the log rather than a second independent flag
    /// (ARC-3).
    public func linkLog(eventId: String, on date: Date, logId: String) async throws {
        let day = LocalDate(date, calendar: .wellnessGregorian)
        try await perform("link") {
            try await occurrenceStore.upsertEventOccurrence(
                EventOccurrence(eventId: eventId, date: day, status: .completed, linkedLogId: logId)
            )
        }
    }

    /// The linked log was deleted: the occurrence is no longer done.
    public func unlinkLog(eventId: String, on date: Date) async throws {
        try await reopenEvent(eventId, on: date)
    }

    /// Remove every pending reminder and all events' requests (delete-all-data, NTF-7).
    public func cancelAllNotifications() async {
        lastScheduledInputs = nil   // the next foreground must rebuild them
        await coordinator?.cancelAllEventRequests()
    }

    // MARK: - Notification scheduling

    /// Full reschedule against the current events (Improvement #6). Cheap enough
    /// to call after every mutation and on every foreground.
    public func rescheduleNotifications() async {
        #if canImport(UserNotifications)
        guard let coordinator else { return }
        let date = now()
        lastScheduledInputs = inputs(at: date, coordinator: coordinator)
        _ = await coordinator.rescheduleAll(
            events: events, occurrences: occurrenceRecords, language: languageProvider(), now: date
        )
        #endif
    }

    /// Replaces the pending weekly summary (W1) through this store's coordinator,
    /// so tests and previews (no coordinator, or a recording one) never reach the
    /// real notification center. `content` returns nil to leave none pending.
    @discardableResult
    public func rescheduleWeeklySummary(
        content: (LocalDate) async -> (title: String, body: String)?
    ) async -> Bool {
        #if canImport(UserNotifications)
        guard let coordinator else { return false }
        let date = now()
        let slot = coordinator.nextWeeklySummary(now: date)
        let copy: (title: String, body: String)? = if let slot { await content(slot.saturday) } else { nil }
        return await coordinator.scheduleWeeklySummary(slot, title: copy?.title, body: copy?.body, now: date)
        #else
        return false
        #endif
    }

    /// The foreground path (NTF-6): reschedules only when events, completions,
    /// preferences, shown areas, language or the day changed since the last full reschedule —
    /// otherwise the pending requests are already right (PERF-3).
    public func rescheduleNotificationsIfChanged() async {
        #if canImport(UserNotifications)
        guard let coordinator else { return }
        if inputs(at: now(), coordinator: coordinator) == lastScheduledInputs { return }
        await rescheduleNotifications()
        #endif
    }

    struct ScheduleInputs: Equatable {
        let events: [ScheduledEvent]
        let records: [EventOccurrence]
        let prefs: NotificationPrefs
        let areas: AreaChoices
        let language: AppLanguage
        let day: LocalDate
    }

    #if canImport(UserNotifications)
    private func inputs(at date: Date, coordinator: NotificationCoordinator) -> ScheduleInputs {
        ScheduleInputs(events: events, records: occurrenceRecords, prefs: coordinator.currentPrefs(),
                       areas: coordinator.currentAreas(), language: languageProvider(), day: LocalDate(date))
    }
    #endif

    // MARK: - Plumbing

    private func findEvent(_ id: String) async throws -> ScheduledEvent? {
        if let cached = events.first(where: { $0.id == id }) { return cached }
        return try await store.scheduledEvent(byId: id)
    }

    private func perform(_ what: String, _ work: () async throws -> Void) async throws {
        do {
            try await work()
        } catch {
            fail(what, error)
            throw error
        }
        await load()
        await rescheduleNotifications()
    }

    private func fail(_ what: String, _ error: Error) {
        Log.calendar.error("calendar \(what, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
        errorMessage = error.localizedDescription
    }
}

/// Where the calendar reads what was logged (CAL-20).
public struct CalendarHistorySource: Sendable {
    public let meals: any MealStore
    public let sessions: any WorkoutSessionStore
    public let sleep: any SleepStore

    public init(meals: any MealStore, sessions: any WorkoutSessionStore, sleep: any SleepStore) {
        self.meals = meals; self.sessions = sessions; self.sleep = sleep
    }
}

/// One day of the calendar, counted (the month grid's dots and VoiceOver).
public struct CalendarDaySummary: Equatable, Sendable {
    /// Shown events and unplanned logs, by kind.
    public var counts: [EventType: Int] = [:]
    public var done = 0
    public var missed = 0
    public var planned = 0
    public var skipped = 0

    public init(counts: [EventType: Int] = [:], done: Int = 0, missed: Int = 0, planned: Int = 0, skipped: Int = 0) {
        self.counts = counts; self.done = done; self.missed = missed; self.planned = planned; self.skipped = skipped
    }

    /// The grid's dots, one per status the day has, in a fixed order.
    public var marks: [CalendarDayMark] {
        [(CalendarDayMark.done, done), (.missed, missed), (.skipped, skipped), (.planned, planned)]
            .filter { $0.1 > 0 }.map(\.0)
    }
}

/// A status dot under a day in the month grid.
public enum CalendarDayMark: String, CaseIterable, Sendable {
    case done, missed, skipped, planned
}

/// One occurrence moved to another day (`moveOccurrence`), enough to undo it.
public struct CalendarMove: Equatable, Sendable {
    public let eventId: String
    public let from: LocalDate
    public let to: LocalDate
    /// The one-off copy made on `to` for a recurring event; nil when a one-off moved.
    public let copyId: String?
    /// The event's own time before the move (a one-off's date and time).
    public let originalAt: Date
}
