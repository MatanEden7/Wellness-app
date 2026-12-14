import SwiftUI
import WellnessWidgetsUI
import WellnessModels
import WellnessServices
import WellnessStores

/// Water tracking on the Dashboard (W3): today's glasses against the goal, with
/// one-tap −1 / +1. Shown only while the feature is built in
/// (`ReleaseScope.showsWaterTracking`) and the user switched it on in Settings.
/// A summary card, so it is centered (docs/UI_ALIGNMENT.md).
struct WaterCard: View {
    @Environment(\.wellnessTheme) private var theme
    @Environment(\.laterFeatures) private var laterFeatures
    @Environment(WaterFeatureStore.self) private var waterStore: WaterFeatureStore?
    @AppStorage(Preferences.waterTrackingEnabledKey) private var enabled = false
    /// Tests and the tour: show the card whatever the stored switch says.
    var enabledOverride: Bool?

    var body: some View {
        if laterFeatures.showsWater(enabledByUser: enabledOverride ?? enabled), let water = waterStore {
            content(water)
                .task { await water.load() }
        }
    }

    private func content(_ water: WaterFeatureStore) -> some View {
        VStack(spacing: 10) {
            Label {
                Text("water", bundle: .module)
                    .font(.headline)
            } icon: {
                Image(systemName: "drop.fill")
                    .foregroundStyle(.cyan)
            }
            HStack(spacing: 24) {
                Button {
                    Task { await water.removeGlass() }
                } label: {
                    Image(systemName: "minus.circle.fill")
                        .font(.title)
                }
                .disabled(!water.canRemove)
                .accessibilityLabel(Text("waterRemoveGlass", bundle: .module))
                .accessibilityIdentifier("water.remove")

                VStack(spacing: 2) {
                    Text("waterGlassesOfGoal \(water.glasses) \(water.goal)", bundle: .module)
                        .font(.title3.bold())
                        .monospacedDigit()
                    Text("waterTotalMl \(water.glasses * water.glassMl)", bundle: .module)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)

                Button {
                    Task { await water.addGlass() }
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title)
                }
                .disabled(!water.canAdd)
                .accessibilityLabel(Text("waterAddGlass", bundle: .module))
                .accessibilityIdentifier("water.add")
            }
            .buttonStyle(.plain)
            .foregroundStyle(.cyan)

            ProgressView(value: water.progress)
                .tint(.cyan)
            if water.reachedGoal {
                Text("waterGoalReached", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding()
        .frame(maxWidth: .infinity)
        .themeSurfaceText(theme.surfaceHex)

        .background(theme.surface(or: .regularMaterial), in: RoundedRectangle(cornerRadius: 16))
        .accessibilityIdentifier("dashboard.water")
    }
}

/// Settings → Water (W3): the user's switch, glass size, daily goal and the
/// optional Apple Health write. Form rows, so not centered.
struct WaterSettingsSection: View {
    /// `false` under "What to show" (L14), whose own switch turns water on: this
    /// section then holds only the glass size, goal and Health write, while on.
    var showsSwitch = true
    @Environment(\.laterFeatures) private var laterFeatures
    @Environment(HealthFeatureStore.self) private var health: HealthFeatureStore?
    @AppStorage(Preferences.waterTrackingEnabledKey) private var enabled = false
    @AppStorage(Preferences.waterGlassMlKey) private var glassMl = WaterDay.defaultGlassMl
    @AppStorage(Preferences.waterGoalGlassesKey) private var goal = WaterDay.defaultGoalGlasses
    @AppStorage(Preferences.waterWritesToHealthKey) private var writesToHealth = true

    var body: some View {
        if laterFeatures.waterTracking, showsSwitch || enabled {
            Section {
                if showsSwitch {
                    Toggle(isOn: $enabled) {
                        Label(String(localized: "waterTracking", bundle: .module), systemImage: "drop")
                    }
                    .accessibilityIdentifier("settings.water")
                }
                if enabled {
                    Stepper(value: $glassMl, in: WaterDay.glassMlRange, step: 50) {
                        LabeledContent {
                            Text("waterTotalMl \(glassMl)", bundle: .module)
                        } label: {
                            Text("waterGlassSize", bundle: .module)
                        }
                    }
                    Stepper(value: $goal, in: WaterDay.goalGlassesRange) {
                        LabeledContent {
                            Text("waterGoalGlasses \(goal)", bundle: .module)
                        } label: {
                            Text("waterDailyGoal", bundle: .module)
                        }
                    }
                    if health?.isEnabled == true {
                        Toggle(isOn: $writesToHealth) {
                            Text("waterWriteToHealth", bundle: .module)
                        }
                    }
                }
            } header: {
                Text("water", bundle: .module)
            } footer: {
                Text("waterTrackingFooter", bundle: .module)
            }
            .onChange(of: enabled) { _, on in
                // Dietary water is a new Health type: ask once so writes are allowed.
                if on { Task { await health?.requestNewTypes() } }
            }
        }
    }
}
