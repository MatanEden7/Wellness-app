import SwiftUI
import WellnessModels
import WellnessStores
import WellnessServices

/// Settings → "What to show" (L14, `docs/FEATURE_BRIEFS.md` §22): one switch per
/// area, then water and (when available) vitamins and intermittent fasting. Off hides the area and quiets its
/// reminders; nothing is deleted. The switch of the last main area still shown is
/// disabled, with the reason under it. Form rows, so not centered.
struct AreaChoicesSection: View {
    @StoredAreaChoices private var stored
    @Environment(\.proFeatures) private var proFeatures
    @Environment(\.laterFeatures) private var laterFeatures
    @Environment(HealthFeatureStore.self) private var health: HealthFeatureStore?
    @AppStorage(Preferences.waterTrackingEnabledKey) private var waterEnabled = false
    @AppStorage(Preferences.micronutrientsEnabledKey) private var micronutrientsEnabled = false
    @AppStorage(Preferences.fastingShownKey) private var fastingShown = true

    var body: some View {
        Section {
            ForEach(AppArea.allCases, id: \.self) { area in
                row(area)
            }
            if laterFeatures.waterTracking {
                Toggle(isOn: $waterEnabled) {
                    Label(String(localized: "waterTracking", bundle: .module), systemImage: "drop")
                }
                .accessibilityIdentifier("settings.water")
            }
            // Vitamins & minerals is a Pro feature (ReleaseScope.proMicronutrients).
            if proFeatures.micronutrients {
                Toggle(isOn: $micronutrientsEnabled) {
                    Label(String(localized: "micronutrientsToggle", bundle: .module), systemImage: "pills")
                }
                .accessibilityIdentifier("settings.micronutrients")
            } else if proFeatures.isLocked(.micronutrients) {
                ProLockedEntry(feature: .micronutrients) {
                    Label(String(localized: "micronutrientsToggle", bundle: .module), systemImage: "pills")
                }
            }
            // Intermittent fasting's Home card is a Pro feature (ReleaseScope.proFasting).
            if proFeatures.fasting {
                Toggle(isOn: $fastingShown) {
                    Label(String(localized: "fastingTitle", bundle: .module), systemImage: "timer")
                }
                .accessibilityIdentifier("settings.fasting")
            } else if proFeatures.isLocked(.fasting) {
                ProLockedEntry(feature: .fasting) {
                    Label(String(localized: "fastingTitle", bundle: .module), systemImage: "timer")
                }
            }
        } header: {
            Text("areasSectionTitle", bundle: .module)
        } footer: {
            Text("areasFooter", bundle: .module)
        }
        .onChange(of: waterEnabled) { _, on in
            // Dietary water is a new Health type: ask once so writes are allowed.
            if on { Task { await health?.requestNewTypes() } }
        }
    }

    private func row(_ area: AppArea) -> some View {
        let locked = !stored.canHide(area)
        return Toggle(isOn: Binding(
            get: { stored.shows(area) },
            set: { _stored.store(stored.setting(area, shown: $0)) }
        )) {
            VStack(alignment: .leading, spacing: 2) {
                Label(Self.title(area), systemImage: Self.icon(area))
                if locked {
                    Text("areaLastMainReason", bundle: .module)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .disabled(locked)
        .accessibilityIdentifier("settings.area.\(area.rawValue)")
    }

    static func title(_ area: AppArea) -> String {
        switch area {
        case .meals: String(localized: "areaMeals", bundle: .module)
        case .workouts: String(localized: "areaWorkouts", bundle: .module)
        case .sleep: String(localized: "areaSleep", bundle: .module)
        case .bodyWeight: String(localized: "areaBodyWeight", bundle: .module)
        case .schedule: String(localized: "areaSchedule", bundle: .module)
        case .insights: String(localized: "areaInsights", bundle: .module)
        }
    }

    static func icon(_ area: AppArea) -> String {
        switch area {
        case .meals: AppTab.meals.icon
        case .workouts: AppTab.workouts.icon
        case .sleep: AppTab.sleep.icon
        case .bodyWeight: "scalemass"
        case .schedule: "calendar"
        case .insights: "lightbulb"
        }
    }
}
