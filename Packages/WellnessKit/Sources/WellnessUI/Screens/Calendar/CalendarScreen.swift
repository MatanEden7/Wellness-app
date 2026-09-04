import SwiftUI
import WellnessModels
import WellnessStores

public struct CalendarScreen: View {
    @Environment(CalendarFeatureStore.self) private var calendarStore
    @State private var selectedDate = Date()
    @State private var displayedMonth = Date()
    @State private var showNewEvent = false
    @State private var editingEvent: ScheduledEvent?

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            MonthCalendarView(
                displayedMonth: $displayedMonth,
                selectedDate: $selectedDate,
                calendarStore: calendarStore
            )
            .padding(.horizontal, 8)

            Divider()

            let dayEvents = MonthCalendarView.deduplicated(calendarStore.eventsForDate(selectedDate))

            List {
                if dayEvents.isEmpty {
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
                                Task { try? await calendarStore.completeEvent(event.id) }
                            }
                        }
                        .tint(.primary)
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                Task { try? await calendarStore.deleteEvent(id: event.id) }
                            } label: {
                                Label(String(localized: "delete", bundle: .module), systemImage: "trash")
                            }
                        }
                    }
                }
            }
            .listStyle(.plain)
        }
        .navigationTitle(Text("calendar", bundle: .module))
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button { showNewEvent = true } label: {
                    Image(systemName: "calendar.badge.plus")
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
                EventSchedulingSheet(event: event)
            }
        }
        .refreshable { await calendarStore.load() }
    }
}

// MARK: - Month Calendar with Event Dots

private struct MonthCalendarView: View {
    @Binding var displayedMonth: Date
    @Binding var selectedDate: Date
    let calendarStore: CalendarFeatureStore

    private let calendar = Calendar.current
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

    var body: some View {
        VStack(spacing: 8) {
            monthHeader
            weekdayHeader
            dayGrid
        }
        .padding(.vertical, 8)
        .simultaneousGesture(
            DragGesture(minimumDistance: 50)
                .onEnded { value in
                    if value.translation.width < -50 {
                        changeMonth(by: 1)
                    } else if value.translation.width > 50 {
                        changeMonth(by: -1)
                    }
                }
        )
    }

    private var monthHeader: some View {
        HStack {
            Button { changeMonth(by: -1) } label: {
                Image(systemName: "chevron.backward")
                    .font(.body.bold())
            }

            Spacer()

            Text(displayedMonth.formatted(.dateTime.month(.wide).year()))
                .font(.headline)

            Spacer()

            Button { changeMonth(by: 1) } label: {
                Image(systemName: "chevron.forward")
                    .font(.body.bold())
            }
        }
        .padding(.horizontal, 8)
    }

