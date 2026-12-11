import SwiftUI
import WellnessModels
import WellnessStores

public struct SleepScreen: View {
    @Environment(SleepFeatureStore.self) private var sleepStore
    @Environment(HealthFeatureStore.self) private var health

    @AppStorage("global_timeframe_mode") private var timeframeRaw = "day"
    @AppStorage("sleep_goal_hours") private var goalHours = 8.0
    @State private var showAddSheet = false
    @State private var editingEntry: SleepEntry?

    public init() {}

    public var body: some View {
        List {
            Section {
                if timeframeRaw == "week" {
                    // Global Day/Week mode (GAP-6).
                    SleepSummaryCard(
                        primary: sleepStore.weekTotalHours,
                        primaryLabel: "sleepWeekTotal",
                        secondary: sleepStore.weekNightAverageHours,
                        secondaryLabel: "sleepAvgPerNight",
                        goalHours: goalHours,
                        progressValue: sleepStore.weekNightAverageHours
                    )
                } else {
                    SleepSummaryCard(
                        primary: sleepStore.lastNightHours,
                        primaryLabel: "lastNightLabel",
                        secondary: sleepStore.weekAvgHours,
                        secondaryLabel: "sleepAvgSevenNights",
                        goalHours: goalHours,
                        progressValue: sleepStore.lastNightHours
                    )
                }
            }

            Section {
                Stepper(value: $goalHours, in: 4...12, step: 0.5) {
                    HStack {
                        Text("sleepGoal", bundle: .module)
                        Spacer()
                        Text(hoursLabel(goalHours)).foregroundStyle(.secondary)
                    }
                }
            }

            Section {
                if let active = sleepStore.activeSleep {
                    ActiveSleepRow(entry: active) {
                        Task { await attempt { try await sleepStore.stopSleep(active.id) } }
                    }
                } else {
                    Button {
                        Task { await attempt { _ = try await sleepStore.startSleep() } }
                    } label: {
                        Label(String(localized: "startSleepTimer", bundle: .module), systemImage: "moon.zzz.fill")
                            .frame(maxWidth: .infinity)
                    }
                }
            }

            Section {
                if sleepStore.nights.isEmpty {
                    ContentUnavailableView(
                        String(localized: "noSleepDataTitle", bundle: .module),
                        systemImage: "moon.zzz",
                        description: Text("sleepHistoryEmpty", bundle: .module)
                    )
                } else {
                    ForEach(sleepStore.nights.prefix(14)) { entry in
                        if entry.isImported {
                            // From Apple Health: shown, not editable here.
                            SleepEntryRow(entry: entry)
                        } else {
                            Button {
                                editingEntry = entry
                            } label: {
                                SleepEntryRow(entry: entry)
                            }
                            .tint(.primary)
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    Task { await attempt { try await sleepStore.deleteSleep(id: entry.id) } }
                                } label: {
                                    Label(String(localized: "delete", bundle: .module), systemImage: "trash")
                                }
                            }
                            .contextMenu {
                                Button { editingEntry = entry } label: {
                                    Label(String(localized: "edit", bundle: .module), systemImage: "pencil")
                                }
                                Divider()
                                Button(role: .destructive) {
                                    Task { await attempt { try await sleepStore.deleteSleep(id: entry.id) } }
                                } label: {
                                    Label(String(localized: "delete", bundle: .module), systemImage: "trash")
                                }
                            }
                        }
                    }
                }
            } header: {
                Text("recent", bundle: .module)
            }
        }
        .navigationTitle(Text("sleep", bundle: .module))
        // Same floating "+" as Meals and Workouts.
        .safeAreaInset(edge: .bottom) {
            FloatingAddMenu {
                Button { showAddSheet = true } label: {
                    Label(String(localized: "logSleep", bundle: .module), systemImage: "bed.double")
                }
                if sleepStore.activeSleep == nil {
                    Button {
                        Task { await attempt { _ = try await sleepStore.startSleep() } }
                    } label: {
                        Label(String(localized: "startSleepTimer", bundle: .module), systemImage: "moon.zzz.fill")
                    }
                }
            }
        }
        .alert(Text("somethingWentWrong", bundle: .module),
               isPresented: Binding(get: { sleepStore.didFail },
                                    set: { if !$0 { sleepStore.didFail = false } })) {
            Button { } label: { Text("ok", bundle: .module) }
        } message: {
            Text("saveFailed", bundle: .module)
        }
        .sheet(isPresented: $showAddSheet) {
            NavigationStack {
                AddSleepSheet()
            }
        }
        .sheet(item: $editingEntry) { entry in
            NavigationStack {
                AddSleepSheet(entry: entry)
            }
        }
        .refreshable {
            await sleepStore.load()
            await health.refresh()
        }
    }

    private func attempt(_ op: () async throws -> Void) async {
        do { try await op() } catch { sleepStore.didFail = true }
    }
}

