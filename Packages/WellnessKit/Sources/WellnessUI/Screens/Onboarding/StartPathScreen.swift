import SwiftUI
import WellnessModels

/// The first screen a new user sees — D22 in `docs/TRAINER_PLATFORM_PLAN.md`.
///
/// This picks a *starting path*, not a permanent role. D2 and D19 are explicit
/// that a role is a property of a relationship rather than of a person: the same
/// account can coach clients and be coached by someone else. Nothing chosen here
/// is irreversible, and the screen says so.
public enum StartPath: String, CaseIterable, Sendable {
    case solo
    case coached
    case trainer
}

public struct StartPathScreen: View {
    @Binding var path: StartPath?

    public init(path: Binding<StartPath?>) {
        self._path = path
    }

    public var body: some View {
        VStack(spacing: 0) {
            header

            List {
                Section {
                    choice(
                        .solo,
                        icon: "figure.run",
                        title: "startPathSoloTitle",
                        detail: "startPathSoloDetail"
                    )
                    choice(
                        .coached,
                        icon: "person.2",
                        title: "startPathCoachedTitle",
                        detail: "startPathCoachedDetail"
                    )
                    choice(
                        .trainer,
                        icon: "list.bullet.clipboard",
                        title: "startPathTrainerTitle",
                        detail: "startPathTrainerDetail"
                    )
                } footer: {
                    Text("startPathChangeLater", bundle: .module)
                        .font(.footnote)
                }
            }
        }
    }

    private var header: some View {
        VStack(spacing: 8) {
            Image(systemName: "heart.text.square")
                .font(.system(size: 44))
                .foregroundStyle(.tint)
                .padding(.top, 32)
            Text("welcome", bundle: .module)
                .font(.largeTitle.bold())
            Text("startPathSubtitle", bundle: .module)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 8)
    }

    private func choice(
        _ value: StartPath,
        icon: String,
        title: LocalizedStringKey,
        detail: LocalizedStringKey
    ) -> some View {
        Button {
            path = value
        } label: {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: icon)
                    .font(.title2)
                    .foregroundStyle(.tint)
                    .frame(width: 32)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title, bundle: .module)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text(detail, bundle: .module)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .padding(.top, 4)
            }
            .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
        // Tests query identifiers, not localized text — the Hebrew copy is
        // still being revised and a test that asserts on it breaks every time
        // a word improves.
        .accessibilityIdentifier("startPath.\(value.rawValue)")
    }
}

/// Shown for the two paths that need the account system. Deliberately honest
/// rather than a fake flow: linking cannot work until T0–T2 of the platform plan
/// exist (Supabase project, auth, invites).
public struct StartPathUnavailableScreen: View {
    let path: StartPath
    @Binding var selection: StartPath?

    public init(path: StartPath, selection: Binding<StartPath?>) {
        self.path = path
        self._selection = selection
    }

    public var body: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "clock.badge.questionmark")
                .font(.system(size: 44))
                .foregroundStyle(.secondary)
            Text(path == .coached ? "startPathCoachedTitle" : "startPathTrainerTitle", bundle: .module)
                .font(.title2.bold())
            Text("startPathNeedsAccount", bundle: .module)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Spacer()
            Button {
                selection = nil
            } label: {
                Text("back", bundle: .module)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .padding()
        }
    }
}
