import SwiftUI
import WellnessModels
import WellnessStores

public struct WorkoutsScreen: View {
    @Environment(WorkoutFeatureStore.self) private var workoutStore
    @Environment(CalendarFeatureStore.self) private var calendarStore

    public init() {}

    private var todayWorkoutEvents: [ScheduledEvent] {
        calendarStore.eventsForDate(Date())
            .filter { $0.type == .workout && $0.status == .planned }
    }

    public var body: some View {
        List {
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
                        ScheduledWorkoutRow(
                            event: event,
                            template: event.templateId.flatMap { tId in
                                workoutStore.templates.first { $0.id == tId }
                            }
                        )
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
                                Task { try? await workoutStore.toggleFavorite(id: template.id) }
                            } label: {
                                Label(String(localized: "removeFromFavorites", bundle: .module), systemImage: "star.slash")
                            }
                            .tint(.yellow)
                        }
                        .contextMenu {
                            Button {
                                Task { _ = try? await workoutStore.startSession(templateId: template.id) }
                            } label: {
                                Label(String(localized: "start", bundle: .module), systemImage: "play.fill")
                            }
                            Button(role: .destructive) {
                                Task { try? await workoutStore.toggleFavorite(id: template.id) }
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
                                Task { try? await workoutStore.deleteSession(id: session.id) }
                            } label: {
                                Label(String(localized: "delete", bundle: .module), systemImage: "trash")
                            }
                        }
                    }
                }
            } header: {
                Text("recentSessions", bundle: .module)
            }
        }
        .navigationTitle(Text("workouts", bundle: .module))
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Menu {
                    Button {
                        Task { _ = try? await workoutStore.startSession(templateId: nil) }
                    } label: {
                        Label(String(localized: "quickWorkout", bundle: .module), systemImage: "bolt")
                    }
                    NavigationLink(value: AppRoute.workoutTemplateEdit(id: nil)) {
                        Label(String(localized: "newTemplate", bundle: .module), systemImage: "doc.badge.plus")
                    }
                } label: {
                    Image(systemName: "plus")
                }
            }
            ToolbarItem(placement: .automatic) {
                NavigationLink(value: AppRoute.workoutTemplates) {
                    Image(systemName: "doc.text")
                }
            }
            ToolbarItem(placement: .automatic) {
                NavigationLink(value: AppRoute.workoutExercises) {
                    Image(systemName: "figure.strengthtraining.traditional")
                }
            }
        }
        .refreshable {
            await workoutStore.load()
            await calendarStore.load()
        }
    }
}

struct ScheduledWorkoutRow: View {
    let event: ScheduledEvent
    let template: WorkoutTemplate?
    @Environment(WorkoutFeatureStore.self) private var workoutStore

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(event.title)
                    .font(.headline)
                Text(event.scheduledAt.formatted(date: .omitted, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if let template {
                Button {
                    Task { _ = try? await workoutStore.startSession(templateId: template.id) }
                } label: {
                    Text("start", bundle: .module)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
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
