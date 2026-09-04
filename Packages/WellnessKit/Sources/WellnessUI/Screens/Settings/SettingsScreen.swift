import SwiftUI
import WellnessModels
import WellnessStores

public struct SettingsScreen: View {
    @Environment(ProfileFeatureStore.self) private var profileStore
    @AppStorage("global_timeframe_mode") private var timeframeRaw = "day"

    public init() {}

    public var body: some View {
        Form {
            Section {
                NavigationLink(value: AppRoute.settingsProfile) {
                    Label(String(localized: "profile", bundle: .module), systemImage: "person")
                }
                NavigationLink(value: AppRoute.settingsNotifications) {
                    Label(String(localized: "notifications", bundle: .module), systemImage: "bell")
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

            Section {
                NavigationLink(value: AppRoute.settingsAppearance) {
                    Label(String(localized: "appearance", bundle: .module), systemImage: "paintbrush")
                }
                NavigationLink(value: AppRoute.settingsLanguage) {
                    Label(String(localized: "language", bundle: .module), systemImage: "globe")
                }
            }

            Section {
                NavigationLink(value: AppRoute.settingsBackup) {
                    Label(String(localized: "backupAndRestore", bundle: .module), systemImage: "arrow.up.doc")
                }
            }

            Section {
                NavigationLink(value: AppRoute.settingsAbout) {
                    Label(String(localized: "about", bundle: .module), systemImage: "info.circle")
                }
            }
        }
        .navigationTitle(Text("settings", bundle: .module))
    }
}
