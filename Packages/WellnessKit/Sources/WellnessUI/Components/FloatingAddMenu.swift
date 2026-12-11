import SwiftUI

/// A round "+" that floats just above the tab bar on the leading side (over the
/// Home tab — the right side in Hebrew) and opens a menu of add actions.
/// Use with `.safeAreaInset(edge: .bottom)` so the last list row can scroll clear of it.
struct FloatingAddMenu<Items: View>: View {
    @Environment(\.wellnessTheme) private var theme
    @ViewBuilder let items: () -> Items

    var body: some View {
        HStack {
            Menu {
                items()
            } label: {
                Image(systemName: "plus")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 56, height: 56)
                    .background(theme.accent, in: Circle())
                    .shadow(color: .black.opacity(0.18), radius: 8, y: 4)
            }
            .menuOrder(.fixed)
            .accessibilityLabel(Text("add", bundle: .module))
            .accessibilityIdentifier("fab.add")
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }
}
