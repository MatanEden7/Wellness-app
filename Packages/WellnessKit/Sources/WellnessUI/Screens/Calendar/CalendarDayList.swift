import SwiftUI
import WellnessDomain
import WellnessModels
import WellnessStores

/// What can be done with one event on one day, in menu order. Pure, so the context
/// menu, VoiceOver's actions and the tests share one list.
enum CalendarDayAction: Hashable, CaseIterable {
    case markDone, markNotDone, skip, move, edit, delete

    /// Done or undone by status; a done day isn't skipped or moved (undo it first).
    static func available(for event: ScheduledEvent) -> [CalendarDayAction] {
        if event.status == .completed { return [.markNotDone, .edit, .delete] }
        return [.markDone, .skip, .move, .edit, .delete]
    }

    var titleKey: String {
        switch self {
        case .markDone: "calendarMarkDone"
        case .markNotDone: "calendarMarkNotDone"
        case .skip: "calendarSkipDay"
        case .move: "calendarMoveDay"
        case .edit: "calendarEdit"
        case .delete: "calendarDelete"
        }
    }

    var systemImage: String {
        switch self {
        case .markDone: "checkmark.circle"
        case .markNotDone: "circle"
        case .skip: "forward"
        case .move: "calendar.badge.clock"
        case .edit: "pencil"
        case .delete: "trash"
        }
    }

    var title: String { String(localized: String.LocalizationValue(titleKey), bundle: .module) }
}

/// One event as VoiceOver reads it in the day list: "Legs, 18:30, פוספס".
struct CalendarEventSpeech {
    var locale: Locale
    var bundle: Bundle = .module

    func text(_ event: ScheduledEvent, skipped: Bool = false) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .shortened).locale(locale)
        style.calendar = .wellnessGregorian
        let mark: CalendarDayMark = skipped ? .skipped
            : event.status == .completed ? .done : event.status == .missed ? .missed : .planned
        let status = String(localized: String.LocalizationValue(CalendarDayMarkGlyph.titleKey(mark)),
                            bundle: bundle, locale: locale)
        return [event.title, event.scheduledAt.formatted(style), status].joined(separator: ", ")
    }
}

/// The calendar's day: its events with their status, what was skipped (with undo),
/// what was logged without a plan, and one action when the day is empty. Done, skip,
/// move, edit and delete from the context menu, the swipe and VoiceOver's actions.
struct CalendarDayList: View {
    let store: CalendarFeatureStore
    let date: Date
    var onEdit: (ScheduledEvent) -> Void = { _ in }
    var onAdd: () -> Void = {}
    var onDelete: (ScheduledEvent) -> Void = { _ in }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale
    @State private var moving: ScheduledEvent?
    @State private var lastMove: CalendarMove?

