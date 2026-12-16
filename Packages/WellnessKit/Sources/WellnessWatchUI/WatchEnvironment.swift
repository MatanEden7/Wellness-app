import SwiftUI

// The Watch app's pages and its complications, from plain values (`WatchGlance`), so the
// package tests can draw them (Hebrew, 41 / 45 / 49 mm, large text, long names). The
// targets keep WatchConnectivity, WidgetKit timelines and the taps; strings stay in their
// catalogs (`WellnessWatch/` and `WellnessWatchWidgets/Localizable.xcstrings`), found
// through `watchStrings`. Hidden in the first release (`ReleaseScope.showsWatchApp`).

private struct WatchStringsKey: EnvironmentKey {
    static let defaultValue: Bundle = .main
}

private struct WatchTimerPauseKey: EnvironmentKey {
    static let defaultValue: Date? = nil
}

public extension EnvironmentValues {
    /// Where the views find their text (default: the running app or extension).
    var watchStrings: Bundle {
        get { self[WatchStringsKey.self] }
        set { self[WatchStringsKey.self] = newValue }
    }
}

extension EnvironmentValues {
    /// Freezes every timer here at this moment. Always nil on a Watch; the audit tests
    /// set it so two drawings show the same digits.
    var watchTimerPause: Date? {
        get { self[WatchTimerPauseKey.self] }
        set { self[WatchTimerPauseKey.self] = newValue }
    }
}

private struct WatchMetricScaleKey: EnvironmentKey {
    static let defaultValue: CGFloat = 1
}

extension EnvironmentValues {
    /// Multiplies fixed point sizes. Always 1 on a Watch; the tests shrink the frame to
    /// draw large text and scale fixed sizes back with this.
    var watchMetricScale: CGFloat {
        get { self[WatchMetricScaleKey.self] }
        set { self[WatchMetricScaleKey.self] = newValue }
    }
}

extension View {
    /// watchOS buttons wrap their label. The tests' Mac drawing cuts a bordered button's
    /// label to one line, so there it is drawn as a plain, padded box instead.
    @ViewBuilder func watchButton() -> some View {
        #if os(macOS)
        buttonStyle(.plain).padding(8).frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 10).fill(.gray.opacity(0.3)))
        #else
        self
        #endif
    }

    /// A page that fits shows as it is; with the largest text it scrolls.
    func watchPage() -> some View {
        ViewThatFits(in: .vertical) {
            self
            ScrollView { self }
        }
    }
}

/// A running timer in the first font whose ideal width fits: timer texts are laid out
/// for their value and do not shrink with `minimumScaleFactor`, so they would be cut.
struct WatchTimer: View {
    @Environment(\.watchTimerPause) private var pause
    let range: ClosedRange<Date>
    let fonts: [Font]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach(fonts.indices, id: \.self) { i in
                Text(timerInterval: range, pauseTime: pause, countsDown: false)
                    .font(fonts[i].monospacedDigit())
                    .lineLimit(1)
            }
        }
    }
}
