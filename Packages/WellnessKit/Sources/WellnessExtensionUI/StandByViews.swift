import SwiftUI
import WidgetKit
import WellnessModels
import WellnessServices
import WellnessWidgetsUI

// StandBy (§25): the iPhone on its side, charging, shows small widgets scaled up with
// their background removed; at night it tints them red (`widgetRenderingMode` vibrant).

/// One reading as a big numeral: icon and name, the number filling the width, then the
/// goal as a thin bar. A running fast ticks.
public struct StandByReadingView: View {
    @Environment(\.widgetRenderingMode) private var mode
    @Environment(\.metricScale) private var metric
    let title: Text
    let icon: String
    let accent: Color
    let reading: HomeWidgetReading
    var stale: Bool

    public init(title: Text, icon: String, accent: Color, reading: HomeWidgetReading, stale: Bool = false) {
        self.title = title; self.icon = icon; self.accent = accent; self.reading = reading; self.stale = stale
    }

    private var style: StandByStyle { StandByStyle(vibrant: mode == .vibrant) }

    public var body: some View {
        // The unit goes first when large text leaves no room for it.
        ViewThatFits(in: .vertical) {
            content(unit: true)
            content(unit: false)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func content(unit showsUnit: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Label {
                title.lineLimit(1).minimumScaleFactor(0.7)
            } icon: {
                Image(systemName: icon).foregroundStyle(style.accent(accent)).widgetAccentable()
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            Spacer(minLength: 0)
            numeral
            if showsUnit, let unit = HomeWidgetCopy.unit(reading.unit, value: reading.value), !reading.isRunningFast {
                Text(unit).font(.caption.weight(.medium)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
            }
            if let progress {
                StandByBar(progress: progress, color: style.accent(accent))
            }
            if stale { StaleHint() }
        }
    }

    @ViewBuilder private var numeral: some View {
        Group {
            if reading.isRunningFast, let start = reading.date {
                FittingTimer(range: start...Date.distantFuture, countsDown: false,
                             fonts: [56, 44, 36, 30, 24].map(numeralFont))
            } else {
                Text(reading.valueText)
                    .font(numeralFont(56))
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
            }
        }
        .contentTransition(.numericText())
        .widgetAccentable()
    }

    private func numeralFont(_ size: CGFloat) -> Font {
        .system(size: size * metric, weight: .bold, design: .rounded).monospacedDigit()
    }

    private var progress: Double? {
        guard let goal = reading.goal, goal > 0, let value = reading.value, !reading.isRunningFast else { return nil }
        return min(max(value / goal, 0), 1)
    }
}

public struct StandByBar: View {
    let progress: Double
    let color: Color

    public init(progress: Double, color: Color) { self.progress = progress; self.color = color }

    public var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(.secondary.opacity(0.3))
                Capsule().fill(color).frame(width: proxy.size.width * progress).widgetAccentable()
            }
        }
        .frame(height: 5)
        .environment(\.layoutDirection, .leftToRight)
        .flipsForRightToLeftLayoutDirection(true)
        .accessibilityHidden(true)
    }
}

/// The "Today" StandBy widget: calories, water, the fast and the next workout.
public struct TodayStandByView: View {
    @Environment(\.widgetRenderingMode) private var mode
    @Environment(\.showsWidgetContainerBackground) private var background
    @Environment(\.locale) private var locale
    @Environment(\.extensionStrings) private var strings
    @Environment(\.metricScale) private var metric
    let snapshot: WidgetSnapshot?
    let now: Date
    let medium: Bool
    let fastingUnlocked: Bool

    public init(snapshot: WidgetSnapshot?, now: Date, medium: Bool, fastingUnlocked: Bool) {
        self.snapshot = snapshot; self.now = now; self.medium = medium; self.fastingUnlocked = fastingUnlocked
    }

    private var style: StandByStyle { StandByStyle(vibrant: mode == .vibrant) }
    /// StandBy scales the widget up and drops its background: the numbers can be bigger.
    private var numeralSize: CGFloat { (medium ? 30 : (background ? 20 : 24)) * metric }

