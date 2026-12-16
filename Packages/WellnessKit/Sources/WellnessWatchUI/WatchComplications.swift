import SwiftUI
import WidgetKit
import WellnessModels

// The Watch complications (§25 Watch): calories ring, water, fast timer, next workout —
// from the glance the iPhone sends. Leading alignment so they mirror in Hebrew; a running
// fast counts live. The WidgetKit side (`WellnessWatchWidgets/`) passes the family.

public enum WatchGlanceKind: String, CaseIterable, Sendable {
    case calories, water, fast, nextWorkout

    public var nameKey: LocalizedStringKey {
        switch self {
        case .calories: "Calories"
        case .water: "Water"
        case .fast: "Fasting"
        case .nextWorkout: "Next workout"
        }
    }

    public var name: LocalizedStringResource {
        switch self {
        case .calories: "Calories"
        case .water: "Water"
        case .fast: "Fasting"
        case .nextWorkout: "Next workout"
        }
    }

    public var icon: String {
        switch self {
        case .calories: "flame.fill"
        case .water: "drop.fill"
        case .fast: "timer"
        case .nextWorkout: "dumbbell.fill"
        }
    }

    /// The same glance in the shared model, for its Smart Stack score.
    public var topic: WatchGlanceTopic { WatchGlanceTopic(rawValue: rawValue) ?? .calories }

    public var tint: Color {
        switch self {
        case .calories, .fast: .orange
        case .water: .cyan
        case .nextWorkout: .green
        }
    }
}

/// The accessory families the complications support.
public enum WatchFace: Sendable, CaseIterable {
    case circular, rectangular, inline, corner
}

public struct WatchGlanceView: View {
    @Environment(\.locale) private var locale
    @Environment(\.watchStrings) private var strings
    let kind: WatchGlanceKind
    let glance: WatchGlance?
    let face: WatchFace
    let now: Date

    public init(kind: WatchGlanceKind, glance: WatchGlance?, face: WatchFace, now: Date) {
        self.kind = kind; self.glance = glance; self.face = face; self.now = now
    }

    public var body: some View {
        Group {
            switch face {
            // One line, drawn by watchOS (Text and Image only): kept short.
            case .inline: Label { Text(verbatim: inlineText).lineLimit(1) } icon: { Image(systemName: kind.icon) }
            case .rectangular: rectangular
            case .corner: corner
            case .circular: circular
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(spoken))
    }

    private func localized(_ value: String.LocalizationValue) -> String {
        String(localized: value, bundle: strings, locale: locale)
    }

    /// One phrase for VoiceOver: "1,200 מתוך 2,670 קלוריות", "5 מתוך 8 כוסות מים",
    /// a fast's start and goal, the next workout and its time.
    private var spoken: String {
        guard let g = glance else { return localized("Open the app on your iPhone") }
        switch kind {
        case .calories:
            return WidgetSpeech.value(Double(g.kcal), goal: g.kcalGoal > 0 ? Double(g.kcalGoal) : nil,
                                      unit: .calories, locale: locale)
        case .water:
            guard let water = g.water else { return localized("Off") }
            return WidgetSpeech.value(Double(water), goal: g.waterGoal.map(Double.init), unit: .waterGlasses,
                                      locale: locale)
        case .fast:
            guard let start = g.fastStartedAt else { return localized("Not fasting") }
            return WidgetSpeech.fasting(since: start, goalAt: g.fastTargetEnd, locale: locale)
        case .nextWorkout:
            return WidgetSpeech.nextWorkout(g.nextWorkoutTitle, at: g.nextWorkoutAt, locale: locale)
        }
    }

    // MARK: Forms

    @ViewBuilder
    private var circular: some View {
        if kind == .fast, let range = fastRange {
            ProgressView(timerInterval: range, countsDown: false) { Image(systemName: kind.icon) }
                .progressViewStyle(.circular)
                .tint(kind.tint)
                .widgetAccentable()
        } else if let progress {
            Gauge(value: progress) { Image(systemName: kind.icon) } currentValueLabel: {
                Text(verbatim: shortValue).minimumScaleFactor(0.5)
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .tint(kind.tint)
            .widgetAccentable()
        } else {
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: kind.icon).font(.title3).widgetAccentable()
            }
        }
    }

