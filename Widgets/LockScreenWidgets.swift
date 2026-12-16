import WidgetKit
import SwiftUI
import WellnessServices

struct LockScreenCalorieWidget: Widget {
    let kind = "LockScreenCalorie"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: TodayProvider()) { entry in
            Group {
                if let snapshot = entry.snapshot {
                    Gauge(value: snapshot.kcalProgress) {
                        Image(systemName: "flame")
                    }
                    .gaugeStyle(.accessoryCircular)
                } else {
                    Image(systemName: "flame")
                        .widgetAccentable()
                }
            }
            .widgetURL(WellnessDeepLink.meals.url)
            .widgetTypeCap()
            .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Calories")
        .description("Calorie ring on your lock screen.")
        // Parked once the Home widgets' own Lock Screen calories show (§25); placed ones keep working.
        .supportedFamilies(galleryFamilies(kind))
    }
}

struct LockScreenNextEventWidget: Widget {
    let kind = "LockScreenNextEvent"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: NextUpProvider()) { entry in
            Group {
                if let event = entry.events.first {
                    VStack(alignment: .leading) {
                        Text(event.title)
                            .font(.caption)
                            .lineLimit(1).minimumScaleFactor(0.85)
                            .widgetAccentable()
                        Text(event.scheduledAt.formatted(date: .omitted, time: .shortened))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text("No events")
                        .font(.caption)
                }
            }
            .widgetURL(WellnessDeepLink.calendar.url)
            .widgetTypeCap()
            .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Next Event")
        .description("Your next scheduled event.")
        .supportedFamilies(galleryFamilies(kind))
    }
}

struct LockScreenStreakWidget: Widget {
    let kind = "LockScreenStreak"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: StreakProvider()) { entry in
            Text("\(entry.streak) day streak")
                .font(.caption)
                .widgetURL(WellnessDeepLink.workouts.url)
                .widgetTypeCap()
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Streak")
        .description("Workout streak on your lock screen.")
        // Parked once the Home widgets' own Lock Screen streak shows (§25); placed ones keep working.
        .supportedFamilies(galleryFamilies(kind))
    }
}
