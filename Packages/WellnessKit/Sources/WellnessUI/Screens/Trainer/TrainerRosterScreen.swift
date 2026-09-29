import SwiftUI
import WellnessTrainer

/// The trainer's home. §6.1.
///
/// Sorted so the people who need attention are at the top — the view answers
/// "who do I message this morning?", not "here are my clients alphabetically".
public struct TrainerRosterScreen: View {
    private let entries: [RosterEntry]
    private let isSample: Bool
    /// Supplied when the roster is the app's root (the trainer start path), so
    /// the user can get back to the chooser. The button lives here rather than
    /// in the app target because the string catalog does.
    private let onBack: (() -> Void)?

    public init(
        entries: [RosterEntry] = SampleRoster.triaged(),
        isSample: Bool = SampleRoster.isSampleData,
        onBack: (() -> Void)? = nil
    ) {
        self.entries = entries
        self.isSample = isSample
        self.onBack = onBack
    }

    private var needingAttention: [RosterEntry] {
        entries.filter { $0.verdict != .onTrack }
    }

    public var body: some View {
        List {
            if isSample {
                Section {
                    Label {
                        Text("trainerSampleDataNote", bundle: .module)
                            .font(.footnote)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle")
                    }
                    .foregroundStyle(.secondary)
                }
            }

            if !needingAttention.isEmpty {
                Section {
                    ForEach(needingAttention, id: \.traineeId) { row(for: $0) }
                } header: {
                    Text(String(format: String(localized: "trainerNeedAttention", bundle: .module), needingAttention.count))
                }
            }

            let onTrack = entries.filter { $0.verdict == .onTrack }
            if !onTrack.isEmpty {
                Section {
                    ForEach(onTrack, id: \.traineeId) { row(for: $0) }
                } header: {
                    Text("trainerOnTrack", bundle: .module)
                }
            }

            if entries.isEmpty {
                Section {
                    ContentUnavailableView {
                        Label {
                            Text("trainerNoClients", bundle: .module)
                        } icon: {
                            Image(systemName: "person.2")
                        }
                    } description: {
                        Text("trainerNoClientsDetail", bundle: .module)
                    }
                }
            }
        }
        .accessibilityIdentifier("roster.list")
        // Value-based, so a client's full dataset is generated only when a row
        // is actually opened — not once per row while the roster renders.
        .navigationDestination(for: RosterEntry.self) { entry in
            TrainerClientScreen(
                entry: entry, dataset: SampleRoster.dataset(for: entry.traineeId)
            )
        }
        .navigationTitle(Text("trainerRosterTitle", bundle: .module))
        .toolbar {
            if let onBack {
                ToolbarItem(placement: .cancellationAction) {
                    Button(action: onBack) { Text("back", bundle: .module) }
                }
            }
            ToolbarItem(placement: .primaryAction) {
                // A pushed screen rather than a sheet. The sheet refused to
                // present from this toolbar at all — verified with three
                // different tap strategies, sheets stayed at 0 — and a push is
                // the better fit anyway: the invite is a full screen of content
                // a coach reads and acts on, not a quick modal.
                NavigationLink {
                    InviteScreen()
                } label: {
                    Label(String(localized: "trainerInvite", bundle: .module),
                          systemImage: "person.badge.plus")
                }
                .accessibilityIdentifier("roster.invite")
            }
        }
    }

    private func row(for entry: RosterEntry) -> some View {
        NavigationLink(value: entry) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: entry.verdict.symbol)
                        .foregroundStyle(entry.verdict.tint)
                    Text(entry.displayName)
                        .font(.headline)
                    Spacer()
                    Text(entry.adherence.percentText)
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Text(entry.verdict.summaryKey, bundle: .module)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 2)
        }
        .accessibilityIdentifier("roster.client.\(entry.traineeId)")
    }
}

/// Drill-down. Once the mirror exists these sections read from the client's real
/// data via `ActiveContext`; the shape stays the same.
///
/// Ordered by what a coach opens a client to find out: what did they miss, what
/// did they do that I didn't plan, then the numbers, then what's coming.
public struct TrainerClientScreen: View {
    let entry: RosterEntry
    private let dataset: ClientDataset
    private let fullActivity: ClientActivity

    @State private var rangeKind: RangeKind = .week
    @State private var customStart = Calendar.current.date(byAdding: .day, value: -13, to: .now)!
    @State private var customEnd = Date.now

    enum RangeKind: String, CaseIterable, Identifiable {
        case day, week, month, year, custom
        var id: String { rawValue }
        var titleKey: LocalizedStringKey {
            switch self {
            case .day:    "rangeDay"
            case .week:   "rangeWeek"
            case .month:  "rangeMonth"
            case .year:   "rangeYear"
            case .custom: "rangeCustom"
            }
        }
    }

