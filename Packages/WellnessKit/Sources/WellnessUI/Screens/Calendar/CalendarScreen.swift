import SwiftUI
import WellnessModels
import WellnessDomain
import WellnessStores

public struct CalendarScreen: View {
    @Environment(CalendarFeatureStore.self) private var calendarStore
    @State private var selectedDate = Calendar.wellnessGregorian.startOfDay(for: Date())
    @State private var displayedMonth = Date()
    @State private var mode: CalendarViewMode = .month
    @State private var showNewEvent = false
    @State private var editingEvent: ScheduledEvent?
    @State private var pendingDelete: ScheduledEvent?

    private let calendar = Calendar.wellnessGregorian

    public init() {}

    public var body: some View {
        @Bindable var store = calendarStore
        VStack(spacing: 0) {
            Picker(String(localized: "calendar", bundle: .module), selection: $mode) {
                Text("month", bundle: .module).tag(CalendarViewMode.month)
                Text("week", bundle: .module).tag(CalendarViewMode.week)
                Text("day", bundle: .module).tag(CalendarViewMode.day)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .padding(.top, 8)

            switch mode {
            case .month:
                MonthCalendarView(
                    displayedMonth: $displayedMonth,
                    selectedDate: $selectedDate,
                    calendarStore: calendarStore
                )
                .padding(.horizontal, 8)
            case .week:
                WeekStripView(selectedDate: $selectedDate, calendarStore: calendarStore)
                    .padding(.horizontal, 8)
            case .day:
                DayHeaderView(selectedDate: $selectedDate)
                    .padding(.horizontal, 8)
            }

            Divider()

            let dayEvents = calendarStore.eventsForDate(selectedDate)
            let dayLogs = calendarStore.unplannedLogs(on: selectedDate)

            List {
                if dayEvents.isEmpty && dayLogs.isEmpty {
                    ContentUnavailableView(
                        String(localized: "noEvents", bundle: .module),
                        systemImage: "calendar",
                        description: Text("noEventsForDay", bundle: .module)
                    )
                } else {
                    ForEach(dayEvents) { event in
                        Button {
                            editingEvent = event
                        } label: {
                            EventRow(event: event) {
                                Task {
                                    if event.status == .completed {
                                        try? await calendarStore.reopenEvent(event.id, on: selectedDate)
                                    } else {
                                        try? await calendarStore.completeEvent(event.id, on: selectedDate)
                                    }
                                }
                            }
                        }
                        .tint(.primary)
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                requestDelete(event)
                            } label: {
                                Label(String(localized: "delete", bundle: .module), systemImage: "trash")
                            }
                        }
                        .contextMenu {
                            Button { editingEvent = event } label: {
                                Label(String(localized: "edit", bundle: .module), systemImage: "pencil")
                            }
                            Button {
                                Task {
                                    if event.status == .completed {
                                        try? await calendarStore.reopenEvent(event.id, on: selectedDate)
                                    } else {
                                        try? await calendarStore.completeEvent(event.id, on: selectedDate)
                                    }
                                }
                            } label: {
                                Label(String(localized: event.status == .completed ? "markNotDone" : "markDone", bundle: .module),
                                      systemImage: event.status == .completed ? "circle" : "checkmark.circle")
                            }
                            Divider()
                            Button(role: .destructive) { requestDelete(event) } label: {
                                Label(String(localized: "delete", bundle: .module), systemImage: "trash")
                            }
                        }
                    }
                }
                // What was logged that day without a plan behind it (CAL-20).
                if !dayLogs.isEmpty {
                    Section {
                        ForEach(dayLogs) { LoggedRow(log: $0) }
                    } header: {
                        Text("calendarLoggedHeader", bundle: .module)
                    }
                }
            }
            .listStyle(.plain)
        }
        .navigationTitle(Text("calendar", bundle: .module))
        // The logged history of the month on screen (or the selected day's month).
        .task(id: historyKey) {
            await calendarStore.loadHistory(around: mode == .month ? displayedMonth : selectedDate)
        }
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button { showNewEvent = true } label: {
                    Image(systemName: "calendar.badge.plus")
                        .accessibilityLabel(Text("addEvent", bundle: .module))
                }
            }
        }
        .sheet(isPresented: $showNewEvent) {
            NavigationStack {
                EventSchedulingSheet(date: selectedDate)
            }
        }
        .sheet(item: $editingEvent) { event in
            NavigationStack {
                EventSchedulingSheet(event: event, occurrenceDate: selectedDate)
            }
        }
        .confirmationDialog(
            Text("deleteRecurringEventTitle", bundle: .module),
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            titleVisibility: .visible,
            presenting: pendingDelete
        ) { event in
            Button(role: .destructive) {
                delete(event, scope: .occurrence)
            } label: { Text("deleteThisOccurrence", bundle: .module) }
            Button(role: .destructive) {
                delete(event, scope: .series)
            } label: { Text("deleteWholeSeries", bundle: .module) }
            Button(role: .cancel) {} label: { Text("cancel", bundle: .module) }
        }
        .alert(
            Text("saveFailedTitle", bundle: .module),
            isPresented: Binding(get: { store.errorMessage != nil }, set: { if !$0 { store.errorMessage = nil } })
        ) {
            Button { store.errorMessage = nil } label: { Text("ok", bundle: .module) }
        } message: {
            Text(store.errorMessage ?? "")
        }
        .refreshable { await calendarStore.load() }
    }

    private var historyKey: String {
        let d = LocalDate(mode == .month ? displayedMonth : selectedDate, calendar: calendar)
        return "\(d.year)-\(d.month)"
    }

    /// A one-off event is deleted straight away; a recurring one asks whether
    /// this day or the whole series should go (CAL-3).
    private func requestDelete(_ event: ScheduledEvent) {
        if event.recurrenceType == .none {
            delete(event, scope: .series)
        } else {
            pendingDelete = event
        }
    }

    private func delete(_ event: ScheduledEvent, scope: EventDeleteScope) {
        pendingDelete = nil
        Task { try? await calendarStore.deleteEvent(id: event.id, scope: scope, on: selectedDate) }
    }
}

