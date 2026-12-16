import SwiftUI
import WidgetKit
import WellnessModels
import WellnessServices
import WellnessWidgetsUI

// StandBy (§25): the iPhone on its side, charging, shows small widgets scaled up with
// their background removed; at night it tints them red (`widgetRenderingMode` vibrant).
// There the in-app card layout reads small, so the small Home widgets switch to one big
// numeral, and a "Today" widget sums up calories, water, the fast and the next workout.


/// Night mode (and the tinted Home Screen): no colour, only the tint's shades.
struct StandByStyle {
    let vibrant: Bool
    func accent(_ color: Color) -> Color { vibrant ? .primary : color }
}

// MARK: - A Home widget's reading, StandBy size

/// One reading as a big numeral: icon and name, the number filling the width, then the
/// goal as a thin bar. A running fast ticks.
struct StandByReadingView: View {
    @Environment(\.widgetRenderingMode) private var mode
    let kind: HomeScreenWidgetKind
    let reading: HomeWidgetReading
    var stale = false

    private var style: StandByStyle { StandByStyle(vibrant: mode == .vibrant) }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label {
                Text(kind.galleryName).lineLimit(1).minimumScaleFactor(0.7)
            } icon: {
                Image(systemName: kind.icon).foregroundStyle(style.accent(kind.accent)).widgetAccentable()
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            Spacer(minLength: 0)
            numeral
            if let unit = HomeWidgetCopy.unit(reading.unit, value: reading.value), !reading.isRunningFast {
                Text(unit).font(.caption.weight(.medium)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
            }
            if let progress {
                StandByBar(progress: progress, color: style.accent(kind.accent))
            }
            if stale { StaleHint() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var numeral: some View {
        Group {
            if reading.isRunningFast, let start = reading.date {
                Text(timerInterval: start...Date.distantFuture, countsDown: false)
            } else {
                Text(reading.valueText)
            }
        }
        .font(.system(size: 56, weight: .bold, design: .rounded).monospacedDigit())
        .lineLimit(1)
        .minimumScaleFactor(0.4)
        .contentTransition(.numericText())
        .widgetAccentable()
    }

    private var progress: Double? {
        guard let goal = reading.goal, goal > 0, let value = reading.value, !reading.isRunningFast else { return nil }
        return min(max(value / goal, 0), 1)
    }
}

struct StandByBar: View {
    let progress: Double
    let color: Color

    var body: some View {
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

// MARK: - "Today" widget

struct TodayStandByWidget: Widget {
    static let kind = "Home.todayStandBy"
    var allFamilies = false

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: FavoriteMealsProvider()) { entry in
            TodayStandByView(snapshot: entry.snapshot, now: entry.date)
                .widgetURL(WellnessDeepLink.dashboard.url)
                .widgetTypeCap()
                .containerBackground(for: .widget) { HomeWidgetBackground() }
        }
        .configurationDisplayName("Today at a glance")
        .description("Calories, water, your fast and the next workout — made for StandBy.")
        .supportedFamilies(allFamilies ? [.systemSmall, .systemMedium] : galleryFamilies(Self.kind))
    }
}

struct TodayStandByView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode
    @Environment(\.showsWidgetContainerBackground) private var background
    @Environment(\.locale) private var locale
    let snapshot: WidgetSnapshot?
    let now: Date

    private var style: StandByStyle { StandByStyle(vibrant: mode == .vibrant) }
    /// StandBy scales the widget up and drops its background: the numbers can be bigger.
    private var numeralSize: CGFloat { family == .systemMedium ? 30 : (background ? 20 : 24) }

    var body: some View {
        if let snapshot {
            let summary = StandBySummary(
                snapshot: snapshot, at: now,
                fastingUnlocked: HomeScreenWidgetGate.unlocked(.fasting, unlocked: WidgetProState.load()))
            if summary.isEmpty {
                message("Turned off in What to show")
            } else if family == .systemMedium {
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
            row(icon: "flame.fill", color: HomeScreenWidgetKind.calories.accent,
                value: Text(c.kcal.formatted()),
                detail: c.goal > 0 ? Text("of \(c.goal.formatted()) kcal") : Text("kcal"),
                speech: WidgetSpeech.value(Double(c.kcal), goal: c.goal > 0 ? Double(c.goal) : nil,
                                           unit: .calories, locale: locale))
        }
    }

    @ViewBuilder private func water(_ s: StandBySummary) -> some View {
        if let w = s.water {
            row(icon: "drop.fill", color: HomeScreenWidgetKind.water.accent,
                value: Text(w.glasses.formatted()), detail: Text("of \(w.goal) glasses"),
                speech: WidgetSpeech.value(Double(w.glasses), goal: Double(w.goal), unit: .waterGlasses, locale: locale))
        }
    }

    @ViewBuilder private func fast(_ s: StandBySummary) -> some View {
        if let f = s.fast {
            row(icon: "timer", color: HomeScreenWidgetKind.fastTimer.accent,
                value: Text(timerInterval: f.startedAt...Date.distantFuture, countsDown: false),
                detail: Text("fasting"), speech: nil)
        }
    }

    @ViewBuilder private func workout(_ s: StandBySummary) -> some View {
        if let w = s.workout {
            row(icon: "figure.run", color: HomeScreenWidgetKind.nextWorkout.accent,
                value: Text(w.at, style: .time), detail: Text(w.title), speech: nil)
        }
    }

    private func row(icon: String, color: Color, value: Text, detail: Text, speech: String?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: numeralSize * 0.55, weight: .bold))
                .foregroundStyle(style.accent(color))
                .widgetAccentable()
                .frame(width: numeralSize * 0.8)
            VStack(alignment: .leading, spacing: 0) {
                value
                    .font(.system(size: numeralSize, weight: .bold, design: .rounded).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                if family == .systemMedium {
                    detail.font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .modifier(SpeechOverride(text: speech))
    }

    private func message(_ text: LocalizedStringKey) -> some View {
        Text(text).font(.caption).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

private struct SpeechOverride: ViewModifier {
    let text: String?
    func body(content: Content) -> some View {
        if let text { content.accessibilityLabel(Text(text)) } else { content }
    }
}

#Preview("Today · small", as: .systemSmall) {
    TodayStandByWidget(allFamilies: true)
} timeline: { FavoriteMealsEntry(date: .now, snapshot: .sample) }

#Preview("Today · medium", as: .systemMedium) {
    TodayStandByWidget(allFamilies: true)
} timeline: { FavoriteMealsEntry(date: .now, snapshot: .sample) }
