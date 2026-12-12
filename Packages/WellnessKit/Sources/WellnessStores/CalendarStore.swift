import Foundation
import Observation
import WellnessModels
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
    public private(set) var isLoading = false
    /// Set when a load or save failed; the UI surfaces it and clears it (ARC-7).
    public var errorMessage: String?

    private let store: any ScheduledEventStore
    private let occurrenceStore: any EventOccurrenceStore
    private let coordinator: NotificationCoordinator?
    private let languageProvider: @MainActor () -> AppLanguage
    private let now: @Sendable () -> Date

    /// Bumped whenever `events`/`occurrenceRecords` change, invalidating the
    /// cached month map (PERF-3).
    private var dataVersion = 0
    @ObservationIgnored private var monthCache: (month: LocalDate, version: Int, map: [LocalDate: [ScheduledEvent]])?

    public init(
        store: any ScheduledEventStore,
        occurrenceStore: any EventOccurrenceStore,
        coordinator: NotificationCoordinator? = nil,
        language: @escaping @MainActor () -> AppLanguage = { Preferences().contentLanguage },
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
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
            occurrenceRecords = try await occurrenceStore.allEventOccurrences()
            dataVersion += 1
        } catch {
            fail("load", error)
        }
    }

    // MARK: - Reading


    /// The event as it appears on `day`: one copy per event whose rule lands on
    /// that day, with `status`/`completedAt` reflecting *that day's* occurrence
    /// (CAL-2), skipped occurrences omitted (CAL-3). Not de-duplicated by
    /// type/title: two different events sharing a title are both real (CAL-4).
    private func occurrences(on day: LocalDate, records: [String: EventOccurrence], cal: Calendar) -> [ScheduledEvent] {
        let list = events.compactMap { event -> ScheduledEvent? in
            guard RecurrenceMatcher.occurs(event, on: day, calendar: cal) else { return nil }
            let record = records[EventOccurrence.key(eventId: event.id, date: day)]
            if record?.status == .skipped { return nil }
            var copy = event
            if record?.isCompleted == true || (event.recurrenceType == .none && event.status == .completed) {
                copy.status = .completed
                copy.completedAt = event.completedAt ?? day.startOfDay(calendar: cal)
            } else if event.recurrenceType != .none {
                copy.status = .planned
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

    public func eventsForDate(_ date: Date) -> [ScheduledEvent] {
        let cal = Calendar.wellnessGregorian
        let day = LocalDate(date, calendar: cal)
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

    /// The foreground path (NTF-6): reschedules only when events, completions,
    /// preferences, language or the day changed since the last full reschedule —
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
        let language: AppLanguage
        let day: LocalDate
    }

    #if canImport(UserNotifications)
    private func inputs(at date: Date, coordinator: NotificationCoordinator) -> ScheduleInputs {
        ScheduleInputs(events: events, records: occurrenceRecords, prefs: coordinator.currentPrefs(),
                       language: languageProvider(), day: LocalDate(date))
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
