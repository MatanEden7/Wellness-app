import SwiftUI
import WellnessServices

/// 30 / 45 / 60 minutes per workout (W-1). Shared by onboarding and Profile
/// settings so both offer the same choices.
struct SessionLengthPicker: View {
    @Binding var minutes: Int

    var body: some View {
        Picker(String(localized: "sessionLength", bundle: .module), selection: $minutes) {
            ForEach(Preferences.sessionLengthOptions, id: \.self) { option in
                Text("sessionLengthOption \(option)", bundle: .module).tag(option)
            }
        }
        .accessibilityIdentifier("onboarding.sessionLength")
    }
}