/// "7.5h" with the localized short-hours suffix (L10N-1).
func hoursLabel(_ hours: Double) -> String {
    String(format: "%.1f", hours) + String(localized: "hoursShort", bundle: .module)
}

struct SleepSummaryCard: View {
    @Environment(\.wellnessTheme) private var theme
    let primary: Double?
    let primaryLabel: LocalizedStringKey
    let secondary: Double?
    let secondaryLabel: LocalizedStringKey
    let goalHours: Double
    /// The value compared with the goal (last night, or the week's nightly average).
    let progressValue: Double?

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 24) {
                VStack(spacing: 4) {
                    Image(systemName: "moon.fill")
                        .foregroundStyle(theme.sleep)
                    Text(primary.map(hoursLabel) ?? "—")
                        .font(.title2.bold())
                    Text(primaryLabel, bundle: .module)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)

                Divider()

                VStack(spacing: 4) {
                    Image(systemName: "chart.bar.fill")
                        .foregroundStyle(theme.sleep)
                    Text(secondary.map(hoursLabel) ?? "—")
                        .font(.title2.bold())
                    Text(secondaryLabel, bundle: .module)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
            }

            if let value = progressValue, goalHours > 0 {
                VStack(spacing: 4) {
                    ProgressView(value: min(1, max(0, value / goalHours)))
                        .tint(value >= goalHours ? .green : .indigo)
                    HStack(spacing: 4) {
                        Text("sleepGoal", bundle: .module)
                        Text("\(hoursLabel(value)) / \(hoursLabel(goalHours))")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 8)
    }
}

struct ActiveSleepRow: View {
    let entry: SleepEntry
    let onStop: () -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text("sleepingEllipsis", bundle: .module)
                    .font(.headline)
                Text("sleepSince \(entry.startedAt.formatted(date: .omitted, time: .shortened))", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                onStop()
            } label: {
                Text("stop", bundle: .module)
            }
            .buttonStyle(.borderedProminent)
        }
    }
}

struct SleepEntryRow: View {
    let entry: SleepEntry

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(entry.startedAt.formatted(date: .abbreviated, time: .omitted))
                        .font(.subheadline)
                    if entry.isImported {
                        Image(systemName: "heart.fill")
                            .font(.caption2)
                            .foregroundStyle(.red)
                            .accessibilityLabel(Text("fromAppleHealth", bundle: .module))
                    }
                }
                if let hours = entry.durationInHours {
                    Text(hoursLabel(hours))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if let note = entry.note, !note.isEmpty {
                    Text(note)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }
            Spacer()
            if let quality = entry.quality {
                StarRating(value: quality)
            }
        }
    }
}

struct StarRating: View {
    let value: Int

    var body: some View {
        HStack(spacing: 2) {
            ForEach(1...5, id: \.self) { star in
                Image(systemName: star <= value ? "star.fill" : "star")
                    .font(.caption2)
                    .foregroundStyle(star <= value ? .yellow : .secondary.opacity(0.3))
            }
        }
    }
}
