import WidgetKit
import SwiftUI
import WellnessServices

struct StreakProvider: TimelineProvider {
    func placeholder(in context: Context) -> StreakEntry {
        StreakEntry(date: .now, streak: 0, lastWorkout: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (StreakEntry) -> Void) {
        completion(Self.entry(at: .now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StreakEntry>) -> Void) {
        // One entry now and one at midnight: a streak with no workout yesterday reads 0.
        let now = Date.now
        let dates = WidgetSnapshotStore.timelineDates(from: now)
        completion(Timeline(entries: dates.map { Self.entry(at: $0) },
                            policy: .after(WidgetTimelinePolicy.refreshDate(entries: dates, now: now))))
    }

    static func entry(at date: Date) -> StreakEntry {
        let snapshot = WidgetSnapshotStore.loadResolved(at: date)
        return StreakEntry(date: date, streak: snapshot?.workoutStreak ?? 0, lastWorkout: snapshot?.lastWorkoutDate)
    }
}

struct StreakEntry: TimelineEntry {
    let date: Date
    let streak: Int
    let lastWorkout: Date?
}

struct StreakWidget: Widget {
    let kind = "StreakWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: StreakProvider()) { entry in
            StreakWidgetView(entry: entry)
                .widgetURL(WellnessDeepLink.workouts.url)
                .widgetTypeCap()
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Streak")
        .description("Your workout streak.")
        .supportedFamilies(galleryFamilies(kind))
    }
}

struct StreakWidgetView: View {
    let entry: StreakEntry

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: "flame.fill")
                .font(.title)
                .foregroundStyle(.orange)
            Text(verbatim: "\(entry.streak)")
                .font(.title.bold())
            Text("day streak")
                .font(.caption)
                .foregroundStyle(.secondary)
            if let last = entry.lastWorkout {
                Text(last.formatted(date: .abbreviated, time: .omitted))
                    .font(.system(size: 9))
                    .foregroundStyle(.tertiary)
            }
        }
    }
}
