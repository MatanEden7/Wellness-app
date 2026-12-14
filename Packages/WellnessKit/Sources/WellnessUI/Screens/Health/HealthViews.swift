import SwiftUI
import WellnessWidgetsUI
import WellnessModels
import WellnessStores
import WellnessServices

// MARK: - Settings → Apple Health

public struct AppleHealthSettingsScreen: View {
    @Environment(HealthFeatureStore.self) private var health

    public init() {}

    public var body: some View {
        Form {
            Section {
                if !health.isAvailable {
                    Text("healthUnavailable", bundle: .module).foregroundStyle(.secondary)
                } else if health.isEnabled {
                    Label {
                        Text("healthConnected", bundle: .module)
                    } icon: {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    }
                    Button(role: .destructive) { health.disconnect() } label: {
                        Text("healthDisconnect", bundle: .module)
                    }
                } else {
                    Button {
                        Task { await health.connect() }
                    } label: {
                        HStack {
                            Label(String(localized: "healthConnect", bundle: .module), systemImage: "heart.fill")
                            if health.isConnecting { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(health.isConnecting)
                }
            } footer: {
                Text("healthSettingsFooter", bundle: .module)
            }

            Section {
                LabeledContent {
                    Text("healthReadsList", bundle: .module).font(.caption).foregroundStyle(.secondary)
                } label: {
                    Text("healthReads", bundle: .module)
                }
                LabeledContent {
                    Text("healthWritesList", bundle: .module).font(.caption).foregroundStyle(.secondary)
                } label: {
                    Text("healthWrites", bundle: .module)
                }
            } footer: {
                Text("healthPermissionsNote", bundle: .module)
            }
        }
        .navigationTitle(Text("appleHealth", bundle: .module))
        .alert(Text("somethingWentWrong", bundle: .module),
               isPresented: Binding(get: { health.didFail }, set: { if !$0 { health.didFail = false } })) {
            Button { } label: { Text("ok", bundle: .module) }
        }
    }
}

// MARK: - Dashboard

/// Today's steps, active calories, exercise minutes and heart rate, as the
/// Dashboard's quick-stat cards. Nothing when Health is off or has no data.
struct HealthActivityCard: View {
    @Environment(\.wellnessTheme) private var theme
    let summary: HealthDaySummary

    var body: some View {
        if !summary.isEmpty {
            VStack(spacing: 10) {
                Label {
                    Text("healthActivityTitle", bundle: .module).font(.headline)
                } icon: {
                    Image(systemName: "heart.fill").foregroundStyle(.red)
                }
                HStack(spacing: 8) {
                    stat(summary.steps.map { $0.formatted() }, "healthSteps", "figure.walk", .green)
                    stat(summary.activeEnergyKcal.map { Int($0.rounded()).formatted() }, "healthActiveKcal", "flame.fill", .orange)
                    stat(summary.exerciseMinutes.map { Int($0.rounded()).formatted() }, "healthExerciseMinutes", "figure.run", theme.workout)
                    stat((summary.restingHeartRate ?? summary.latestHeartRate).map { Int($0.rounded()).formatted() },
                         summary.restingHeartRate != nil ? "healthRestingHeartRate" : "healthHeartRate",
                         "heart.fill", .red)
                }
            }
            .frame(maxWidth: .infinity)
            .padding()
            .themeSurfaceText(theme.surfaceHex)

            .background(theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    private func stat(_ value: String?, _ label: LocalizedStringKey, _ icon: String, _ color: Color) -> some View {
        VStack(spacing: 3) {
            Image(systemName: icon).font(.subheadline).foregroundStyle(color)
            Text(value ?? "—").font(.headline.monospacedDigit())
            Text(label, bundle: .module)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// Offers the Health connection once, until connected or dismissed.
struct HealthConnectCard: View {
    @Environment(\.wellnessTheme) private var theme
    @Environment(HealthFeatureStore.self) private var health
    @AppStorage("health_prompt_dismissed") private var dismissed = false

    var body: some View {
        if health.isAvailable && !health.isEnabled && !dismissed {
            VStack(spacing: 10) {
                Label {
                    Text("appleHealth", bundle: .module).font(.headline)
                } icon: {
                    Image(systemName: "heart.fill").foregroundStyle(.red)
                }
                Text("healthConnectPromptBody", bundle: .module)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button { Task { await health.connect() } } label: {
                        Text("healthConnect", bundle: .module)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(health.isConnecting)
                    Button { dismissed = true } label: { Text("later", bundle: .module) }
                        .buttonStyle(.bordered)
                }
                .controlSize(.small)
            }
            .padding()
            .frame(maxWidth: .infinity)
            .themeSurfaceText(theme.surfaceHex)

            .background(theme.surface(or: .regularMaterial), in: RoundedRectangle(cornerRadius: 16))
        }
    }
}

// MARK: - Workouts

struct HealthWorkoutRow: View {
    let workout: HealthWorkout

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: healthActivityIcon(workout.activity))
                .font(.title3)
                .foregroundStyle(.red)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(healthActivityLabel(workout.activity)).font(.headline)
                Text(workout.start.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(String(format: String(localized: "durationMinutes", bundle: .module), Int(workout.duration / 60)))
                    .font(.subheadline)
                Text(details).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private var details: String {
        var parts: [String] = []
        if let kcal = workout.energyKcal {
            parts.append("\(Int(kcal.rounded())) \(String(localized: "kcal", bundle: .module))")
        }
        if let km = workout.distanceKm, km > 0 {
            parts.append("\(km.formatted(.number.precision(.fractionLength(1)))) \(String(localized: "km", bundle: .module))")
        }
        if let hr = workout.averageHeartRate {
            parts.append("\(Int(hr.rounded())) \(String(localized: "bpm", bundle: .module))")
        }
        return parts.joined(separator: " · ")
    }
}

func healthActivityLabel(_ activity: HealthActivity) -> String {
    switch activity {
    case .strength: String(localized: "healthActivityStrength", bundle: .module)
    case .running:  String(localized: "healthActivityRunning", bundle: .module)
    case .walking:  String(localized: "healthActivityWalking", bundle: .module)
    case .cycling:  String(localized: "healthActivityCycling", bundle: .module)
    case .swimming: String(localized: "healthActivitySwimming", bundle: .module)
    case .hiit:     String(localized: "healthActivityHiit", bundle: .module)
    case .yoga:     String(localized: "healthActivityYoga", bundle: .module)
    case .other:    String(localized: "healthActivityOther", bundle: .module)
    }
}

func healthActivityIcon(_ activity: HealthActivity) -> String {
    switch activity {
    case .strength: "dumbbell.fill"
    case .running:  "figure.run"
    case .walking:  "figure.walk"
    case .cycling:  "figure.outdoor.cycle"
    case .swimming: "figure.pool.swim"
    case .hiit:     "figure.highintensity.intervaltraining"
    case .yoga:     "figure.yoga"
    case .other:    "figure.mixed.cardio"
    }
}
