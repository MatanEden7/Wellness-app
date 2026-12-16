import WidgetKit
import SwiftUI
import WellnessServices

struct WeekProvider: TimelineProvider {
    func placeholder(in context: Context) -> WeekEntry {
        WeekEntry(date: .now, days: [])
    }

    func getSnapshot(in context: Context, completion: @escaping (WeekEntry) -> Void) {
        completion(WeekEntry(date: .now, days: Self.days(at: .now)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WeekEntry>) -> Void) {
        let now = Date.now
        let dates = WidgetSnapshotStore.timelineDates(from: now)
        completion(Timeline(entries: dates.map { WeekEntry(date: $0, days: Self.days(at: $0)) },
                            policy: .after(WidgetTimelinePolicy.refreshDate(entries: dates, now: now))))
    }

    /// Empty when the saved week is from an earlier week (WID-4).
    static func days(at date: Date) -> [WidgetDayStatus] {
        WidgetSnapshotStore.loadResolved(at: date)?.weekAdherence ?? []
    }
}

struct WeekEntry: TimelineEntry {
    let date: Date
    let days: [WidgetDayStatus]
}

struct WeekWidget: Widget {
    let kind = "WeekWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WeekProvider()) { entry in
            WeekWidgetView(entry: entry)
                .widgetURL(WellnessDeepLink.dashboard.url)
                .widgetTypeCap()
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Week")
        .description("Adherence overview for this week.")
        .supportedFamilies(galleryFamilies(kind))
    }
}

struct WeekWidgetView: View {
    let entry: WeekEntry

    /// Sunday-first, localized (Hebrew: א ב ג ...). `dayOfWeek` is 1 = Sunday and
    /// the symbol arrays are always Sunday-first, whatever the locale's first weekday.
    private func label(for dayOfWeek: Int) -> String {
        let symbols = Calendar.current.veryShortStandaloneWeekdaySymbols
        return symbols.indices.contains(dayOfWeek - 1) ? symbols[dayOfWeek - 1] : ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("This Week")
                .font(.headline)

            if entry.days.isEmpty {
                Text("Open the app to start tracking")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 8) {
                    ForEach(0..<7, id: \.self) { i in
                        Text(verbatim: label(for: i + 1))
                            .font(.caption2.bold())
                            .foregroundStyle(.secondary)
                    }
                    ForEach(entry.days.indices, id: \.self) { i in
                        let day = entry.days[i]
                        VStack(spacing: 2) {
                            DotRow(meals: day.mealsLogged, workout: day.workoutDone, sleep: day.sleepLogged)
                        }
                    }
                }

                HStack(spacing: 12) {
                    LegendDot(color: .orange, label: "Meals")
                    LegendDot(color: .blue, label: "Workout")
                    LegendDot(color: .purple, label: "Sleep")
                }
                .font(.caption2)
            }
        }
    }
}

struct DotRow: View {
    let meals: Bool
    let workout: Bool
    let sleep: Bool

    var body: some View {
        HStack(spacing: 2) {
            Circle()
                .fill(meals ? .orange : .gray.opacity(0.3))
                .frame(width: 6, height: 6)
            Circle()
                .fill(workout ? .blue : .gray.opacity(0.3))
                .frame(width: 6, height: 6)
            Circle()
                .fill(sleep ? .purple : .gray.opacity(0.3))
                .frame(width: 6, height: 6)
        }
    }
}

struct LegendDot: View {
    let color: Color
    let label: LocalizedStringKey

    var body: some View {
        HStack(spacing: 3) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Text(label)
                .foregroundStyle(.secondary)
        }
    }
}
