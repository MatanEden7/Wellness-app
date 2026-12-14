import SwiftUI
import WellnessWidgetsUI
import WellnessDomain
import WellnessModels
import WellnessServices
import WellnessStores

// Intermittent fasting (Pro, `ReleaseScope.proFasting`, F5): the Home card, the
// fasting screen (start / stop, presets, history) and the notification copy.

/// The app's "fast complete" notifier, with copy from this module's catalog.
public enum FastingNotifications {
    public static func notifier() -> FastingEndNotifier {
        FastingEndNotifier(copy: copy)
    }

    /// Title and body for a fast of `hours`.
    static let copy: @Sendable (Int) -> (title: String, body: String) = { hours in
        (String(localized: "fastingNotificationTitle", bundle: .module),
         String(localized: "fastingNotificationBody \(hours)", bundle: .module))
    }
}

enum FastingFormat {
    /// "16:05" — hours and minutes, for a running clock.
    static func clock(_ interval: TimeInterval) -> String {
        let minutes = Int(interval / 60)
        return String(format: "%d:%02d", minutes / 60, minutes % 60)
    }

    static func presetLabel(_ preset: FastingPreset) -> String {
        preset == .custom ? String(localized: "fastingPresetCustom", bundle: .module) : preset.rawValue
    }

    static func hours(_ value: Double) -> String {
        "\(value.formatted(.number.precision(.fractionLength(0...1)))) \(String(localized: "hoursShort", bundle: .module))"
    }
}

/// A progress ring with the elapsed time in it.
struct FastingRing: View {
    let session: FastingSession
    let now: Date
    var size: CGFloat = 120

