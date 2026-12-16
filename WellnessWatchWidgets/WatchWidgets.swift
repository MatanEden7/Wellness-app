import SwiftUI
import WidgetKit
import WellnessModels

// Watch complications (§25 Watch): calories ring, water, fast timer, next workout —
// from the glance the iPhone sends (`WatchGlance`). Accessory families only; leading
// alignment so they mirror in Hebrew; a running fast counts live.

@main
struct WellnessWatchWidgets: WidgetBundle {
    var body: some Widget {
        WatchGlanceWidget<CaloriesGlance>()
        WatchGlanceWidget<WaterGlance>()
        WatchGlanceWidget<FastGlance>()
        WatchGlanceWidget<NextWorkoutGlance>()
    }
}

/// A Widget needs a plain `init()`, so each kind is a tag type.
protocol WatchGlanceTag { static var kind: WatchGlanceKind { get } }
enum CaloriesGlance: WatchGlanceTag { static var kind: WatchGlanceKind { .calories } }
enum WaterGlance: WatchGlanceTag { static var kind: WatchGlanceKind { .water } }
enum FastGlance: WatchGlanceTag { static var kind: WatchGlanceKind { .fast } }
enum NextWorkoutGlance: WatchGlanceTag { static var kind: WatchGlanceKind { .nextWorkout } }

enum WatchGlanceKind: String, CaseIterable, Sendable {
    case calories, water, fast, nextWorkout

    var name: LocalizedStringResource {
        switch self {
        case .calories: "Calories"
        case .water: "Water"
        case .fast: "Fasting"
        case .nextWorkout: "Next workout"
        }
    }

    var icon: String {
        switch self {
        case .calories: "flame.fill"
        case .water: "drop.fill"
        case .fast: "timer"
        case .nextWorkout: "dumbbell.fill"
        }
    }

    /// The same glance in the shared model, for its Smart Stack score.
    var topic: WatchGlanceTopic { WatchGlanceTopic(rawValue: rawValue) ?? .calories }

    var tint: Color {
        switch self {
        case .calories, .fast: .orange
        case .water: .cyan
        case .nextWorkout: .green
        }
    }
}

struct GlanceEntry: TimelineEntry {
    let date: Date
    let glance: WatchGlance?
    var relevance: TimelineEntryRelevance? = nil
}

struct GlanceProvider: TimelineProvider {
    let kind: WatchGlanceKind

    func placeholder(in context: Context) -> GlanceEntry { GlanceEntry(date: .now, glance: .sample) }

    func getSnapshot(in context: Context, completion: @escaping (GlanceEntry) -> Void) {
        let stored = WatchGlance.loadShown(at: .now, calendar: .current)
        completion(GlanceEntry(date: .now, glance: (stored ?? (context.isPreview ? .sample : nil))?
            .resolved(at: .now, calendar: .current)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<GlanceEntry>) -> Void) {
        let now = Date.now
        let stored = WatchGlance.loadShown(at: .now, calendar: .current)
        let dates = stored.map {
            Array(Set($0.timelineDates(from: now, calendar: .current) + $0.relevanceDates(after: now))).sorted()
        } ?? [now]
        // Each entry carries its Smart Stack score; watchOS lifts the highest glance.
        let entries = dates.map { date in
            GlanceEntry(date: date, glance: stored?.resolved(at: date, calendar: .current),
                        relevance: stored.map {
                            TimelineEntryRelevance(score: $0.relevance(of: kind.topic, at: date))
                        })
        }
        // The Watch app reloads on new data; after the last entry (midnight at the latest)
        // the timeline asks again so the next day rolls over without the iPhone.
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

struct WatchGlanceWidget<Tag: WatchGlanceTag>: Widget {
    var body: some WidgetConfiguration {
        let kind = Tag.kind
        return
        StaticConfiguration(kind: kind.topic.widgetKind, provider: GlanceProvider(kind: kind)) { entry in
            WatchGlanceView(kind: kind, glance: entry.glance)
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName(Text(kind.name))
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner])
    }
}

struct WatchGlanceView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.locale) private var locale
    let kind: WatchGlanceKind
    let glance: WatchGlance?

