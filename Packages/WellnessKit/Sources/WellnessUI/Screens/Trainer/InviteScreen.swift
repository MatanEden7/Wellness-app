import SwiftUI
import CoreImage
import CoreImage.CIFilterBuiltins
import WellnessTrainer

/// Invite generation. §5.
///
/// The code and the QR are both produced on-device and are genuinely valid —
/// what is missing is a server to redeem them against, which is why the footer
/// says so rather than the screen pretending otherwise.
public struct InviteScreen: View {
    @State private var preset: LinkPreset
    /// Loaded from the store, not minted here: a fresh `InviteScreen` per visit
    /// used to mean a fresh invite per visit, burning the 10/hour creation
    /// limit (§5) on nothing but navigation.
    @State private var invite: Invite
    private let store: InviteStore

    public init(store: InviteStore = InviteStore()) {
        self.store = store
        let initial = LinkPreset.coach
        _preset = State(initialValue: initial)
        _invite = State(initialValue: store.current(for: initial, now: .now))
    }

    private var code: String { invite.code }
    private var inviteURL: String { "https://wellness.app/i/\(code)" }

    public var body: some View {
        Form {
            Section {
                Picker(String(localized: "invitePresetLabel", bundle: .module), selection: $preset) {
                    Text("presetViewer", bundle: .module).tag(LinkPreset.viewer)
                    Text("presetCoach", bundle: .module).tag(LinkPreset.coach)
                    Text("presetManager", bundle: .module).tag(LinkPreset.manager)
                }
                .pickerStyle(.inline)
            } header: {
                Text("inviteAccessLevel", bundle: .module)
            } footer: {
                Text(preset.detailKey, bundle: .module)
            }

            Section {
                ForEach(sortedCapabilities, id: \.self) { capability in
                    Label {
                        Text(capability.label)
                            .font(.subheadline)
                    } icon: {
                        Image(systemName: capability.isWrite ? "pencil" : "eye")
                            .foregroundStyle(capability.isWrite ? .orange : .secondary)
                    }
                }
            } header: {
                Text("inviteWhatTheyGet", bundle: .module)
            } footer: {
                // D6: the trainee accepts this set whole. Spelling it out here is
                // the same list the terms screen will show them.
                Text("inviteNoNegotiation", bundle: .module)
            }

            Section {
                VStack(spacing: 12) {
                    if let qr = qrImage(for: inviteURL) {
                        // Image(decorative:scale:) takes a CGImage, so this works
                        // on both platforms — the package builds for macOS too.
                        Image(decorative: qr, scale: 1)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 180, height: 180)
                            .accessibilityLabel(Text("inviteQRAccessibility", bundle: .module))
                    }
                    Text(InviteCode.formatted(code))
                        .font(.system(.title, design: .monospaced, weight: .semibold))
                        .textSelection(.enabled)
                        .accessibilityIdentifier("invite.code")
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)

                Button {
                    invite = store.regenerate(for: preset, now: .now)
                } label: {
                    Label(String(localized: "inviteRegenerate", bundle: .module),
                          systemImage: "arrow.clockwise")
                }
                .accessibilityIdentifier("invite.regenerate")
            } header: {
                Text("inviteScanOrType", bundle: .module)
            } footer: {
                Text("inviteNotRedeemableYet", bundle: .module)
            }
        }
        .onChange(of: preset) { _, newPreset in
            invite = store.current(for: newPreset, now: .now)
        }
        .navigationTitle(Text("trainerInvite", bundle: .module))
    }

    private var sortedCapabilities: [Capability] {
        preset.capabilities.sorted { $0.rawValue < $1.rawValue }
    }

    private func qrImage(for string: String) -> CGImage? {
        let context = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        return context.createCGImage(scaled, from: scaled.extent)
    }
}

/// Where a trainee enters the code their coach sent them.
public struct JoinWithCodeScreen: View {
    @Binding var selection: StartPath?
    @State private var typed = ""

    public init(selection: Binding<StartPath?>) {
        self._selection = selection
    }

    private var isValid: Bool { InviteCode.isValid(typed) }

    public var body: some View {
        Form {
            Section {
                // Not localized on purpose: this is a format example, not prose.
                // A Hebrew "translation" of it would be the identical string and
                // would only dilute the catalog's Hebrew-coverage check.
                TextField("ABC-123", text: $typed)
                    .accessibilityIdentifier("join.code")
                    .font(.system(.title2, design: .monospaced))
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.characters)
                    .multilineTextAlignment(.center)
                    #endif
            } header: {
                Text("joinEnterCode", bundle: .module)
            } footer: {
                // Codes are normalised before validation, so O/0 and I/1 typed
                // off a poster both resolve.
                Text("joinCodeHint", bundle: .module)
            }

            Section {
                Button {
                    // Redemption needs an account system; nothing to call yet.
                } label: {
                    Text("joinContinue", bundle: .module)
                        .frame(maxWidth: .infinity)
                }
                .accessibilityIdentifier("join.continue")
                .disabled(!isValid)
            } footer: {
                Text("joinNotRedeemableYet", bundle: .module)
            }

            Section {
                Button(role: .cancel) {
                    selection = nil
                } label: {
                    Text("back", bundle: .module)
                }
            }
        }
        .navigationTitle(Text("startPathCoachedTitle", bundle: .module))
    }
}

// MARK: - Labels

extension LinkPreset {
    var detailKey: LocalizedStringKey {
        switch self {
        case .viewer:  "presetViewerDetail"
        case .coach:   "presetCoachDetail"
        case .manager: "presetManagerDetail"
        }
    }
}

extension Capability {
    var label: String {
        switch self {
        case .readMeals:          String(localized: "capReadMeals", bundle: .module)
        case .writeMeals:         String(localized: "capWriteMeals", bundle: .module)
        case .readWorkouts:       String(localized: "capReadWorkouts", bundle: .module)
        case .writeWorkouts:      String(localized: "capWriteWorkouts", bundle: .module)
        case .readSleep:          String(localized: "capReadSleep", bundle: .module)
        case .readCalendar:       String(localized: "capReadCalendar", bundle: .module)
        case .writeCalendar:      String(localized: "capWriteCalendar", bundle: .module)
        case .readBodyweight:     String(localized: "capReadBodyweight", bundle: .module)
        case .readTemplates:      String(localized: "capReadTemplates", bundle: .module)
        case .writeTemplates:     String(localized: "capWriteTemplates", bundle: .module)
        case .readTargets:        String(localized: "capReadTargets", bundle: .module)
        case .writeTargets:       String(localized: "capWriteTargets", bundle: .module)
        case .readProfile:        String(localized: "capReadProfile", bundle: .module)
        case .writeProfile:       String(localized: "capWriteProfile", bundle: .module)
        case .writeSchedulePrefs: String(localized: "capWriteSchedulePrefs", bundle: .module)
        }
    }
}
