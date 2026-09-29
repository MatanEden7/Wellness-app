import SwiftUI
import WellnessDomain
import WellnessModels
import WellnessServices
import WellnessStores

public struct WorkoutsScreen: View {
    @Environment(WorkoutFeatureStore.self) private var workoutStore
    @Environment(CalendarFeatureStore.self) private var calendarStore

    @State private var summary = WorkoutPeriodSummary.empty

    private let prefs = Preferences()

    public init() {}

    private var todayWorkoutEvents: [ScheduledEvent] {
        calendarStore.eventsForDate(Date())
            .filter { $0.type == .workout && $0.status == .planned }
    }

    public var body: some View {
        List {
            Section {
                WorkoutSummaryRow(
                    summary: summary,
                    isWeek: prefs.globalTimeframe == .week,
                    showsTime: prefs.workoutMetricMode == .time
                )
            }

            if let active = workoutStore.activeSession {
                Section {
                    ActiveSessionRow(session: active)
                } header: {
                    Text("activeSession", bundle: .module)
                }
            }

            Section {
                let events = todayWorkoutEvents
                if events.isEmpty {
                    Text("noScheduledWorkouts", bundle: .module)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(events) { event in
                        HStack {
                            ScheduledWorkoutRow(event: event)
                            Spacer()
                            // Starting links the session to the event; events
                            // without a template start a quick workout (WO-5).
                            Button {
                                Task {
                                    await workoutStore.perform("startSession") {
                                        try await workoutStore.startSession(
                                            templateId: event.templateId, sourceEventId: event.id
                                        )
                                    }
                                }
                            } label: {
                                Label(String(localized: "start", bundle: .module), systemImage: "play.fill")
                                    .labelStyle(.titleAndIcon)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                }
            } header: {
                Text("scheduledForToday", bundle: .module)
            }

            Section {
                let favorites = workoutStore.favoriteTemplates
                if favorites.isEmpty {
                    VStack(spacing: 6) {
                        Text("noFavorites", bundle: .module)
                            .foregroundStyle(.secondary)
                        Text("tapStarToFavorite", bundle: .module)
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                } else {
                    ForEach(favorites) { template in
                        NavigationLink(value: AppRoute.workoutTemplateEdit(id: template.id)) {
                            WorkoutFavoriteRow(template: template)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                Task { await workoutStore.perform("toggleFavorite") { try await workoutStore.toggleFavorite(id: template.id) } }
                            } label: {
                                Label(String(localized: "removeFromFavorites", bundle: .module), systemImage: "star.slash")
                            }
                            .tint(.yellow)
                        }
                        .contextMenu {
                            Button {
                                Task { await workoutStore.perform("startSession") { try await workoutStore.startSession(templateId: template.id) } }
                            } label: {
                                Label(String(localized: "start", bundle: .module), systemImage: "play.fill")
                            }
                            Button(role: .destructive) {
                                Task { await workoutStore.perform("toggleFavorite") { try await workoutStore.toggleFavorite(id: template.id) } }
                            } label: {
                                Label(String(localized: "removeFromFavorites", bundle: .module), systemImage: "star.slash")
                            }
                        }
                    }
                }
            } header: {
                Text("favorites", bundle: .module)
            }

            Section {
                if workoutStore.recentSessions.isEmpty {
                    Text("noSessionsYet", bundle: .module)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(workoutStore.recentSessions.prefix(10)) { session in
                        NavigationLink(value: AppRoute.workoutSession(id: session.id)) {
                            SessionRow(session: session)
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                Task { await workoutStore.perform("deleteSession") { try await workoutStore.deleteSession(id: session.id) } }
                            } label: {
                                Label(String(localized: "delete", bundle: .module), systemImage: "trash")
                            }
                        }
                    }
                }
                NavigationLink {
                    WorkoutHistoryScreen()
                } label: {
                    Label(String(localized: "workoutHistory", bundle: .module), systemImage: "clock.arrow.circlepath")
                }
                NavigationLink {
                    ExerciseProgressListScreen()
                } label: {
                    Label(String(localized: "exerciseProgress", bundle: .module), systemImage: "chart.line.uptrend.xyaxis")
                }
            } header: {
                Text("recentSessions", bundle: .module)
            }
        }
        #if os(iOS)
        .listRowSpacing(2)
        #endif
        .navigationTitle(Text("workouts", bundle: .module))
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Menu {
                    Button {
                        Task { await workoutStore.perform("startSession") { try await workoutStore.startSession(templateId: nil) } }
                    } label: {
                        Label(String(localized: "quickWorkout", bundle: .module), systemImage: "bolt")
                    }
                    NavigationLink(value: AppRoute.workoutTemplateEdit(id: nil)) {
                        Label(String(localized: "newTemplate", bundle: .module), systemImage: "doc.badge.plus")
                    }
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel(Text("a11yNewWorkoutMenu", bundle: .module))
            }
            ToolbarItem(placement: .automatic) {
                NavigationLink(value: AppRoute.workoutTemplates) {
                    Image(systemName: "doc.text")
                }
                .accessibilityLabel(Text("a11yWorkoutTemplates", bundle: .module))
            }
            ToolbarItem(placement: .automatic) {
                NavigationLink(value: AppRoute.workoutExercises) {
                    Image(systemName: "figure.strengthtraining.traditional")
                }
                .accessibilityLabel(Text("a11yExerciseLibrary", bundle: .module))
            }
        }
        .alert(
            Text("error", bundle: .module),
            isPresented: Binding(
                get: { workoutStore.lastError != nil },
                set: { if !$0 { workoutStore.clearError() } }
            )
        ) {
            Button(String(localized: "ok", bundle: .module)) { workoutStore.clearError() }
        } message: {
            Text("errorSaveGeneric", bundle: .module)
        }
        .task {
            await reload()
        }
        .refreshable {
            await reload()
        }
        .onChange(of: workoutStore.recentSessions) {
            Task { await loadSummary() }
        }
    }

    private func reload() async {
        await workoutStore.load()
        await calendarStore.load()
        await loadSummary()
    }

    /// Day or week (Sunday-first) per the global timeframe mode (GAP-6).
    private func loadSummary() async {
        let now = Date()
        let interval = prefs.globalTimeframe == .week
            ? WorkoutHistory.weekInterval(containing: now)
            : WorkoutHistory.dayInterval(containing: now)
        let sessions = await workoutStore.sessionsInRange(start: interval.start, end: interval.end)
        summary = WorkoutHistory.summarize(sessions, in: interval)
    }
}

/// Count vs time summary of the current day/week (GAP-5 / GAP-6).
struct WorkoutSummaryRow: View {
    let summary: WorkoutPeriodSummary
    let isWeek: Bool
    let showsTime: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(isWeek ? "thisWeek" : "today", bundle: .module)
                .font(.caption)
                .foregroundStyle(.secondary)
            if showsTime {
                Text(String(format: String(localized: "durationMinutes", bundle: .module), summary.totalSeconds / 60))
                    .font(.title2.bold())
                Text("trainingTime", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text(String(format: String(localized: "workoutsCountFormat", bundle: .module), summary.sessionCount))
                    .font(.title2.bold())
                Text(String(format: String(localized: "setsCompletedCount", bundle: .module), summary.totalSets))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

struct ScheduledWorkoutRow: View {
    let event: ScheduledEvent

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(event.title)
                .font(.headline)
            Text(event.scheduledAt.formatted(date: .omitted, time: .shortened))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}

struct WorkoutFavoriteRow: View {
    let template: WorkoutTemplate

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: "star.fill")
                    .font(.caption)
                    .foregroundStyle(.yellow)
                Text(template.name)
                    .font(.headline)
            }
            HStack {
                Text("\(template.exercises.count) \(String(localized: "exercises", bundle: .module))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if template.origin == .generated {
                    Text("generated", bundle: .module)
                        .font(.caption2)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.fill.tertiary)
                        .clipShape(Capsule())
                }
            }
        }
        .padding(.vertical, 2)
    }
}

struct ActiveSessionRow: View {
    let session: WorkoutSession

    var body: some View {
        HStack {
            Image(systemName: "timer")
                .foregroundStyle(.green)
            VStack(alignment: .leading) {
                Text("inProgress", bundle: .module)
                    .font(.headline)
                Text(String(format: String(localized: "startedAtTime", bundle: .module), session.startedAt.formatted(date: .omitted, time: .shortened)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            NavigationLink(value: AppRoute.workoutSession(id: session.id)) {
                Text("resume", bundle: .module)
            }
        }
    }
}

struct SessionRow: View {
    let session: WorkoutSession

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(session.startedAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.subheadline)
                Text("\(session.sets.count) \(String(localized: "sets", bundle: .module))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if let ended = session.endedAt {
                let duration = ended.timeIntervalSince(session.startedAt) / 60
                Text(String(format: String(localized: "durationMinutes", bundle: .module), Int(duration)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