// MARK: - Shared helpers

/// Event colours come from the theme (`WellnessTheme.color(for:)`).
private enum CalendarColors {
    /// Friday and Saturday are the weekend (weekday 6 and 7).
    static func isWeekend(_ weekday: Int) -> Bool { weekday == 6 || weekday == 7 }
}

/// One day's button in the month grid and week strip: the number, event dots,
/// a today outline versus a selected fill, and a single spoken summary for
/// VoiceOver (A11Y-1).
private struct DayCell: View {
    @Environment(\.wellnessTheme) private var theme
    let date: LocalDate
    let isSelected: Bool
    let isToday: Bool
    let dimmed: Bool
    let events: [ScheduledEvent]
    /// Kinds of the day's unplanned logs, drawn as dots after the plan's (CAL-20).
    var logKinds: [EventType] = []
    let action: () -> Void

    private let calendar = Calendar.wellnessGregorian

    var body: some View {
        let weekday = date.weekday(calendar: calendar)
        let kinds = events.map(\.type).sorted { $0.rawValue < $1.rawValue } + logKinds
        Button(action: action) {
            VStack(spacing: 2) {
                Text("\(date.day)")
                    .font(.subheadline)
                    .fontWeight(isToday ? .bold : .regular)
                    .foregroundStyle(
                        isSelected ? .white :
                        isToday ? Color.accentColor :
                        dimmed ? .secondary : .primary
                    )
                    .frame(width: 32, height: 32)
                    .background {
                        if isSelected {
                            Circle().fill(Color.accentColor)
                        } else if isToday {
                            Circle().strokeBorder(Color.accentColor, lineWidth: 1.5)
                        }
                    }

                if kinds.isEmpty {
                    Spacer().frame(height: 4)
                } else {
                    HStack(spacing: 0.5) {
                        ForEach(Array(kinds.prefix(6).enumerated()), id: \.offset) { _, kind in
                            RoundedRectangle(cornerRadius: 0.5)
                                .fill(theme.color(for: kind))
                                .frame(height: 3)
                        }
                    }
                    .frame(width: 24, height: 4)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(CalendarColors.isWeekend(weekday) ? Color.secondary.opacity(0.08) : Color.clear)
        }
        .buttonStyle(.plain)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private var accessibilityText: Text {
        var text = Text(date.startOfDay(calendar: calendar).formatted(.dateTime.weekday(.wide).day().month(.wide)))
        if isToday { text = text + Text(", ") + Text("a11yCalendarToday", bundle: .module) }
        if !events.isEmpty || !logKinds.isEmpty {
            text = text + Text(", ") + Text("a11yCalendarEventCount \(events.count + logKinds.count)", bundle: .module)
        }
        return text
    }
}

private struct WeekdayHeader: View {
    @Environment(\.locale) private var locale

    /// The app's language, not the device region's: a bare Gregorian calendar
    /// has no locale and gave English "S M T W" in the Hebrew app.
    private var symbols: [String] {
        var calendar = Calendar.wellnessGregorian
        calendar.locale = locale
        return calendar.veryShortWeekdaySymbols   // Sunday first
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(symbols.enumerated()), id: \.offset) { index, symbol in
                Text(symbol)
                    .font(.caption2.bold())
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .background(CalendarColors.isWeekend(index + 1) ? Color.secondary.opacity(0.08) : Color.clear)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Horizontal swipe to step, mirrored for right-to-left layouts (RTL-1).
private struct StepSwipe: ViewModifier {
    @Environment(\.layoutDirection) private var layoutDirection
    let step: (Int) -> Void

    func body(content: Content) -> some View {
        content.simultaneousGesture(
            DragGesture(minimumDistance: 50).onEnded { value in
                let dx = value.translation.width
                guard abs(dx) > 50 else { return }
                // Dragging toward the leading edge goes forward in time.
                let towardLeading = layoutDirection == .rightToLeft ? dx > 0 : dx < 0
                step(towardLeading ? 1 : -1)
            }
        )
    }
}

private extension View {
    func stepSwipe(_ step: @escaping (Int) -> Void) -> some View { modifier(StepSwipe(step: step)) }
}

// MARK: - Month

private struct MonthCalendarView: View {
    @Binding var displayedMonth: Date
    @Binding var selectedDate: Date
    let calendarStore: CalendarFeatureStore

    private let calendar = Calendar.wellnessGregorian

    var body: some View {
        // Computed once per render, not once per cell (PERF-3).
        let map = calendarStore.monthMap(for: displayedMonth)
        let days = daysInMonth()
        let today = LocalDate(Date(), calendar: calendar)
        let selected = LocalDate(selectedDate, calendar: calendar)
        let shown = LocalDate(displayedMonth, calendar: calendar)

        VStack(spacing: 8) {
            monthHeader
            WeekdayHeader()
            // Rows of 7, keyed by position: the padding cells are all `nil`, so
            // the values themselves are not unique ids (CAL-8).
            VStack(spacing: 4) {
                ForEach(Array(stride(from: 0, to: days.count, by: 7)), id: \.self) { start in
                    HStack(spacing: 0) {
                        ForEach(0..<7, id: \.self) { col in
                            if let date = days[start + col] {
                                DayCell(
                                    date: date,
                                    isSelected: date == selected,
                                    isToday: date == today,
                                    dimmed: date.month != shown.month,
                                    events: map[date] ?? [],
                                    logKinds: calendarStore.unplannedLogs(on: date.startOfDay(calendar: calendar)).map(\.kind)
                                ) {
                                    selectedDate = date.startOfDay(calendar: calendar)
                                }
                            } else {
                                Color.clear.frame(maxWidth: .infinity).frame(height: 44)
                            }
                        }
                    }
                }
            }
        }
        .padding(.vertical, 8)
        .stepSwipe { changeMonth(by: $0) }
    }

    private var monthHeader: some View {
        HStack {
            Button { changeMonth(by: -1) } label: {
                Image(systemName: "chevron.backward")
                    .font(.body.bold())
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
                    .accessibilityLabel(Text("previousMonth", bundle: .module))
            }

            Spacer()

            Text(displayedMonth.formatted(.dateTime.month(.wide).year()))
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            Spacer()

            Button { changeMonth(by: 1) } label: {
                Image(systemName: "chevron.forward")
                    .font(.body.bold())
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
                    .accessibilityLabel(Text("nextMonth", bundle: .module))
            }
        }
        .padding(.horizontal, 8)
    }

    private func daysInMonth() -> [LocalDate?] {
        let shown = LocalDate(displayedMonth, calendar: calendar)
        let first = LocalDate(year: shown.year, month: shown.month, day: 1)
        guard let range = calendar.range(of: .day, in: .month, for: first.startOfDay(calendar: calendar)) else {
            return []
        }
        // Sunday-first: weekday 1 (Sunday) has no leading padding.
        let offset = first.weekday(calendar: calendar) - 1
        var days: [LocalDate?] = Array(repeating: nil, count: offset)
        for d in range { days.append(LocalDate(year: first.year, month: first.month, day: d)) }
        while days.count % 7 != 0 { days.append(nil) }
        return days
    }

    private func changeMonth(by value: Int) {
        withAnimation(.easeInOut(duration: 0.2)) {
            if let next = calendar.date(byAdding: .month, value: value, to: displayedMonth) {
                displayedMonth = next
            }
        }
    }
}

// MARK: - Week

private struct WeekStripView: View {
    @Binding var selectedDate: Date
    let calendarStore: CalendarFeatureStore

    private let calendar = Calendar.wellnessGregorian

    var body: some View {
        let today = LocalDate(Date(), calendar: calendar)
        let selected = LocalDate(selectedDate, calendar: calendar)
        let week = weekDays(containing: selected)

        VStack(spacing: 8) {
            HStack {
                Button { shift(days: -7) } label: {
                    Image(systemName: "chevron.backward")
                        .font(.body.bold())
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                        .accessibilityLabel(Text("previous", bundle: .module))
                }
                Spacer()
                Text(headline(week))
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button { shift(days: 7) } label: {
                    Image(systemName: "chevron.forward")
                        .font(.body.bold())
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                        .accessibilityLabel(Text("next", bundle: .module))
                }
            }
            .padding(.horizontal, 8)

            WeekdayHeader()

            HStack(spacing: 0) {
                ForEach(week, id: \.self) { date in
                    DayCell(
                        date: date,
                        isSelected: date == selected,
                        isToday: date == today,
                        dimmed: false,
                        events: calendarStore.eventsForDate(date.startOfDay(calendar: calendar)),
                        logKinds: calendarStore.unplannedLogs(on: date.startOfDay(calendar: calendar)).map(\.kind)
                    ) {
                        selectedDate = date.startOfDay(calendar: calendar)
                    }
                }
            }
        }
        .padding(.vertical, 8)
        .stepSwipe { shift(days: 7 * $0) }
    }

    private func weekDays(containing day: LocalDate) -> [LocalDate] {
        let start = day.adding(days: -(day.weekday(calendar: calendar) - 1), calendar: calendar)
        return (0..<7).map { start.adding(days: $0, calendar: calendar) }
    }

    private func headline(_ week: [LocalDate]) -> String {
        guard let first = week.first, let last = week.last else { return "" }
        let f = first.startOfDay(calendar: calendar).formatted(.dateTime.day().month(.abbreviated))
        let l = last.startOfDay(calendar: calendar).formatted(.dateTime.day().month(.abbreviated))
        return "\(f) – \(l)"
    }

    private func shift(days: Int) {
        withAnimation(.easeInOut(duration: 0.2)) {
            selectedDate = LocalDate(selectedDate, calendar: calendar)
                .adding(days: days, calendar: calendar).startOfDay(calendar: calendar)
        }
    }
}

// MARK: - Day

private struct DayHeaderView: View {
    @Binding var selectedDate: Date
    private let calendar = Calendar.wellnessGregorian

    var body: some View {
        HStack {
            Button { shift(-1) } label: {
                Image(systemName: "chevron.backward")
                    .font(.body.bold())
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
                    .accessibilityLabel(Text("previous", bundle: .module))
            }
            Spacer()
            Text(selectedDate.formatted(.dateTime.weekday(.wide).day().month(.wide).year()))
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button { shift(1) } label: {
                Image(systemName: "chevron.forward")
                    .font(.body.bold())
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
                    .accessibilityLabel(Text("next", bundle: .module))
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 12)
        .stepSwipe { shift($0) }
    }

    private func shift(_ days: Int) {
        withAnimation(.easeInOut(duration: 0.2)) {
            selectedDate = LocalDate(selectedDate, calendar: calendar)
                .adding(days: days, calendar: calendar).startOfDay(calendar: calendar)
        }
    }
}

// MARK: - Event Row

struct EventRow: View {
    @Environment(\.wellnessTheme) private var theme
    let event: ScheduledEvent
    let onToggleComplete: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 2)
                .fill(eventColor)
                .frame(width: 4, height: 36)

            eventIcon
                .foregroundStyle(eventColor)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 2) {
                Text(event.title)
                    .font(.subheadline)
                    .strikethrough(event.status == .completed)
                    .foregroundStyle(isMissed ? .secondary : .primary)
                HStack(spacing: 4) {
                    Text(event.scheduledAt.formatted(date: .omitted, time: .shortened))
                    if isMissed {
                        // A day that passed without it (CAL-21).
                        Text(verbatim: "·")
                        Text("calendarMissed", bundle: .module).foregroundStyle(.red)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
            Button(action: onToggleComplete) {
                Image(systemName: event.status == .completed ? "checkmark.circle.fill"
                      : isMissed ? "xmark.circle" : "checkmark.circle")
                    .foregroundStyle(isMissed ? .red : .green)
                    .accessibilityLabel(Text(event.status == .completed ? "markNotDone" : "markDone", bundle: .module))
            }
            .buttonStyle(.plain)
        }
    }

    private var eventIcon: Image {
        switch event.type {
        case .meal: Image(systemName: "fork.knife")
        case .workout: Image(systemName: "dumbbell")
        case .sleep: Image(systemName: "moon.zzz")
        }
    }

    private var isMissed: Bool { event.status == .missed }

    private var eventColor: Color {
        isMissed ? theme.color(for: event.type).opacity(0.45) : theme.color(for: event.type)
    }
}

/// A logged meal, workout or night with no plan behind it (CAL-20). Read-only:
/// it is edited where it was logged.
struct LoggedRow: View {
    @Environment(\.wellnessTheme) private var theme
    let log: CalendarLog

    var body: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 2)
                .fill(theme.color(for: log.kind))
                .frame(width: 4, height: 36)
            icon
                .foregroundStyle(theme.color(for: log.kind))
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline)
                Text(log.at.formatted(date: .omitted, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if let detail {
                Text(verbatim: detail)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        if let t = log.title, !t.isEmpty { return t }
        switch log.kind {
        case .meal: return String(localized: "meal", bundle: .module)
        case .workout: return String(localized: "workout", bundle: .module)
        case .sleep: return String(localized: "sleep", bundle: .module)
        }
    }

    private var detail: String? {
        if let kcal = log.kcal { return withUnit(kcal, key: "kcal") }
        guard let minutes = log.minutes else { return nil }
        if log.kind == .sleep { return hoursLabel(Double(minutes) / 60) }
        return withUnit(minutes, key: "minutesShort")
    }

    private var icon: Image {
        switch log.kind {
        case .meal: Image(systemName: "fork.knife")
        case .workout: Image(systemName: "dumbbell")
        case .sleep: Image(systemName: "moon.zzz")
        }
    }
}