    var body: some View {
        let reached = session.reachedTarget(at: now)
        ZStack {
            Circle().stroke(Color.orange.opacity(0.2), lineWidth: 10)
            Circle()
                .trim(from: 0, to: session.progress(at: now))
                .stroke(reached ? Color.green : Color.orange,
                        style: StrokeStyle(lineWidth: 10, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 2) {
                Text(FastingFormat.clock(session.elapsed(at: now)))
                    .font(.title2.bold())
                    .monospacedDigit()
                Text(FastingFormat.presetLabel(session.preset))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("fastingElapsed", bundle: .module))
        .accessibilityValue(FastingFormat.clock(session.elapsed(at: now)))
    }
}

/// What a running fast shows: ring, time left / reached, end time.
struct FastingStatus: View {
    let session: FastingSession
    let now: Date

    var body: some View {
        VStack(spacing: 8) {
            FastingRing(session: session, now: now)
            if session.reachedTarget(at: now) {
                Text("fastingReached", bundle: .module)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.green)
            } else {
                Text("fastingRemaining \(FastingFormat.clock(session.remaining(at: now)))", bundle: .module)
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            }
            Text("fastingEndsAt \(session.targetEnd.formatted(date: .omitted, time: .shortened))", bundle: .module)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }
}

/// Home card (centered, docs/UI_ALIGNMENT.md): the running fast with its ring and an
/// End button, or a one-tap start with the last preset. Opens the fasting screen.
/// Shown while `proFeatures.fasting` is on and the user left it on under
/// Settings → What to show.
struct FastingCard: View {
    @Environment(\.wellnessTheme) private var theme
    @Environment(\.proFeatures) private var proFeatures
    @Environment(FastingFeatureStore.self) private var fastingStore: FastingFeatureStore?
    @AppStorage(Preferences.fastingShownKey) private var shown = true

    var body: some View {
        if proFeatures.showsFasting(enabledByUser: shown), let fasting = fastingStore {
            content(fasting)
                .task { await fasting.load() }
        }
    }

    private func content(_ fasting: FastingFeatureStore) -> some View {
        VStack(spacing: 10) {
            Label {
                Text("fastingTitle", bundle: .module).font(.headline)
            } icon: {
                Image(systemName: "timer").foregroundStyle(.orange)
            }
            TimelineView(.periodic(from: .now, by: 30)) { context in
                if let active = fasting.active {
                    VStack(spacing: 10) {
                        FastingStatus(session: active, now: context.date)
                        Button {
                            Task { await fasting.stop() }
                        } label: {
                            Text("fastingStop", bundle: .module)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.orange)
                        .accessibilityIdentifier("fasting.stop")
                    }
                } else {
                    VStack(spacing: 8) {
                        Text("fastingIdleHint", bundle: .module)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        Button {
                            Task { await fasting.start(preset: fasting.preset) }
                        } label: {
                            Text("fastingStartPreset \(FastingFormat.presetLabel(fasting.preset))", bundle: .module)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.orange)
                        .accessibilityIdentifier("fasting.start")
                    }
                }
            }
            NavigationLink {
                FastingScreen()
            } label: {
                Text("fastingDetails", bundle: .module).font(.subheadline)
            }
            .accessibilityIdentifier("fasting.details")
        }
        .padding()
        .frame(maxWidth: .infinity)
        .themeSurfaceText(theme.surfaceHex)

        .background(theme.surface(or: .regularMaterial), in: RoundedRectangle(cornerRadius: 16))
        .accessibilityIdentifier("dashboard.fasting")
    }
}

/// The fasting screen: the running fast (or the start form with presets and a
/// start time), the summary and the history. List rows are form rows (not
/// centered); the status block on top is a summary (centered).
struct FastingScreen: View {
    @Environment(FastingFeatureStore.self) private var fastingStore: FastingFeatureStore?
    @State private var preset: FastingPreset = .sixteenEight
    @State private var customHours = FastingPreset.defaultCustomHours
    @State private var startedAt = Date.now
    @State private var didLoadChoice = false

    var body: some View {
        if let fasting = fastingStore {
            list(fasting)
                .task {
                    await fasting.load()
                    if !didLoadChoice {
                        preset = fasting.preset
                        customHours = fasting.customHours
                        didLoadChoice = true
                    }
                }
                .alert(Text("somethingWentWrong", bundle: .module),
                       isPresented: Binding(get: { fasting.didFail }, set: { if !$0 { fasting.didFail = false } })) {
                    Button { } label: { Text("ok", bundle: .module) }
                } message: {
                    Text("loadFailed", bundle: .module)
                }
        }
    }

    private func list(_ fasting: FastingFeatureStore) -> some View {
        List {
            if let active = fasting.active {
                Section {
                    TimelineView(.periodic(from: .now, by: 30)) { context in
                        FastingStatus(session: active, now: context.date)
                    }
                    .padding(.vertical, 8)
                    Button {
                        Task { await fasting.stop() }
                    } label: {
                        Text("fastingStop", bundle: .module).frame(maxWidth: .infinity)
                    }
                    .accessibilityIdentifier("fasting.screen.stop")
                }
            } else {
                startSection(fasting)
            }

            if fasting.summary.finished > 0 {
                Section {
                    HStack(spacing: 8) {
                        MacroStat(label: "fastingStatCompleted", value: "\(fasting.summary.completed)", color: .green)
                        MacroStat(label: "fastingStatAverage",
                                  value: fasting.summary.averageHours.map(FastingFormat.hours) ?? "—",
                                  color: .orange)
                        MacroStat(label: "fastingStatLongest",
                                  value: fasting.summary.longestHours.map(FastingFormat.hours) ?? "—",
                                  color: .orange)
                        MacroStat(label: "fastingStatStreak", value: "\(fasting.summary.streakDays)", color: .orange)
                    }
                    .frame(maxWidth: .infinity)
                }
            }

            Section {
                if fasting.history.isEmpty {
                    Text("fastingHistoryEmpty", bundle: .module)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(fasting.history) { session in
                        historyRow(session)
                    }
                    .onDelete { offsets in
                        let ids = offsets.map { fasting.history[$0].id }
                        Task { for id in ids { await fasting.delete(id: id) } }
                    }
                }
            } header: {
                Text("fastingHistory", bundle: .module)
            } footer: {
                Text("fastingDisclaimer", bundle: .module)
            }
        }
        .navigationTitle(Text("fastingTitle", bundle: .module))
    }

    private func startSection(_ fasting: FastingFeatureStore) -> some View {
        Section {
            Picker(String(localized: "fastingPreset", bundle: .module), selection: $preset) {
                ForEach(FastingPreset.allCases, id: \.self) { p in
                    Text(FastingFormat.presetLabel(p)).tag(p)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("fasting.preset")
            if preset == .custom {
                Stepper(value: $customHours, in: FastingPreset.customHoursRange) {
                    Text("fastingCustomHours \(customHours)", bundle: .module)
                }
            }
            DatePicker(String(localized: "fastingStartedAt", bundle: .module), selection: $startedAt,
                       in: Date.now.addingTimeInterval(-FastingFeatureStore.maxBackdate)...Date.now)
            Button {
                Task {
                    await fasting.start(preset: preset, customHours: customHours, startedAt: startedAt)
                    startedAt = .now
                }
            } label: {
                Text("fastingStart", bundle: .module).frame(maxWidth: .infinity)
            }
            .accessibilityIdentifier("fasting.screen.start")
        } footer: {
            Text("fastingIdleHint", bundle: .module)
        }
    }

    private func historyRow(_ session: FastingSession) -> some View {
        let end = session.endedAt ?? session.startedAt
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(session.startedAt.formatted(date: .abbreviated, time: .shortened))
                Text(FastingFormat.presetLabel(session.preset))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(FastingFormat.clock(end.timeIntervalSince(session.startedAt)))
                .monospacedDigit()
            if session.reachedTarget(at: end) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .accessibilityLabel(Text("fastingReachedBadge", bundle: .module))
            }
        }
        .accessibilityElement(children: .combine)
    }
}
