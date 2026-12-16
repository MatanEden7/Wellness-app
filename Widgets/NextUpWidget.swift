import WidgetKit
import SwiftUI
import WellnessServices

struct NextUpProvider: TimelineProvider {
    func placeholder(in context: Context) -> NextUpEntry {
        NextUpEntry(date: .now, events: [], markDoneEventId: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (NextUpEntry) -> Void) {
        completion(Self.entry(at: .now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NextUpEntry>) -> Void) {
        // An entry as each event starts (it leaves the list) and at midnight.
        let now = Date.now
        let dates = WidgetTimelinePolicy.entryDates(snapshot: WidgetSnapshotStore.load(), from: now, events: true)
        completion(Timeline(entries: dates.map(Self.entry(at:)),
                            policy: .after(WidgetTimelinePolicy.refreshDate(entries: dates, now: now))))
    }

    /// Only events that haven't started yet (WID-4), and the one "Mark done" can
    /// tick off (§25 H6; nil while `ReleaseScope.showsHomeEditor` is off).
    static func entry(at date: Date) -> NextUpEntry {
        let snapshot = WidgetSnapshotStore.loadResolved(at: date)
        return NextUpEntry(
            date: date, events: snapshot?.nextEvents ?? [],
            markDoneEventId: WidgetQuickActions.resolve(snapshot: snapshot, at: date).markDoneEventId)
    }
}

struct NextUpEntry: TimelineEntry {
    let date: Date
    let events: [WidgetEvent]
    let markDoneEventId: String?
}

struct NextUpWidget: Widget {
    let kind = "NextUpWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: NextUpProvider()) { entry in
            NextUpWidgetView(entry: entry)
                .widgetURL(WellnessDeepLink.calendar.url)
                .widgetTypeCap()
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Next Up")
        .description("Your upcoming events.")
        .supportedFamilies(galleryFamilies(kind))
    }
}

struct NextUpWidgetView: View {
    let entry: NextUpEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Next Up")
                .font(.headline)

            if entry.events.isEmpty {
                Text("No upcoming events")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(entry.events.prefix(3)) { event in
                    HStack(spacing: 6) {
                        eventIcon(event.type)
                            .font(.caption)
                            .frame(width: 16)
                        Text(event.title)
                            .font(.caption)
                            .lineLimit(1).minimumScaleFactor(0.85)
                        Spacer()
                        Text(event.scheduledAt.formatted(date: .omitted, time: .shortened))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        if event.id == entry.markDoneEventId {
                            MarkDoneButton(eventKey: event.id, title: event.title)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func eventIcon(_ type: String) -> some View {
        switch type {
        case "meal": Image(systemName: "fork.knife").foregroundStyle(.orange)
        case "workout": Image(systemName: "dumbbell").foregroundStyle(.blue)
        case "sleep": Image(systemName: "moon.zzz").foregroundStyle(.purple)
        default: Image(systemName: "calendar").foregroundStyle(.secondary)
        }
    }
}
