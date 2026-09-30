import Charts
import SwiftUI
import WellnessDomain
import WellnessModels
import WellnessStores

/// Past finished sessions; each opens the session detail (GAP-10).
public struct WorkoutHistoryScreen: View {
    @Environment(WorkoutFeatureStore.self) private var workoutStore
    @State private var sessions: [WorkoutSession] = []
    @State private var loaded = false

    public init() {}

    public var body: some View {
        List {
            if loaded && sessions.isEmpty {
                Text("noFinishedWorkouts", bundle: .module)
                    .foregroundStyle(.secondary)
            }
            ForEach(sessions) { session in
                NavigationLink {
                    WorkoutSessionScreen(sessionId: session.id)
                } label: {
                    HistoryRow(session: session, templateName: templateName(session))
                }
            }
        }
        .navigationTitle(Text("workoutHistory", bundle: .module))
        .task {
            await workoutStore.load()
            await workoutStore.loadExercises()
            sessions = await workoutStore.history()
                .filter { $0.endedAt != nil }
                .sorted { $0.startedAt > $1.startedAt }
            loaded = true
        }
    }

    private func templateName(_ session: WorkoutSession) -> String? {
        session.templateId.flatMap { id in workoutStore.templates.first { $0.id == id }?.name }
    }
}

private struct HistoryRow: View {
    let session: WorkoutSession
    let templateName: String?

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(templateName ?? String(localized: "quickWorkout", bundle: .module))
                    .font(.subheadline.weight(.semibold))
                Text(session.startedAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(session.sets.count) sets completed", bundle: .module)
                    .font(.caption)
                if let d = session.duration {
                    Text(String(format: String(localized: "durationMinutes", bundle: .module), Int(d) / 60))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// Per-exercise progression: best set, estimated 1RM and PR flag (GAP-10).
public struct ExerciseProgressListScreen: View {
    @Environment(WorkoutFeatureStore.self) private var workoutStore
    @State private var sessions: [WorkoutSession] = []
    @State private var loaded = false

    public init() {}

    private var summaries: [WorkoutHistory.ExerciseSummary] {
        WorkoutHistory.exerciseSummaries(from: sessions)
    }

    public var body: some View {
        List {
            if loaded && summaries.isEmpty {
                Text("noTrainingDataYet", bundle: .module)
                    .foregroundStyle(.secondary)
            }
            ForEach(summaries, id: \.exerciseId) { summary in
                NavigationLink {
                    ExerciseProgressDetailScreen(exerciseId: summary.exerciseId, sessions: sessions)
                } label: {
                    ProgressRow(
                        name: workoutStore.exercise(byId: summary.exerciseId)?.name
                            ?? String(localized: "unknownExercise", bundle: .module),
                        unit: workoutStore.exercise(byId: summary.exerciseId)?.unit ?? "kg",
                        summary: summary
                    )
                }
            }
        }
        .navigationTitle(Text("exerciseProgress", bundle: .module))
        .task {
            await workoutStore.loadExercises()
            sessions = await workoutStore.history()
            loaded = true
        }
    }
}

private struct ProgressRow: View {
    let name: String
    let unit: String
    let summary: WorkoutHistory.ExerciseSummary

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(name).font(.subheadline.weight(.semibold))
                    if summary.isPersonalBest {
                        Text("personalRecordBadge", bundle: .module)
                            .font(.caption2.bold())
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.yellow.opacity(0.25), in: Capsule())
                    }
                }
                Text("\(summary.sessionCount) sessions", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if let w = summary.bestSetWeightKg {
                Text("\(formatWeight(w)) \(weightUnitLabel(unit)) × \(summary.bestSetReps)")
                    .font(.caption.monospacedDigit())
            }
        }
    }
}

struct ExerciseProgressDetailScreen: View {
    @Environment(WorkoutFeatureStore.self) private var workoutStore
    let exerciseId: String
    let sessions: [WorkoutSession]

    private var progress: ExerciseProgress? {
        buildExerciseProgress(WorkoutHistory.trainingSessions(from: sessions))[exerciseId]
    }

    var body: some View {
        let unit = workoutStore.exercise(byId: exerciseId)?.unit ?? "kg"
        List {
            if let progress {
                let points = progress.sessions.filter { $0.e1rm != nil }
                if points.count >= 2 {
                    Section {
                        let dateLabel = String(localized: "date", bundle: .module)
                        let e1rmLabel = String(localized: "estimatedOneRepMax", bundle: .module)
                        Chart(points, id: \.day) { p in
                            LineMark(x: .value(dateLabel, p.day), y: .value(e1rmLabel, p.e1rm ?? 0))
                            PointMark(x: .value(dateLabel, p.day), y: .value(e1rmLabel, p.e1rm ?? 0))
                        }
                        .frame(height: 180)
                        .accessibilityHidden(true)
                    } header: {
                        Text("estimatedOneRepMax", bundle: .module)
                    }
                }
                Section {
                    ForEach(progress.sessions.reversed(), id: \.day) { p in
                        HStack {
                            Text(p.day.formatted(date: .abbreviated, time: .omitted))
                            Spacer()
                            if let w = p.topWeightKg {
                                Text("\(formatWeight(w)) \(weightUnitLabel(unit)) × \(p.repsAtTopWeight)")
                                    .font(.callout.monospacedDigit())
                            }
                            if let e = p.e1rm {
                                Text(formatWeight(e))
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                } header: {
                    Text("bestSet", bundle: .module)
                }
            }
        }
        .navigationTitle(Text(workoutStore.exercise(byId: exerciseId)?.name ?? ""))
    }
}
