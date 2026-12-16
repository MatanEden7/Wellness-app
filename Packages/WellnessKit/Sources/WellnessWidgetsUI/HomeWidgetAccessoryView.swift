import SwiftUI
import WellnessServices
import WidgetKit

// The Lock Screen / Watch-face forms of a Home widget (F6 §25 H5): the same reading
// as `HomeWidgetView`, drawn for WidgetKit's accessory families. Plain SwiftUI, so the
// app's tests can render it; the extension maps its family to a style and adds
// `widgetAccentable` / the container background itself.

public enum HomeWidgetAccessoryStyle: Sendable, CaseIterable {
    /// accessoryCircular: a gauge of the goal, or the value alone.
    case circular
    /// accessoryRectangular: title, value with unit, and a thin progress bar.
    case rectangular
    /// accessoryInline: one line of text.
    case inline
}

public struct HomeWidgetAccessoryView: View {
    @Environment(\.homeWidgetTimerPause) private var timerPause
    @Environment(\.locale) private var locale

    let kind: HomeCardKind
    let reading: HomeWidgetReading
    let style: HomeWidgetAccessoryStyle

    public init(kind: HomeCardKind, reading: HomeWidgetReading, style: HomeWidgetAccessoryStyle) {
        self.kind = kind
        self.reading = reading
        self.style = style
    }

    public var body: some View {
        Group {
            switch style {
            case .circular: circular
            case .rectangular: rectangular
            case .inline:
                if let fast = liveFast {
                    Text(verbatim: HomeWidgetCopy.title(kind) + " ") + homeWidgetElapsed(since: fast.start, pause: timerPause)
                } else {
                    Text(inlineText)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(inlineText))
    }

    /// A running fast: start time and target, drawn live by the system.
    private var liveFast: (start: Date, end: Date?)? {
        guard kind == .fasting, reading.empty == nil, let start = reading.date else { return nil }
        return (start, reading.goal.map { start.addingTimeInterval($0 * 60) })
    }

    @ViewBuilder
    private var circular: some View {
        if let fast = liveFast, let end = fast.end {
            ProgressView(timerInterval: fast.start...end, countsDown: false) {
                Image(systemName: HomeWidgetCopy.icon(kind))
            } currentValueLabel: {
                homeWidgetElapsed(since: fast.start, pause: timerPause).monospacedDigit().minimumScaleFactor(0.4)
            }
            .progressViewStyle(.circular)
            .widgetAccentable()
        } else if let progress = reading.progress, reading.empty == nil {
            Gauge(value: progress) {
                Image(systemName: HomeWidgetCopy.icon(kind))
            } currentValueLabel: {
                Text(shortValue).monospacedDigit().minimumScaleFactor(0.5)
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .widgetAccentable()
        } else {
            ZStack {
                #if os(iOS)
                AccessoryWidgetBackground()
                #else
                Circle().fill(.fill.tertiary)
                #endif
                VStack(spacing: 0) {
                    Image(systemName: HomeWidgetCopy.icon(kind)).font(.caption2)
                    Group {
                        if let fast = liveFast {
                            homeWidgetElapsed(since: fast.start, pause: timerPause)
                        } else {
                            Text(reading.empty == nil ? shortValue : "—")
                        }
                    }
                    .font(.system(.body, design: .rounded).bold())
                    .monospacedDigit()
                    .minimumScaleFactor(0.5)
                    .widgetAccentable()
                }
                .padding(4)
            }
        }
    }

    private func valueRow(unit showsUnit: Bool, goal showsGoal: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Group {
                if let fast = liveFast { homeWidgetElapsed(since: fast.start, pause: timerPause) } else { Text(shortValue) }
            }
            .font(.system(.title3, design: .rounded).bold())
            .monospacedDigit()
            .widgetAccentable()
            if showsUnit, let unit = unitText { Text(unit).font(.caption) }
            if showsGoal, let goal = reading.goal, reading.progress != nil {
                Text(String(localized: "widgetOfGoal \(format(goal))", bundle: .module))
                    .font(.caption2)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(showsUnit ? 0.8 : 0.6)
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(HomeWidgetCopy.title(kind), systemImage: HomeWidgetCopy.icon(kind))
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if let empty = reading.empty {
                Text(HomeWidgetCopy.emptyMessage(empty, kind: kind))
                    .font(.caption)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            } else if let text = reading.text, reading.value == nil {
                // A workout's whole name, then its short name; an insight shrinks, then
                // ends in "…" (its whole sentence is a tap away).
                ViewThatFits(in: .vertical) {
                    Text(text).font(.headline).fixedSize(horizontal: false, vertical: true)
                    if kind == .nextWorkout {
                        Text(HomeWidgetCopy.shortTitle(text)).font(.headline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(kind == .nextWorkout ? HomeWidgetCopy.shortTitle(text) : text)
                        .font(.headline).lineLimit(2).minimumScaleFactor(0.6)
                }
            } else {
                // "of goal" goes first, then the unit; the bar still shows the goal.
                ViewThatFits(in: .horizontal) {
                    valueRow(unit: true, goal: true)
                    valueRow(unit: true, goal: false)
                    valueRow(unit: false, goal: false)
                }
                if let fast = liveFast, let end = fast.end {
                    ProgressView(timerInterval: fast.start...end, countsDown: false) { EmptyView() }
                        currentValueLabel: { EmptyView() }
                        .progressViewStyle(.linear)
                        .widgetAccentable()
                } else if let progress = reading.progress {
                    ProgressView(value: progress).progressViewStyle(.linear).widgetAccentable()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "Calories 1,240 / 2,100 kcal", "Next workout: Legs", or the title and why
    /// there is nothing.
    var inlineText: String {
        let title = HomeWidgetCopy.title(kind)
        if let empty = reading.empty { return "\(title): \(HomeWidgetCopy.emptyMessage(empty, kind: kind))" }
        if let text = reading.text, reading.value == nil { return "\(title): \(text)" }
        var value = shortValue
        if let goal = reading.goal, reading.progress != nil { value += " / " + format(goal) }
        return [title, value, unitText].compactMap { $0 }.joined(separator: " ")
    }

    private var unitText: String? { HomeWidgetCopy.unit(reading.unit, value: reading.value) }

    private var shortValue: String { format(reading.value ?? 0) }

    private func format(_ value: Double) -> String {
        if reading.unit == .duration {
            let minutes = Int(value.rounded())
            return "\(minutes / 60):" + (minutes % 60 < 10 ? "0" : "") + "\(minutes % 60)"
        }
        return value.formatted(.number.precision(.fractionLength(reading.unit.decimals)).locale(locale))
    }
}