    /// Name, value, bar, stale line; with large text the bar goes first, then the name
    /// (the icon on the face says which), then the value takes one line.
    private var rectangular: some View {
        ViewThatFits(in: .vertical) {
            rectangular(title: true, bar: true, lines: 2)
            rectangular(title: true, bar: false, lines: 2)
            rectangular(title: false, bar: false, lines: 2)
            rectangular(title: false, bar: false, lines: 1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func rectangular(title: Bool, bar: Bool, lines: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if title {
                Label { Text(kind.nameKey, bundle: strings) } icon: { Image(systemName: kind.icon) }
                    .font(.headline)
                    .foregroundStyle(kind.tint)
                    .widgetAccentable()
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            if kind == .fast, let range = fastRange {
                WatchTimer(range: range.lowerBound...Date.distantFuture, fonts: [.title3, .headline, .subheadline])
                if bar {
                    ProgressView(timerInterval: range, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                        .tint(kind.tint)
                }
            } else {
                if glance == nil {
                    // "Open the app on your iPhone", or "Open on your iPhone" where that is cut.
                    ViewThatFits(in: .vertical) {
                        Text(verbatim: detailText).lineLimit(lines)
                        Text("Open on your iPhone", bundle: strings).lineLimit(lines).minimumScaleFactor(0.7)
                    }
                    .font(.body)
                } else {
                    Text(verbatim: detailText).font(.body).lineLimit(lines).minimumScaleFactor(0.7)
                }
                if bar, let progress { ProgressView(value: progress).tint(kind.tint) }
                if stale {
                    Text("Open the app to update", bundle: strings).font(.caption2).foregroundStyle(.secondary)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
            }
        }
    }

    /// The corner is curved by watchOS (`widgetLabel`, watch-only): not drawn in the tests.
    @ViewBuilder
    private var corner: some View {
        #if os(watchOS)
        if kind == .fast, let range = fastRange {
            Image(systemName: kind.icon)
                .font(.title3)
                .widgetLabel { ProgressView(timerInterval: range, countsDown: false).tint(kind.tint) }
        } else {
            Text(verbatim: shortValue)
                .font(.title3.monospacedDigit())
                .widgetCurvesContent()
                .widgetLabel {
                    if let progress { Gauge(value: progress) { EmptyView() }.tint(kind.tint) } else {
                        Text(kind.nameKey, bundle: strings)
                    }
                }
        }
        #else
        Text(verbatim: shortValue)
        #endif
    }

    // MARK: Values

    /// Calories and water the iPhone hasn't refreshed for 6 hours.
    private var stale: Bool {
        guard let g = glance, kind == .calories || kind == .water else { return false }
        return g.isStale(at: now)
    }

    private var fastRange: ClosedRange<Date>? {
        guard let start = glance?.fastStartedAt, let end = glance?.fastTargetEnd else { return nil }
        return start...max(end, start.addingTimeInterval(60))
    }

    private var progress: Double? {
        guard let g = glance else { return nil }
        switch kind {
        case .calories: return g.kcalGoal > 0 ? g.kcalProgress : nil
        case .water: return g.waterProgress
        default: return nil
        }
    }

    private var time: Date.FormatStyle { Date.FormatStyle(date: .omitted, time: .shortened).locale(locale) }

    private var shortValue: String {
        guard let g = glance else { return "—" }
        switch kind {
        case .calories: return g.kcalGoal > 0 ? "\(g.kcal)" : "—"
        case .water: return g.water.map { "\($0)" } ?? "—"
        case .fast: return g.fastStartedAt == nil ? "—" : ""
        case .nextWorkout: return g.nextWorkoutAt?.formatted(time) ?? "—"
        }
    }

    private var detailText: String {
        guard let g = glance else { return localized("Open the app on your iPhone") }
        switch kind {
        case .calories:
            return g.kcalGoal > 0 ? localized("\(g.kcal) of \(g.kcalGoal) kcal") : localized("Off")
        case .water:
            guard let water = g.water, let goal = g.waterGoal else { return localized("Off") }
            return localized("\(water) of \(goal) glasses")
        case .fast:
            return localized("Not fasting")
        case .nextWorkout:
            guard let title = g.nextWorkoutTitle, let at = g.nextWorkoutAt else {
                return localized("Nothing planned")
            }
            return "\(at.formatted(time)) · \(title)"
        }
    }

    /// The inline line is short: numbers with the icon ("1,240", "5/8", "9:05",
    /// the workout's time), never a sentence the face would cut.
    var inlineText: String {
        guard let g = glance else { return "—" }
        switch kind {
        case .calories:
            return g.kcal.formatted()
        case .water:
            // Digits and "/" stay one left-to-right run in Hebrew.
            guard let water = g.water, let goal = g.waterGoal else { return "—" }
            return "\(water)/\(goal)"
        case .fast:
            guard let start = g.fastStartedAt else { return "—" }
            let minutes = max(Int(now.timeIntervalSince(start) / 60), 0)
            return "\(minutes / 60):" + (minutes % 60 < 10 ? "0" : "") + "\(minutes % 60)"
        case .nextWorkout:
            guard let at = g.nextWorkoutAt else { return "—" }
            return at.formatted(time)
        }
    }

}
