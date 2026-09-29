import SwiftUI

/// Applies the saved theme and accent colour to everything below it. Attached
/// once at the app root (`AppShell`); reading `@AppStorage` here makes the change
/// live the moment Appearance is edited (GAP-3, UI-5).
struct AppearanceModifier: ViewModifier {
    @AppStorage("appearance_mode") private var appearanceRaw = "system"
    @AppStorage("accentColorHex") private var accentColorHex = "007AFF"

    func body(content: Content) -> some View {
        content
            .preferredColorScheme(AppearanceSettings.colorScheme(for: appearanceRaw))
            .tint(Color(hex: accentColorHex))
    }
}

enum AppearanceSettings {
    /// nil = follow the system.
    static func colorScheme(for raw: String) -> ColorScheme? {
        switch raw {
        case "light": .light
        case "dark":  .dark
        default:      nil
        }
    }
}

extension Color {
    /// "RRGGBB" (optionally "#"-prefixed). Malformed input falls back to the
    /// system blue rather than black.
    init(hex: String) {
        var text = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("#") { text.removeFirst() }
        var value: UInt64 = 0
        guard text.count == 6, Scanner(string: text).scanHexInt64(&value) else {
            self = .blue
            return
        }
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}

public struct AppearanceSettingsScreen: View {
    @AppStorage("appearance_mode") private var appearanceRaw = "system"
    @AppStorage("accentColorHex") private var accentColorHex = "007AFF"

    private let accentOptions: [(String, Color)] = [
        ("007AFF", .blue),
        ("34C759", .green),
        ("FF9500", .orange),
        ("FF2D55", .pink),
        ("AF52DE", .purple),
        ("FF3B30", .red),
        ("5AC8FA", .cyan),
        ("FFD60A", .yellow),
    ]

    public init() {}

    public var body: some View {
        Form {
            Section {
                Picker(selection: $appearanceRaw) {
                    Text("themeSystem", bundle: .module).tag("system")
                    Text("themeLight", bundle: .module).tag("light")
                    Text("themeDark", bundle: .module).tag("dark")
                } label: {
                    Text("themeSection", bundle: .module)
                }
                .pickerStyle(.segmented)
                Text("systemAppearanceNote", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } header: {
                Text("themeSection", bundle: .module)
            }

            Section {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 16) {
                    ForEach(accentOptions, id: \.0) { hex, color in
                        Button {
                            accentColorHex = hex
                        } label: {
                            Circle()
                                .fill(color)
                                .frame(width: 44, height: 44)
                                .overlay {
                                    if accentColorHex == hex {
                                        Image(systemName: "checkmark")
                                            .font(.body.bold())
                                            .foregroundStyle(.white)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(hex))
                        .accessibilityAddTraits(accentColorHex == hex ? .isSelected : [])
                    }
                }
                .padding(.vertical, 8)
            } header: {
                Text("accentColor", bundle: .module)
            }
        }
        .navigationTitle(Text("appearance", bundle: .module))
    }
}