    private func accent(_ kind: HomeScreenWidgetKind) -> Color { HomeWidgetPalette.defaultAccent(kind.homeCard.category) }

    public var body: some View {
        if let snapshot {
            let summary = StandBySummary(snapshot: snapshot, at: now, fastingUnlocked: fastingUnlocked)
            if summary.isEmpty {
                message("Turned off in What to show")
            } else if medium {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 10) {
                    GridRow { calories(summary); water(summary) }
                    GridRow { fast(summary); workout(summary) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    calories(summary); water(summary); fast(summary); workout(summary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        } else {
            message("Open the app to get started")
        }
    }

    @ViewBuilder private func calories(_ s: StandBySummary) -> some View {
        if let c = s.calories {
            row(icon: "flame.fill", color: accent(.calories),
                value: Text(c.kcal.formatted()),
                detail: c.goal > 0 ? Text("of \(c.goal.formatted()) kcal", bundle: strings) : Text("kcal", bundle: strings),
                shortDetail: c.goal > 0 ? Text(verbatim: Self.ltr("/ \(c.goal.formatted())")) : nil,
                speech: WidgetSpeech.value(Double(c.kcal), goal: c.goal > 0 ? Double(c.goal) : nil,
                                           unit: .calories, locale: locale))
        }
    }

    @ViewBuilder private func water(_ s: StandBySummary) -> some View {
        if let w = s.water {
            row(icon: "drop.fill", color: accent(.water),
                value: Text(w.glasses.formatted()), detail: Text("of \(w.goal) glasses", bundle: strings),
                shortDetail: Text(verbatim: Self.ltr("/ \(w.goal)")),
                speech: WidgetSpeech.value(Double(w.glasses), goal: Double(w.goal), unit: .waterGlasses, locale: locale))
        }
    }

    @ViewBuilder private func fast(_ s: StandBySummary) -> some View {
        if let f = s.fast {
            row(icon: "timer", color: accent(.fastTimer),
                value: FittingTimer(range: f.startedAt...Date.distantFuture, countsDown: false,
                                    fonts: [1, 0.8, 0.65].map { numeralFont(numeralSize * $0) }),
                detail: Text("fasting", bundle: strings), speech: nil)
        }
    }

    @ViewBuilder private func workout(_ s: StandBySummary) -> some View {
        if let w = s.workout {
            row(icon: "figure.run", color: accent(.nextWorkout),
                value: Text(w.at, style: .time), detail: Text(verbatim: w.title), speech: nil)
        }
    }

    /// Left to right inside Hebrew text, so "/ 2,700" does not read "2,700 /".
    static func ltr(_ s: String) -> String { "\u{2066}" + s + "\u{2069}" }

    private func numeralFont(_ size: CGFloat) -> Font {
        .system(size: size, weight: .bold, design: .rounded).monospacedDigit()
    }

    private func row(icon: String, color: Color, value: Text, detail: Text, shortDetail: Text? = nil,
                     speech: String?) -> some View {
        row(icon: icon, color: color,
            value: value.font(numeralFont(numeralSize)).lineLimit(1).minimumScaleFactor(0.5),
            detail: detail, shortDetail: shortDetail, speech: speech)
    }

    /// `shortDetail` ("/ 2,700") stands in where the detail ("of 2,700 kcal") would be cut.
    private func row(icon: String, color: Color, value: some View, detail: Text, shortDetail: Text? = nil,
                     speech: String?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: numeralSize * 0.55, weight: .bold))
                .foregroundStyle(style.accent(color))
                .widgetAccentable()
                .frame(width: numeralSize * 0.8)
            VStack(alignment: .leading, spacing: 0) {
                value
                if medium {
                    ViewThatFits(in: .horizontal) {
                        detail.lineLimit(1)
                        (shortDetail ?? detail).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .modifier(SpeechOverride(text: speech))
    }

    private func message(_ text: LocalizedStringKey) -> some View {
        Text(text, bundle: strings).font(.caption).foregroundStyle(.secondary)
            .lineLimit(3).minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}