    private var weekdayHeader: some View {
        let symbols = calendar.veryShortWeekdaySymbols
        let first = calendar.firstWeekday - 1
        let ordered = Array(symbols[first...]) + Array(symbols[..<first])

        return HStack(spacing: 0) {
            ForEach(ordered, id: \.self) { symbol in
                Text(symbol)
                    .font(.caption2.bold())
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var dayGrid: some View {
        let days = daysInMonth()

        return LazyVGrid(columns: columns, spacing: 4) {
            ForEach(days, id: \.self) { date in
                if let date {
                    dayCell(date)
                } else {
                    Color.clear
                        .frame(height: 44)
                }
            }
        }
    }

    @ViewBuilder
    private func dayCell(_ date: Date) -> some View {
        let isSelected = calendar.isDate(date, inSameDayAs: selectedDate)
        let isToday = calendar.isDateInToday(date)
        let dayEvents = eventsOn(date)
        let eventTypes = Set(dayEvents.map(\.type))

        Button {
            selectedDate = date
        } label: {
            VStack(spacing: 2) {
                Text("\(calendar.component(.day, from: date))")
                    .font(.subheadline)
                    .fontWeight(isToday ? .bold : .regular)
                    .foregroundStyle(
                        isSelected ? .white :
                        isToday ? Color.accentColor :
                        isInCurrentMonth(date) ? .primary : .secondary.opacity(0.5)
                    )
                    .frame(width: 32, height: 32)
                    .background {
                        if isSelected {
                            Circle().fill(Color.accentColor)
                        } else if isToday {
                            Circle().strokeBorder(Color.accentColor, lineWidth: 1.5)
                        }
                    }

                if !dayEvents.isEmpty {
                    let sorted = dayEvents.sorted { $0.type.rawValue < $1.type.rawValue }
                    HStack(spacing: 0.5) {
                        ForEach(Array(sorted.prefix(6).enumerated()), id: \.offset) { _, event in
                            RoundedRectangle(cornerRadius: 0.5)
                                .fill(colorFor(event.type))
                                .frame(height: 3)
                        }
                    }
                    .frame(width: 24, height: 4)
                } else {
                    Spacer().frame(height: 4)
                }
            }
        }
        .buttonStyle(.plain)
        .contentShape(Rectangle())
        .frame(height: 44)
    }

    // MARK: Helpers

    private func daysInMonth() -> [Date?] {
        let comps = calendar.dateComponents([.year, .month], from: displayedMonth)
        guard let firstOfMonth = calendar.date(from: comps),
              let range = calendar.range(of: .day, in: .month, for: firstOfMonth) else {
            return []
        }

        let firstWeekday = calendar.component(.weekday, from: firstOfMonth)
        let offset = (firstWeekday - calendar.firstWeekday + 7) % 7

        var days: [Date?] = Array(repeating: nil, count: offset)

        for day in range {
            var dc = comps
            dc.day = day
            days.append(calendar.date(from: dc))
        }

        while days.count % 7 != 0 {
            days.append(nil)
        }

        return days
    }

    private func eventsOn(_ date: Date) -> [ScheduledEvent] {
        Self.deduplicated(calendarStore.eventsForDate(date))
    }

    static func deduplicated(_ events: [ScheduledEvent]) -> [ScheduledEvent] {
        var seen: [String: ScheduledEvent] = [:]

        for event in events {
            let key = "\(event.type.rawValue)|\(event.title)"
            if let existing = seen[key] {
                if event.status == .completed && existing.status != .completed {
                    seen[key] = event
                }
            } else {
                seen[key] = event
            }
        }
        let cal = Calendar.current
        return seen.values.sorted {
            let t0 = cal.dateComponents([.hour, .minute], from: $0.scheduledAt)
            let t1 = cal.dateComponents([.hour, .minute], from: $1.scheduledAt)
            return (t0.hour!, t0.minute!) < (t1.hour!, t1.minute!)
        }
    }

    private func isInCurrentMonth(_ date: Date) -> Bool {
        calendar.isDate(date, equalTo: displayedMonth, toGranularity: .month)
    }

    private func changeMonth(by value: Int) {
        withAnimation(.easeInOut(duration: 0.2)) {
            if let next = calendar.date(byAdding: .month, value: value, to: displayedMonth) {
                displayedMonth = next
            }
        }
    }

    private func colorFor(_ type: EventType) -> Color {
        switch type {
        case .meal: .orange
        case .workout: .blue
        case .sleep: .purple
        }
    }
}

// MARK: - Event Row

struct EventRow: View {
    let event: ScheduledEvent
    let onComplete: () -> Void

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
                Text(event.scheduledAt.formatted(date: .omitted, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if event.status != .completed {
                Button(action: onComplete) {
                    Image(systemName: "checkmark.circle")
                        .foregroundStyle(.green)
                }
                .buttonStyle(.plain)
            } else {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            }
        }
    }

    private var eventIcon: Image {
        switch event.type {
        case .meal: Image(systemName: "fork.knife")
        case .workout: Image(systemName: "dumbbell")
        case .sleep: Image(systemName: "moon.zzz")
        }
    }

    private var eventColor: Color {
        switch event.type {
        case .meal: .orange
        case .workout: .blue
        case .sleep: .purple
        }
    }
}
