import SwiftUI
import WellnessDomain
import WellnessModels
import WellnessServices
import WellnessStores

public struct WorkoutsScreen: View {
    @Environment(WorkoutFeatureStore.self) private var workoutStore
    @Environment(CalendarFeatureStore.self) private var calendarStore
    @Environment(AppRouter.self) private var router
    @Environment(HealthFeatureStore.self) private var health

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
                            Button { start(event) } label: {
                                Label(String(localized: "start", bundle: .module), systemImage: "play.fill")
                                    .labelStyle(.titleAndIcon)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                        .contextMenu {
                            Button { start(event) } label: {
                                Label(String(localized: "start", bundle: .module), systemImage: "play.fill")
                            }
                            Button {
                                Task { try? await calendarStore.completeEvent(event.id, on: Date()) }
                            } label: {
                                Label(String(localized: "markDone", bundle: .module), systemImage: "checkmark.circle")
                            }
                        }
                    }
                }
            } header: {
                Text("scheduledForToday", bundle: .module)
            }

            // Hidden while empty; the "no favourites yet" hint is parked (ReleaseScope).
            let favorites = workoutStore.favoriteTemplates
            if !favorites.isEmpty || ReleaseScope.showsEmptyFavorites {
                Section {
                    if favorites.isEmpty {
                        VStack(spacing: 6) {
                            Text("noFavorites", bundle: .module)
                                .foregroundStyle(.secondary)
                            Text("tapStarToFavorite", bundle: .module)
                                .font(.caption)
                                .foregroundStyle(.secondary)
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
                        .contextMenu {
                            // Same template again, starting now.
                            if session.endedAt != nil, workoutStore.activeSession == nil {
                                Button {
                                    Task { await workoutStore.perform("startSession") { try await workoutStore.startSession(templateId: session.templateId) } }
                                } label: {
                                    Label(String(localized: "repeatWorkout", bundle: .module), systemImage: "arrow.clockwise")
                                }
                            }
                            Divider()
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

            // Apple Watch and other apps' workouts from Apple Health — not the ones
            // this app wrote, and not a Watch recording of a session logged here.
            let watchWorkouts = HealthMerge.workouts(health.workouts, excluding: workoutStore.recentSessions)
            if !watchWorkouts.isEmpty {
                Section {
                    ForEach(watchWorkouts.prefix(5)) { workout in
                        HealthWorkoutRow(workout: workout)
                    }
                } header: {
                    Text("fromAppleHealth", bundle: .module)
                }
            }
        }
        #if os(iOS)
        .listRowSpacing(2)
        #endif
        .navigationTitle(Text("workouts", bundle: .module))
        // Same floating "+" as Meals: new workouts and the template / exercise lists.
        .safeAreaInset(edge: .bottom) {
            FloatingAddMenu {
                Section {
                    Button {
                        Task { await workoutStore.perform("startSession") { try await workoutStore.startSession(templateId: nil) } }
                    } label: {
                        Label(String(localized: "quickWorkout", bundle: .module), systemImage: "bolt")
                    }
                    Button { router.workoutsPath.append(.workoutTemplateEdit(id: nil)) } label: {
                        Label(String(localized: "newTemplate", bundle: .module), systemImage: "doc.badge.plus")
                    }
                }
                Section {
                    Button { router.workoutsPath.append(.workoutTemplates) } label: {
                        Label(String(localized: "workoutTemplates", bundle: .module), systemImage: "doc.text")
                    }
                    Button { router.workoutsPath.append(.workoutExercises) } label: {
                        Label(String(localized: "exerciseLibrary", bundle: .module), systemImage: "figure.strengthtraining.traditional")
                    }
                }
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
            await health.refresh()
        }
        .onChange(of: workoutStore.recentSessions) {
            Task { await loadSummary() }
        }
    }

    /// Starting links the session to the event; events without a template start
    /// a quick workout (WO-5).
    private func start(_ event: ScheduledEvent) {
        Task {
            await workoutStore.perform("startSession") {
                try await workoutStore.startSession(templateId: event.templateId, sourceEventId: event.id)
            }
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
        VStack(spacing: 4) {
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
                Text("\(summary.sessionCount) workouts", bundle: .module)
                    .font(.title2.bold())
                Text("\(summary.totalSets) sets completed", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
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
