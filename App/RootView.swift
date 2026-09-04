import SwiftUI
import WellnessUI
import WellnessStores

struct RootView: View {
    @Environment(ProfileFeatureStore.self) private var profileStore

    /// The starting path chosen on first launch (D22). Not a permanent role:
    /// D2 and D19 make a role a property of a relationship, so this only decides
    /// which door the user comes in through.
    @AppStorage("start_path") private var startPathRaw = ""

    private var startPath: Binding<StartPath?> {
        Binding(
            get: { StartPath(rawValue: startPathRaw) },
            set: { startPathRaw = $0?.rawValue ?? "" }
        )
    }

    var body: some View {
        if profileStore.hasProfile {
            AppShell()
        } else {
            NavigationStack {
                switch startPath.wrappedValue {
                case .none:
                    StartPathScreen(path: startPath)
                case .solo:
                    OnboardingScreen()
                case .coached:
                    // Real code-entry UI. Redemption is what needs the account
                    // system, not the screen.
                    JoinWithCodeScreen(selection: startPath)
                case .trainer:
                    TrainerRosterScreen(onBack: { startPath.wrappedValue = nil })
                }
            }
        }
    }
}
