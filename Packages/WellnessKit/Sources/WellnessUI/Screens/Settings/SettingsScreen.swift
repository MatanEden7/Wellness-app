import SwiftUI
import WellnessModels
import WellnessStores
import WellnessServices

public struct SettingsScreen: View {
    @Environment(ProfileFeatureStore.self) private var profileStore
    @AppStorage("global_timeframe_mode") private var timeframeRaw = "day"
    @AppStorage(Preferences.micronutrientsEnabledKey) private var micronutrientsEnabled = false
    @Environment(\.proFeatures) private var proFeatures
    @Environment(ProStore.self) private var proStore: ProStore?
    /// Settings → "What to show" at the top (L14); off: the layout as before.
    @Environment(\.showsAreaChoices) private var showsAreaChoices

    public init() {}

    public var body: some View {
        Form {
            if showsAreaChoices {
                AreaChoicesSection()
                // Water's glass size and goal, under its switch above.
                WaterSettingsSection(showsSwitch: false)
            }

            Section {
                NavigationLink(value: AppRoute.settingsProfile) {
                    Label(String(localized: "profile", bundle: .module), systemImage: "person")
                }
                NavigationLink(value: AppRoute.settingsNotifications) {
                    Label(String(localized: "notifications", bundle: .module), systemImage: "bell")
                }
                NavigationLink(value: AppRoute.settingsHealth) {
                    Label(String(localized: "appleHealth", bundle: .module), systemImage: "heart")
                }
            }

            // Settings → Pro, only once the subscription is on (ReleaseScope.proSubscription).
            if let proStore, proStore.isEnabled {
                Section {
                    ProSettingsRow(proStore: proStore)
                }
            }

            Section(header: Text("dashboardTimeframe", bundle: .module)) {
                Picker(selection: $timeframeRaw) {
                    Text("timeframeDay", bundle: .module).tag("day")
                    Text("timeframeWeek", bundle: .module).tag("week")
                } label: {
                    Label(String(localized: "dashboardTimeframe", bundle: .module), systemImage: "calendar")
                }
                .pickerStyle(.segmented)
            }

            // Vitamins & minerals is a Pro feature (ReleaseScope.proMicronutrients).
            // With "What to show" on, its switch lives there instead.
            if !showsAreaChoices, proFeatures.micronutrients {
            Section {
                Toggle(isOn: $micronutrientsEnabled) {
                    Label(String(localized: "micronutrientsToggle", bundle: .module), systemImage: "pills")
                }
                .accessibilityIdentifier("settings.micronutrients")
            } header: {
                Text("nutrition", bundle: .module)
            } footer: {
                Text("micronutrientsToggleFooter", bundle: .module)
            }
            } else if !showsAreaChoices, proFeatures.isLocked(.micronutrients) {
                Section {
                    ProLockedEntry(feature: .micronutrients) {
                        Label(String(localized: "micronutrientsToggle", bundle: .module), systemImage: "pills")
                    }
                } header: {
                    Text("nutrition", bundle: .module)
                }
            }

            // Water tracking (W3): hidden while ReleaseScope.showsWaterTracking is off.
            if !showsAreaChoices {
                WaterSettingsSection()
            }

            Section {
                NavigationLink(value: AppRoute.settingsAppearance) {
                    Label(String(localized: "appearance", bundle: .module), systemImage: "paintbrush")
                }
                // Parked while the release is Hebrew only (ReleaseScope).
                if ReleaseScope.fixedLanguage == nil {
                    NavigationLink(value: AppRoute.settingsLanguage) {
                        Label(String(localized: "language", bundle: .module), systemImage: "globe")
                    }
                }
            }

            Section {
                NavigationLink(value: AppRoute.settingsBackup) {
                    Label(String(localized: "backupAndRestore", bundle: .module), systemImage: "arrow.up.doc")
                }
            }

            Section {
                NavigationLink(value: AppRoute.settingsPrivacyPolicy) {
                    Label(String(localized: "privacyPolicy", bundle: .module), systemImage: "hand.raised")
                }
                NavigationLink(value: AppRoute.settingsAccessibilityStatement) {
                    Label(String(localized: "accessibilityStatement", bundle: .module), systemImage: "accessibility")
                }
            } header: {
                Text("privacyAndLegal", bundle: .module)
            } footer: {
                Text("notMedicalAdvice", bundle: .module)
            }

            Section {
                FeedbackButton()
                NavigationLink(value: AppRoute.settingsAbout) {
                    Label(String(localized: "about", bundle: .module), systemImage: "info.circle")
                }
            } footer: {
                Text("feedbackFooter", bundle: .module)
            }
        }
        .navigationTitle(Text("settings", bundle: .module))
    }
}