    private var range: ActivityRange {
        switch rangeKind {
        case .day:    .day
        case .week:   .week
        case .month:  .month
        case .year:   .year
        case .custom: .custom(start: customStart, end: customEnd)
        }
    }

    /// Everything on this screen below the verdict is scoped to the window —
    /// the lists and the numbers together, so they can never disagree.
    private var activity: ClientActivity {
        fullActivity.filtered(to: range, calendar: dataset.tzCalendar)
    }
    private var adherence: Adherence {
        fullActivity.adherence(in: range, calendar: dataset.tzCalendar)
    }
    /// More than one calendar day. A custom range within a single day is one
    /// column per chart, the same as `.day` (TR-13).
    private var spansMultipleDays: Bool {
        let interval = range.interval(calendar: dataset.tzCalendar)
        let days = dataset.tzCalendar.dateComponents(
            [.day], from: interval.start, to: interval.end).day ?? 1
        return days > 1
    }

    /// The dataset is required, not defaulted: a default that fell back to
    /// `SampleRoster` would show a fixture client's data under a real client's
    /// name (TR-1). Whoever pushes this screen says where the data came from.
    public init(entry: RosterEntry, dataset: ClientDataset) {
        self.entry = entry
        self.dataset = dataset
        self.fullActivity = dataset.activity()
    }

