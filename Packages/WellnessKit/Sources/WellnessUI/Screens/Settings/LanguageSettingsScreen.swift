import SwiftUI
import WellnessModels
import WellnessServices

/// Content language (the language generated foods, exercises, templates and
/// events are written in). Changing it regenerates that content in the new
/// language (SET-4); the interface language follows from the same choice on
/// next launch (SET-9). No forced restart — `exit(0)` is an App Store risk.
public struct LanguageSettingsScreen: View {
    @Environment(\.contentRegenerator) private var regenerator
    @State private var selected: AppLanguage = SetupFlags.resolvedContentLanguage()
    @State private var pending: AppLanguage?
    @State private var isWorking = false
    @State private var showDone = false
    @State private var showFailed = false

    public init() {}

    public var body: some View {
        Form {
            Section {
                Picker(String(localized: "language", bundle: .module), selection: Binding(
                    get: { selected },
                    // Only a real user choice asks — setting the initial value
                    // never triggers this, so the dialog can't appear on every
                    // visit.
                    set: { new in if new != selected { pending = new } }
                )) {
                    Text("english", bundle: .module).tag(AppLanguage.english)
                    Text("hebrewLanguage", bundle: .module).tag(AppLanguage.hebrew)
                }
                .pickerStyle(.inline)
                .labelsHidden()
                .disabled(isWorking)
            } header: {
                Text("contentLanguage", bundle: .module)
            }

            if isWorking {
                Section {
                    HStack {
                        ProgressView()
                        Text("settingUpPlan", bundle: .module).foregroundStyle(.secondary)
                    }
                }
            }

            Section {
                Text("languageNote", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(Text("language", bundle: .module))
        .confirmationDialog(
            Text("languageSwitchConfirmTitle", bundle: .module),
            isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
            titleVisibility: .visible,
            presenting: pending
        ) { language in
            Button { apply(language) } label: { Text("languageSwitchConfirm", bundle: .module) }
            Button(role: .cancel) { pending = nil } label: { Text("cancel", bundle: .module) }
        } message: { _ in
            Text("languageSwitchConfirmMessage", bundle: .module)
        }
        .alert(Text("languageChanged", bundle: .module), isPresented: $showDone) {
            Button { } label: { Text("ok", bundle: .module) }
        } message: {
            Text("languageChangedNextLaunch", bundle: .module)
        }
        .alert(Text("saveFailedTitle", bundle: .module), isPresented: $showFailed) {
            Button { } label: { Text("ok", bundle: .module) }
        }
    }

    private func apply(_ language: AppLanguage) {
        pending = nil
        isWorking = true
        Task {
            let ok = await regenerator.switchLanguage(language)
            isWorking = false
            if ok {
                selected = language
                showDone = true
            } else {
                showFailed = true
            }
        }
    }
}