    var body: some View {
        let events = store.eventsForDate(date)
        let skipped = store.skippedEvents(on: date)
        let logs = store.unplannedLogs(on: date)
        List {
            if events.isEmpty && skipped.isEmpty && logs.isEmpty {
                ContentUnavailableView {
                    Label(String(localized: "calendarEmptyDay", bundle: .module), systemImage: "calendar")
                } actions: {
                    Button(action: onAdd) {
                        Label(String(localized: "calendarEmptyAdd", bundle: .module), systemImage: "plus")
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("calendar.day.add")
                }
            }
            ForEach(events) { event in
                Button { onEdit(event) } label: {
                    EventRow(event: event) { perform(event.status == .completed ? .markNotDone : .markDone, event) }
                }
                .tint(.primary)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: CalendarEventSpeech(locale: locale).text(event)))
                .accessibilityActions {
                    ForEach(CalendarDayAction.available(for: event), id: \.self) { action in
                        Button(action.title) { perform(action, event) }
                    }
                }
                .swipeActions(edge: .trailing) {
                    Button(role: .destructive) { onDelete(event) } label: {
                        Label(CalendarDayAction.delete.title, systemImage: "trash")
                    }
                    if event.status != .completed {
                        Button { perform(.skip, event) } label: {
                            Label(CalendarDayAction.skip.title, systemImage: CalendarDayAction.skip.systemImage)
                        }
                        .tint(.gray)
                    }
                }
                .contextMenu {
                    ForEach(CalendarDayAction.available(for: event), id: \.self) { action in
                        Button(role: action == .delete ? .destructive : nil) { perform(action, event) } label: {
                            Label(action.title, systemImage: action.systemImage)
                        }
                    }
                }
            }
            if !skipped.isEmpty {
                Section {
                    ForEach(skipped) { event in SkippedRow(event: event) { restore(event) } }
                } header: {
                    Text("calendarSkippedHeader", bundle: .module)
                }
            }
            // What was logged that day without a plan behind it (CAL-20).
            if !logs.isEmpty {
                Section {
                    ForEach(logs) { LoggedRow(log: $0) }
                } header: {
                    Text("calendarLoggedHeader", bundle: .module)
                }
            }
        }
        .listStyle(.plain)
        .overlay(alignment: .bottom) {
            if let move = lastMove {
                MovedToast(move: move) { undo(move) }
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                    .task(id: move) {
                        try? await Task.sleep(for: .seconds(5))
                        if lastMove == move { withAnimation(animation) { lastMove = nil } }
                    }
            }
        }
        .sheet(item: $moving) { event in
            MoveDaySheet(event: event, from: date) { target in
                moving = nil
                Task {
                    let move = try? await store.moveOccurrence(event.id, from: date, to: target)
                    withAnimation(animation) { lastMove = move }
                }
            }
        }
    }

    /// Short and plain with Reduce Motion; the list's own spring otherwise.
    private var animation: Animation? { reduceMotion ? nil : .default }

    private func perform(_ action: CalendarDayAction, _ event: ScheduledEvent) {
        switch action {
        case .markDone: Task { try? await store.completeEvent(event.id, on: date) }
        case .markNotDone: Task { try? await store.reopenEvent(event.id, on: date) }
        case .skip: Task { try? await store.skipOccurrence(event.id, on: date) }
        case .move: moving = event
        case .edit: onEdit(event)
        case .delete: onDelete(event)
        }
    }

    private func restore(_ event: ScheduledEvent) {
        Task { try? await store.restoreOccurrence(event.id, on: date) }
    }

    private func undo(_ move: CalendarMove) {
        withAnimation(animation) { lastMove = nil }
        Task { try? await store.undoMove(move) }
    }
}

/// A skipped occurrence: dimmed, said as skipped, with its undo.
private struct SkippedRow: View {
    @Environment(\.locale) private var locale
    let event: ScheduledEvent
    let onRestore: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            CalendarDayMarkGlyph(mark: .skipped).frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(event.title).font(.subheadline).foregroundStyle(.secondary)
                Text(event.scheduledAt.formatted(date: .omitted, time: .shortened))
                    .font(.caption).foregroundStyle(.tertiary)
            }
            Spacer()
            Button(action: onRestore) {
                Text("calendarRestoreDay", bundle: .module).font(.caption.weight(.semibold))
            }
            .buttonStyle(.bordered)
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: CalendarEventSpeech(locale: locale).text(event, skipped: true)))
        .accessibilityAction(named: Text("calendarRestoreDay", bundle: .module), onRestore)
    }
}

/// "Moved to Thursday 12 March · Undo", for a few seconds after a move.
private struct MovedToast: View {
    @Environment(\.locale) private var locale
    let move: CalendarMove
    let onUndo: () -> Void

    var body: some View {
        let day = move.to.startOfDay(calendar: .wellnessGregorian)
            .formatted(Date.FormatStyle().weekday(.wide).day().month(.wide).locale(locale))
        HStack(spacing: 12) {
            Text("calendarMovedTo \(day)", bundle: .module)
                .font(.subheadline)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            Button(action: onUndo) {
                Text("homeUndo", bundle: .module).font(.subheadline.weight(.semibold))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: Capsule())
        .padding(.bottom, 12)
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: Text("homeUndo", bundle: .module), onUndo)
    }
}

/// Picks the day an occurrence moves to. Its own day can't be picked.
private struct MoveDaySheet: View {
    @Environment(\.dismiss) private var dismiss
    let event: ScheduledEvent
    let from: Date
    let onMove: (Date) -> Void
    @State private var target: Date

    init(event: ScheduledEvent, from: Date, onMove: @escaping (Date) -> Void) {
        self.event = event
        self.from = from
        self.onMove = onMove
        _target = State(initialValue: Calendar.wellnessGregorian.date(byAdding: .day, value: 1, to: from) ?? from)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(event.title).font(.headline)
                    DatePicker(String(localized: "calendarMoveDay", bundle: .module),
                               selection: $target, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                }
            }
            .navigationTitle(Text("calendarMoveDay", bundle: .module))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Text("cancel", bundle: .module) }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button { onMove(target) } label: { Text("calendarMoveConfirm", bundle: .module) }
                        .disabled(LocalDate(target, calendar: .wellnessGregorian) == LocalDate(from, calendar: .wellnessGregorian))
                }
            }
        }
    }
}
