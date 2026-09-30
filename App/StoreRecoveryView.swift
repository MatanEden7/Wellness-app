import SwiftUI

/// Shown instead of the app when the data store can't be opened (DATA-9).
///
/// Nothing here deletes anything on its own: "Try again" re-opens the store, and
/// "Reset data" only runs after an explicit confirmation.
struct StoreRecoveryView: View {
    let retry: () -> Void
    /// Deletes the store files and re-opens; throws if the files couldn't be removed.
    let reset: () throws -> Void

    @State private var confirmingReset = false
    @State private var resetFailed = false

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "externaldrive.badge.exclamationmark")
                .font(.system(size: 56))
                .foregroundStyle(.orange)
                .accessibilityHidden(true)
            Text("storeRecoveryTitle")
                .font(.title2.bold())
                .multilineTextAlignment(.center)
            Text("storeRecoveryMessage")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            if resetFailed {
                Text("storeRecoveryResetFailed")
                    .font(.callout)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
            }
            Spacer()
            Button(action: retry) {
                Text("storeRecoveryTryAgain")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            Button(role: .destructive) {
                confirmingReset = true
            } label: {
                Text("storeRecoveryReset")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        }
        .padding(24)
        .confirmationDialog(
            Text("storeRecoveryConfirmTitle"),
            isPresented: $confirmingReset,
            titleVisibility: .visible
        ) {
            Button(role: .destructive) {
                do {
                    resetFailed = false
                    try reset()
                } catch {
                    resetFailed = true
                }
            } label: {
                Text("storeRecoveryConfirmAction")
            }
            Button(role: .cancel) {} label: {
                Text("storeRecoveryCancel")
            }
        } message: {
            Text("storeRecoveryConfirmMessage")
        }
    }
}
