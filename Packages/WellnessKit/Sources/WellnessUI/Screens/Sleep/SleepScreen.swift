import SwiftUI
import WellnessModels
import WellnessStores

public struct SleepScreen: View {
    @Environment(SleepFeatureStore.self) private var sleepStore

    @State private var showAddSheet = false
    @State private var editingEntry: SleepEntry?

    public init() {}

    public var body: some View {
        List {
            Section {
                SleepSummaryCard(
                    lastNight: sleepStore.lastNightHours,
                    weekAvg: sleepStore.weekAvgHours
                )
            }

            Section {
                if let active = sleepStore.activeSleep {
                    ActiveSleepRow(entry: active) {
                        Task { try? await sleepStore.stopSleep(active.id) }
                    }
                } else {
                    Button {
                        Task { _ = try? await sleepStore.startSleep() }
                    } label: {
                        Label(String(localized: "startSleepTimer", bundle: .module), systemImage: "moon.zzz.fill")
                    }
                }
            }

            Section {
                if sleepStore.recentEntries.filter({ $0.endedAt != nil }).isEmpty {
                    ContentUnavailableView(
                        String(localized: "noSleepDataTitle", bundle: .module),
                        systemImage: "moon.zzz",
                        description: Text("sleepHistoryEmpty", bundle: .module)
                    )
                } else {
                    ForEach(sleepStore.recentEntries.filter({ $0.endedAt != nil }).prefix(14)) { entry in
                        Button {
                            editingEntry = entry
                        } label: {
                            SleepEntryRow(entry: entry)
                        }
                        .tint(.primary)
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                Task { try? await sleepStore.deleteSleep(id: entry.id) }
                            } label: {
                                Label(String(localized: "delete", bundle: .module), systemImage: "trash")
                            }
                        }
                    }
                }
            } header: {
                Text("recent", bundle: .module)
            }
        }
        .navigationTitle(Text("sleep", bundle: .module))
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button { showAddSheet = true } label: {
                    Image(systemName: "plus")
                }
            }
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
        .refreshable { await sleepStore.load() }
    }
}

struct SleepSummaryCard: View {
    let lastNight: Double?
    let weekAvg: Double?

    var body: some View {
        HStack(spacing: 24) {
            VStack(spacing: 4) {
                Image(systemName: "moon.fill")
                    .foregroundStyle(.indigo)
                Text(lastNight.map { String(format: "%.1fh", $0) } ?? "—")
                    .font(.title2.bold())
                Text("lastNightLabel", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)

            Divider()

            VStack(spacing: 4) {
                Image(systemName: "chart.bar.fill")
                    .foregroundStyle(.indigo)
                Text(weekAvg.map { String(format: "%.1fh", $0) } ?? "—")
                    .font(.title2.bold())
                Text("sleepAvgSevenNights", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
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
                Text(entry.startedAt.formatted(date: .abbreviated, time: .omitted))
                    .font(.subheadline)
                if let hours = entry.durationInHours {
                    Text(String(format: "%.1fh", hours))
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
