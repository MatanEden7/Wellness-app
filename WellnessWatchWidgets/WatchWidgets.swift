import SwiftUI
import WidgetKit
import WellnessModels
import WellnessWatchUI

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

// `WatchGlanceKind` and the complication layout (`WatchGlanceView`): WellnessWatchUI.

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
            WatchGlanceFamilyView(kind: kind, glance: entry.glance, now: entry.date)
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName(Text(kind.name))
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner])
    }
}

/// Passes the family (and the entry's time) to the layout in WellnessWatchUI.
struct WatchGlanceFamilyView: View {
    @Environment(\.widgetFamily) private var family
    let kind: WatchGlanceKind
    let glance: WatchGlance?
    let now: Date

    var body: some View {
        WatchGlanceView(kind: kind, glance: glance, face: face, now: now)
    }

    private var face: WatchFace {
        switch family {
        case .accessoryInline: .inline
        case .accessoryRectangular: .rectangular
        case .accessoryCorner: .corner
        default: .circular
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
