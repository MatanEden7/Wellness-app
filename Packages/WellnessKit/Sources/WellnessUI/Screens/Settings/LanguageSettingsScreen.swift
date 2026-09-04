import SwiftUI
import WellnessModels

public struct LanguageSettingsScreen: View {
    @AppStorage("content_language") private var contentLanguage = "en"
    @State private var selectedLanguage: String = ""
    @State private var showRestartAlert = false

    public init() {}

    public var body: some View {
        Form {
            Section {
                Picker(String(localized: "language", bundle: .module), selection: $selectedLanguage) {
                    Text("english", bundle: .module).tag("en")
                    Text("hebrewLanguage", bundle: .module).tag("he")
                }
                .pickerStyle(.inline)
                .labelsHidden()
                .onChange(of: selectedLanguage) { _, newValue in
                    guard !newValue.isEmpty else { return }
                    contentLanguage = newValue
                    UserDefaults.standard.set([newValue], forKey: "AppleLanguages")
                    UserDefaults.standard.set(newValue == "he" ? "he_IL" : "en_US", forKey: "AppleLocale")
                    UserDefaults.standard.synchronize()
                    showRestartAlert = true
                }
            } header: {
                Text("contentLanguage", bundle: .module)
            }

            Section {
                Text("languageNote", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(Text("language", bundle: .module))
        .onAppear {
            selectedLanguage = contentLanguage
        }
        .alert(Text("languageChanged", bundle: .module), isPresented: $showRestartAlert) {
            Button {
                exit(0)
            } label: {
                Text("restartNow", bundle: .module)
            }
            Button(role: .cancel) { } label: {
                Text("later", bundle: .module)
            }
        } message: {
            Text("languageChangedMessage", bundle: .module)
        }
    }
}