    var body: some View {
        Group {
            switch family {
            case .accessoryInline: Label { Text(inlineText) } icon: { Image(systemName: kind.icon) }
            case .accessoryRectangular: rectangular
            case .accessoryCorner: corner
            default: circular
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(spoken))
    }

    /// One phrase for VoiceOver: "1,200 מתוך 2,670 קלוריות", "5 מתוך 8 כוסות מים",
    /// a fast's start and goal, the next workout and its time.
    private var spoken: String {
        guard let g = glance else { return String(localized: "Open the app on your iPhone") }
        switch kind {
        case .calories:
            return WidgetSpeech.value(Double(g.kcal), goal: g.kcalGoal > 0 ? Double(g.kcalGoal) : nil,
                                      unit: .calories, locale: locale)
        case .water:
            guard let water = g.water else { return String(localized: "Off") }
            return WidgetSpeech.value(Double(water), goal: g.waterGoal.map(Double.init), unit: .waterGlasses,
                                      locale: locale)
        case .fast:
            guard let start = g.fastStartedAt else { return String(localized: "Not fasting") }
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
                Text(shortValue).minimumScaleFactor(0.5)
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

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label { Text(kind.name) } icon: { Image(systemName: kind.icon) }
                .font(.headline)
                .foregroundStyle(kind.tint)
                .widgetAccentable()
                .lineLimit(1)
            if kind == .fast, let range = fastRange {
                Text(timerInterval: range.lowerBound...Date.distantFuture, countsDown: false)
                    .font(.title3.monospacedDigit())
                    .lineLimit(1)
                ProgressView(timerInterval: range, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                    .tint(kind.tint)
            } else {
                Text(detailText).font(.body).lineLimit(2).minimumScaleFactor(0.7)
                if let progress { ProgressView(value: progress).tint(kind.tint) }
                if stale {
                    Text("Open the app to update").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var corner: some View {
        if kind == .fast, let range = fastRange {
            Image(systemName: kind.icon)
                .font(.title3)
                .widgetLabel { ProgressView(timerInterval: range, countsDown: false).tint(kind.tint) }
        } else {
            Text(shortValue)
                .font(.title3.monospacedDigit())
                .widgetCurvesContent()
                .widgetLabel {
                    if let progress { Gauge(value: progress) { EmptyView() }.tint(kind.tint) } else { Text(kind.name) }
                }
        }
    }

    // MARK: Values

    /// Calories and water the iPhone hasn't refreshed for 6 hours.
    private var stale: Bool {
        guard let g = glance, kind == .calories || kind == .water else { return false }
        return g.isStale(at: .now)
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

    private var shortValue: String {
        guard let g = glance else { return "—" }
        switch kind {
        case .calories: return g.kcalGoal > 0 ? "\(g.kcal)" : "—"
        case .water: return g.water.map { "\($0)" } ?? "—"
        case .fast: return g.fastStartedAt == nil ? "—" : ""
        case .nextWorkout: return g.nextWorkoutAt?.formatted(date: .omitted, time: .shortened) ?? "—"
        }
    }

    private var detailText: String {
        guard let g = glance else { return String(localized: "Open the app on your iPhone") }
        switch kind {
        case .calories:
            return g.kcalGoal > 0 ? String(localized: "\(g.kcal) of \(g.kcalGoal) kcal") : String(localized: "Off")
        case .water:
            guard let water = g.water, let goal = g.waterGoal else { return String(localized: "Off") }
            return String(localized: "\(water) of \(goal) glasses")
        case .fast:
            return String(localized: "Not fasting")
        case .nextWorkout:
            guard let title = g.nextWorkoutTitle, let at = g.nextWorkoutAt else {
                return String(localized: "Nothing planned")
            }
            return "\(at.formatted(date: .omitted, time: .shortened)) · \(title)"
        }
    }

    private var inlineText: String {
        guard let g = glance else { return "—" }
        switch kind {
        case .fast:
            guard let start = g.fastStartedAt else { return String(localized: "Not fasting") }
            let minutes = max(Int(Date.now.timeIntervalSince(start) / 60), 0)
            return "\(minutes / 60):" + (minutes % 60 < 10 ? "0" : "") + "\(minutes % 60)"
        case .nextWorkout:
            guard let title = g.nextWorkoutTitle, let at = g.nextWorkoutAt else { return String(localized: "Nothing planned") }
            return "\(at.formatted(date: .omitted, time: .shortened)) \(title.prefix(12))"
        default:
            return detailText
        }
    }
}

extension WatchGlance {
    static var sample: WatchGlance {
        let now = Date(timeIntervalSinceReferenceDate: 820_000_000)
        return WatchGlance(kcal: 1240, kcalGoal: 2100, water: 5, waterGoal: 8,
                           fastStartedAt: now.addingTimeInterval(-9 * 3600), fastTargetMinutes: 960,
                           nextWorkoutTitle: String(localized: "Upper body"), nextWorkoutAt: now.addingTimeInterval(3 * 3600),
                           updatedAt: now)
    }
}

#Preview("Calories · circular", as: .accessoryCircular) {
    WatchGlanceWidget<CaloriesGlance>()
} timeline: { GlanceEntry(date: .now, glance: .sample) }

#Preview("Fast · rectangular", as: .accessoryRectangular) {
    WatchGlanceWidget<FastGlance>()
} timeline: { GlanceEntry(date: .now, glance: .sample) }
