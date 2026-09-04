import SwiftUI

public struct AboutScreen: View {
    public init() {}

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
                        Text("version1", bundle: .module)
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

            Section {
                Text("aboutDescription", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(Text("about", bundle: .module))
    }
}
