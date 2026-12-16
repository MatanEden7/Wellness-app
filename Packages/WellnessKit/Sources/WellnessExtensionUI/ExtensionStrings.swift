import SwiftUI

// The widget extension's own layouts (favourite meals, StandBy, Live Activities), moved
// out of `Widgets/` so the package tests can draw them (overflow and truncation audits).
// Plain values in, no WidgetKit timelines, no App Intents: the extension passes its
// buttons in. The strings stay in the extension's catalog (Widgets/Localizable.xcstrings):
// every view looks its text up in `extensionStrings`, the extension's bundle by default;
// the tests point it at a bundle built from that same catalog.

private struct ExtensionStringsKey: EnvironmentKey {
    static let defaultValue: Bundle = .main
}

public extension EnvironmentValues {
    /// Where the extension's views find their text (default: the running extension).
    var extensionStrings: Bundle {
        get { self[ExtensionStringsKey.self] }
        set { self[ExtensionStringsKey.self] = newValue }
    }
}

private struct MetricScaleKey: EnvironmentKey {
    static let defaultValue: CGFloat = 1
}

private struct TimerPauseKey: EnvironmentKey {
    static let defaultValue: Date? = nil
}

extension EnvironmentValues {
    /// Freezes every `FittingTimer` at this moment. Always nil on a device (the timers
    /// tick); the audit tests set it so two drawings show the same digits.
    var timerPause: Date? {
        get { self[TimerPauseKey.self] }
        set { self[TimerPauseKey.self] = newValue }
    }

    /// Multiplies the views' fixed point sizes (big numerals, rings). Always 1 on a device;
    /// the audit tests draw large text by shrinking the frame, and set 1 / that factor here
    /// so fixed sizes, which iOS does not grow with Dynamic Type, keep their real size.
    var metricScale: CGFloat {
        get { self[MetricScaleKey.self] }
        set { self[MetricScaleKey.self] = newValue }
    }
}

/// A ticking timer (`Text(timerInterval:)`) in the first font whose ideal width fits.
/// Timer texts are laid out for their widest value and do not shrink with
/// `minimumScaleFactor`: they would be cut with "…" ("15:0…") instead.
public struct FittingTimer: View {
    @Environment(\.timerPause) private var pause
    let range: ClosedRange<Date>
    let countsDown: Bool
    let fonts: [Font]

    public init(range: ClosedRange<Date>, countsDown: Bool, fonts: [Font]) {
        self.range = range; self.countsDown = countsDown; self.fonts = fonts
    }

    public var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach(fonts.indices, id: \.self) { i in
                Text(timerInterval: range, pauseTime: pause, countsDown: countsDown).font(fonts[i]).lineLimit(1)
            }
        }
    }
}

/// Night mode (and the tinted Home Screen): no colour, only the tint's shades.
public struct StandByStyle: Sendable {
    public let vibrant: Bool
    public init(vibrant: Bool) { self.vibrant = vibrant }
    public func accent(_ color: Color) -> Color { vibrant ? .primary : color }
}

/// The subtle line under numbers the app hasn't refreshed for 6 hours: "Open the app
/// to update", or "Not up to date" where that is cut (small widgets, large text).
public struct StaleHint: View {
    @Environment(\.extensionStrings) private var strings
    public init() {}

    public var body: some View {
        ViewThatFits(in: .horizontal) {
            line("Open the app to update")
            line("Not up to date")
            line("Not up to date").minimumScaleFactor(0.7)
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
    }

    private func line(_ text: LocalizedStringKey) -> some View {
        Label { Text(text, bundle: strings) } icon: { Image(systemName: "arrow.clockwise") }
            .lineLimit(1)
    }
}

struct SpeechOverride: ViewModifier {
    let text: String?
    func body(content: Content) -> some View {
        if let text { content.accessibilityLabel(Text(text)) } else { content }
    }
}