    public var body: some View {
        List {
            Section {
                Label {
                    Text(entry.verdict.summaryKey, bundle: .module)
                        .font(.subheadline)
                } icon: {
                    Image(systemName: entry.verdict.symbol)
                        .foregroundStyle(entry.verdict.tint)
                }
                NavigationLink {
                    ClientPlanScreen(dataset: dataset)
                } label: {
                    Label {
                        Text(String(format: String(localized: "clientViewPlan", bundle: .module),
                                    dataset.workoutsPerWeek, dataset.mealsPerDay))
                    } icon: {
                        Image(systemName: "calendar")
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("client.plan")
                }
            }

            Section {
                Picker(selection: $rangeKind) {
                    ForEach(RangeKind.allCases) { kind in
                        Text(kind.titleKey, bundle: .module)
                            .tag(kind)
                            .accessibilityIdentifier("client.range.\(kind.rawValue)")
                    }
                } label: {
                    Text("rangeLabel", bundle: .module)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("client.range")

                if rangeKind == .custom {
                    DatePicker(
                        String(localized: "rangeFrom", bundle: .module),
                        selection: $customStart, displayedComponents: .date
                    )
                    DatePicker(
                        String(localized: "rangeTo", bundle: .module),
                        selection: $customEnd, displayedComponents: .date
                    )
                }
            } header: {
                Text("rangeHeader", bundle: .module)
            } footer: {
                Text(rangeSummary)
            }

            // More than a day gets the analytics view. One day is a single
            // column per chart — a table pretending to be a graph — so the day
            // range keeps the plain list.
            if spansMultipleDays {
                Section {
                    ClientChartsView(dataset: dataset, range: range)
                        .accessibilityIdentifier("client.charts")
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
            }

            if !activity.missed.isEmpty {
                Section {
                    ForEach(activity.missed) { row($0) }
                } header: {
                    Text(String(format: String(localized: "clientMissed", bundle: .module), activity.missed.count))
                } footer: {
                    Text(missedBreakdown)
                }
            }

            if !activity.offPlan.isEmpty {
                Section {
                    ForEach(activity.offPlan) { row($0) }
                } header: {
                    Text("clientOffPlan", bundle: .module)
                } footer: {
                    // The thing a plain adherence percentage hides: a client at
                    // 60% who also trains twice a week on their own is a very
                    // different conversation from one doing nothing.
                    Text("clientOffPlanNote", bundle: .module)
                }
            }

            Section {
                LabeledContent(
                    String(localized: "trainerAdherence", bundle: .module),
                    value: adherence.percentText
                )
                LabeledContent(
                    String(localized: "trainerSessions", bundle: .module),
                    value: "\(adherence.completed)/\(adherence.assigned)"
                )
                LabeledContent(
                    String(localized: "trainerGoalTrend", bundle: .module),
                    value: entry.response.deltaText
                )
                LabeledContent(
                    String(localized: "trainerWeeksCoached", bundle: .module),
                    value: "\(entry.weeksCoached)"
                )
            } header: {
                Text("clientNumbers", bundle: .module)
            }

            if !activity.completed.isEmpty {
                Section {
                    ForEach(activity.completed) { row($0) }
                } header: {
                    Text("clientCompleted", bundle: .module)
                }
            }

            if !activity.upcoming.isEmpty {
                Section {
                    ForEach(activity.upcoming) { row($0) }
                } header: {
                    Text("clientUpcoming", bundle: .module)
                }
            }

            // Upcoming counts here too, or a forward-looking custom range would
            // show the plan and "nothing logged" at the same time.
            if activity.items.isEmpty {
                Section {
                    Text("rangeNothingLogged", bundle: .module)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle(entry.displayName)
    }

    /// Spells out the actual dates, because "last week" is ambiguous enough
    /// that a coach comparing two clients needs to know what it covered.
    private var rangeSummary: String {
        let interval = range.interval(calendar: dataset.tzCalendar)
        let end = dataset.tzCalendar.date(byAdding: .day, value: -1, to: interval.end) ?? interval.end
        let fmt = Date.FormatStyle.dateTime.day().month(.abbreviated)
        return "\(interval.start.formatted(fmt)) – \(end.formatted(fmt))"
    }

    private var missedBreakdown: String {
        let counts = activity.missedCounts()
        let parts = counts.sorted { $0.key.rawValue < $1.key.rawValue }.map { kind, n in
            "\(n) \(kind.label)"
        }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private func row(_ item: ClientActivityItem) -> some View {
        // The identifier goes on each NavigationLink itself. On a wrapping
        // Group it is discarded, the same way an identifier set inside a
        // NavigationLink's label is — only the link element keeps it.
        // The item id makes each row's identifier unique, so a test (or
        // VoiceOver rotor) can address one row rather than "the first workout".
        let id = "client.row.\(item.kind.rawValue).\(item.status.rawValue).\(item.id)"
        if let session = dataset.workouts.first(where: { $0.id == item.id }) {
            NavigationLink {
                ClientWorkoutScreen(session: session, exerciseNames: dataset.exerciseNames)
            } label: { rowLabel(item) }
                .accessibilityIdentifier(id)
        } else if let meal = dataset.meals.first(where: { $0.id == item.id }) {
            NavigationLink {
                ClientMealScreen(meal: meal, dataset: dataset)
            } label: { rowLabel(item) }
                .accessibilityIdentifier(id)
        } else {
            rowLabel(item)
                .accessibilityIdentifier(id)
        }
    }

    private func rowLabel(_ item: ClientActivityItem) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: item.kind.symbol)
                .foregroundStyle(item.status.tint)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.subheadline.weight(.medium))
                if let detail = item.detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            Text(item.date, format: .dateTime.day().month(.abbreviated))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 2)
    }
}

extension ActivityKind {
    var symbol: String {
        switch self {
        case .workout:    "dumbbell"
        case .meal:       "fork.knife"
        case .sleep:      "moon.zzz"
        case .bodyWeight: "scalemass"
        }
    }

    var label: String {
        switch self {
        case .workout:    String(localized: "activityWorkouts", bundle: .module)
        case .meal:       String(localized: "activityMeals", bundle: .module)
        case .sleep:      String(localized: "activitySleep", bundle: .module)
        case .bodyWeight: String(localized: "activityWeighIns", bundle: .module)
        }
    }
}

extension ActivityStatus {
    var tint: Color {
        switch self {
        case .completed: .green
        case .missed:    .red
        case .upcoming:  .secondary
        case .offPlan:   .blue
        }
    }
}

// MARK: - Presentation

extension RosterVerdict {
    var symbol: String {
        switch self {
        case .onTrack:           "checkmark.circle.fill"
        case .planNeedsChanging: "exclamationmark.triangle.fill"
        case .notFollowing:      "person.fill.questionmark"
        case .disengaging:       "zzz"
        }
    }

    var tint: Color {
        switch self {
        case .onTrack:           .green
        case .planNeedsChanging: .orange
        case .notFollowing:      .orange
        case .disengaging:       .red
        }
    }

    var summaryKey: LocalizedStringKey {
        switch self {
        case .onTrack:           "verdictOnTrack"
        case .planNeedsChanging: "verdictPlanNeedsChanging"
        case .notFollowing:      "verdictNotFollowing"
        case .disengaging:       "verdictDisengaging"
        }
    }
}

extension Adherence {
    /// "—" when nothing was assigned: an empty window is not 100% adherence.
    var percentText: String {
        assigned == 0
            ? String(localized: "adherenceNoData", bundle: .module)
            : "\(Int((rate * 100).rounded()))%"
    }
}

extension GoalResponse {
    var deltaText: String {
        String(format: "%+.1f", delta) + " " + String(localized: "kg", bundle: .module)
    }
}
