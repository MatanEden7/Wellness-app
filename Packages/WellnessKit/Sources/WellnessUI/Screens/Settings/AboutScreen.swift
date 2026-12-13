import SwiftUI

public struct AboutScreen: View {
    public init() {}

    /// Real marketing version from the app bundle (was hardcoded "Version 1.0").
    static var shortVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
    }

    public var body: some View {
        Form {
            Section {
                HStack {
                    Spacer()
                    VStack(spacing: 8) {
                        Image(systemName: "heart.circle.fill")
                            .font(.system(size: 64))
                            .foregroundStyle(.pink)
                        Text("wellnessX", bundle: .module)
                            .font(.title.bold())
                        Text(String(format: String(localized: "versionValue", bundle: .module), Self.shortVersion))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(.vertical, 16)
            }

            Section {
                LabeledContent(String(localized: "build", bundle: .module), value: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—")
                LabeledContent(String(localized: "iosRequirement", bundle: .module), value: "18.0+")
            }

            // Credit for the food data: Tzameret's open licence requires it (L5).
            Section {
                Text("dataSourcesTzameret", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("dataSourcesUSDA", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } header: {
                Text("dataSources", bundle: .module)
            }
            .accessibilityIdentifier("aboutDataSources")

            Section {
                Text("aboutDescription", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("notMedicalAdvice", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(Text("about", bundle: .module))
    }
}
