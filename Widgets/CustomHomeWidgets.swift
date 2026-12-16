import AppIntents
import SwiftUI
import WidgetKit
import WellnessServices

// Widgets you configure (§25 H5, Pro, `ReleaseScope.proCustomHome`).
//
// Hiding a widget kind: `WidgetBundleBuilder` has no `if` (only `if #available`),
// so both widgets below are always in the bundle and list no families while the
// feature is off — a widget with no supported families never appears in the
// widget gallery. `WidgetFeatureGate.customHome` decides: flag on, and (once the
// subscription exists) the user has Pro as the app last shared it. The gallery
// reads the families when the extension starts, so a new Pro user may need the
// extension restarted (the system does this on the next app update or reboot).
// A widget already placed when Pro lapses stays, and shows the free Today layout
// (Today, your way) or a "part of Pro" note (My stats).
//
// The free "Today" widget stays a `StaticConfiguration`, unchanged: moving it to an
// App Intent configuration would put an "Edit widget" menu on everyone's widget,
// Pro or not. The configurable Today is its own kind next to it.

private let customHomeFamilies: [WidgetFamily] = [.systemSmall, .systemMedium, .systemLarge]

/// Parked: the families now come from `WidgetGallery` (`galleryFamilies`). Families a
/// Custom Home widget offers now: none while the feature is off or locked.
private func customHomeSupportedFamilies(_ families: [WidgetFamily]) -> [WidgetFamily] {
    WidgetFeatureGate.customHome() ? families : []
}

// MARK: - Today, your way

struct TodayNumbersIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Numbers to show"
    static let description = IntentDescription("Choose which of today's numbers the widget shows.")

    @Parameter(title: "Calories", default: true)
    var calories: Bool

    @Parameter(title: "Protein, carbs and fat", default: true)
    var macros: Bool

    @Parameter(title: "Water", default: true)
    var water: Bool

    init() {}

    var options: TodayWidgetOptions {
        TodayWidgetOptions(calories: calories, macros: macros, water: water)
    }
}

struct TodayCustomEntry: TimelineEntry {
    let date: Date
    let today: TodayEntry
    let options: TodayWidgetOptions
}

struct TodayCustomProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> TodayCustomEntry {
        TodayCustomEntry(date: .now, today: TodayEntry(date: .now, snapshot: nil, actions: .none), options: .all)
    }

    func snapshot(for configuration: TodayNumbersIntent, in context: Context) async -> TodayCustomEntry {
        entry(at: .now, configuration)
    }

    func timeline(for configuration: TodayNumbersIntent, in context: Context) async -> Timeline<TodayCustomEntry> {
        let now = Date.now
        let dates = WidgetTimelinePolicy.entryDates(snapshot: WidgetSnapshotStore.load(), from: now, events: true)
        return Timeline(entries: dates.map { entry(at: $0, configuration) },
                        policy: .after(WidgetTimelinePolicy.refreshDate(entries: dates, now: now)))
    }

    private func entry(at date: Date, _ configuration: TodayNumbersIntent) -> TodayCustomEntry {
        TodayCustomEntry(
            date: date, today: TodayEntry.at(date),
            options: TodayWidgetOptions.resolve(configuration.options, unlocked: WidgetFeatureGate.customHome()))
    }
}

struct TodayCustomWidget: Widget {
    let kind = "TodayCustomWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: TodayNumbersIntent.self, provider: TodayCustomProvider()) { entry in
            TodayWidgetView(entry: entry.today, options: entry.options)
                .widgetURL(WellnessDeepLink.meals.url)
                .widgetTypeCap()
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Today, your way")
        .description("Today's nutrition — you choose the numbers.")
        .supportedFamilies(galleryFamilies(kind))
    }
}

// MARK: - My stats

/// The stats offered in the widget's edit menu (mirrors `WidgetStat`).
enum WidgetStatOption: String, AppEnum {
    case calories, protein, carbs, fat, water, streak, weekWorkouts, weekMeals, weekSleep

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Stat"
    static let caseDisplayRepresentations: [WidgetStatOption: DisplayRepresentation] = [
        .calories: "Calories",
        .protein: "Protein",
        .carbs: "Carbs",
        .fat: "Fat",
        .water: "Water",
        .streak: "Workout streak",
        .weekWorkouts: "Workout days this week",
        .weekMeals: "Days with meals this week",
        .weekSleep: "Nights logged this week",
    ]

    var stat: WidgetStat { WidgetStat(rawValue: rawValue) ?? .calories }
}

struct MyStatsIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "My stats"
    static let description = IntentDescription("Pick up to 4 stats. Empty slots are skipped.")

    @Parameter(title: "First stat", default: .calories)
    var first: WidgetStatOption?

    @Parameter(title: "Second stat", default: .protein)
    var second: WidgetStatOption?

    @Parameter(title: "Third stat", default: .water)
    var third: WidgetStatOption?

    @Parameter(title: "Fourth stat", default: .streak)
    var fourth: WidgetStatOption?

    init() {}

    var picks: [WidgetStat?] { [first, second, third, fourth].map { $0?.stat } }
}

struct MyStatsEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
    let stats: [WidgetStat]
    /// false: Pro lapsed (or the flag went off) after the widget was placed.
    let unlocked: Bool
}

struct MyStatsProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> MyStatsEntry {
        MyStatsEntry(date: .now, snapshot: nil, stats: WidgetStat.defaultPicks, unlocked: true)
    }

    func snapshot(for configuration: MyStatsIntent, in context: Context) async -> MyStatsEntry {
        entry(at: .now, configuration)
    }

    func timeline(for configuration: MyStatsIntent, in context: Context) async -> Timeline<MyStatsEntry> {
        // Any stat may be picked: every clock moment (fast goal, events, stale).
        let now = Date.now
        let dates = WidgetTimelinePolicy.entryDates(snapshot: WidgetSnapshotStore.load(), from: now,
                                                    fastGoal: true, events: true, staleness: true)
        return Timeline(entries: dates.map { entry(at: $0, configuration) },
                        policy: .after(WidgetTimelinePolicy.refreshDate(entries: dates, now: now)))
    }

    private func entry(at date: Date, _ configuration: MyStatsIntent) -> MyStatsEntry {
        let snapshot = WidgetSnapshotStore.loadResolved(at: date)
        return MyStatsEntry(
            date: date, snapshot: snapshot,
            stats: WidgetStatSelection.resolve(configuration.picks, snapshot: snapshot),
            unlocked: WidgetFeatureGate.customHome())
    }
}

struct MyStatsWidget: Widget {
    let kind = "MyStatsWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: MyStatsIntent.self, provider: MyStatsProvider()) { entry in
            MyStatsWidgetView(entry: entry)
                .widgetURL(WellnessDeepLink.dashboard.url)
                .widgetTypeCap()
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("My stats")
        .description("Up to 4 stats you choose.")
        .supportedFamilies(galleryFamilies(kind))
    }
}

struct MyStatsWidgetView: View {
    let entry: MyStatsEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if !entry.unlocked {
            VStack(spacing: 6) {
                Image(systemName: "star.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.orange)
                Text("My stats is part of Pro")
                    .font(.caption)
                    .multilineTextAlignment(.center)
            }
        } else if let snapshot = entry.snapshot {
            if family == .systemLarge {
                VStack(alignment: .leading, spacing: 12) {
                    Text("My stats")
                        .font(.headline)
                    ForEach(entry.stats, id: \.self) { stat in
                        StatRow(stat: stat, reading: stat.reading(from: snapshot))
                    }
                    Spacer(minLength: 0)
                }
            } else {
                // Two columns; leading → trailing follows the reading order (RTL).
                let rows = stride(from: 0, to: entry.stats.count, by: 2).map {
                    Array(entry.stats[$0..<min($0 + 2, entry.stats.count)])
                }
                VStack(alignment: .leading, spacing: family == .systemSmall ? 6 : 10) {
                    ForEach(rows.indices, id: \.self) { i in
                        HStack(alignment: .top, spacing: 8) {
                            ForEach(rows[i], id: \.self) { stat in
                                StatTile(stat: stat, reading: stat.reading(from: snapshot), compact: family == .systemSmall)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            if rows[i].count == 1 { Spacer().frame(maxWidth: .infinity) }
                        }
                    }
                }
            }
        } else {
            Text("Open the app to start tracking")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

/// One stat in the grid (small / medium).
private struct StatTile: View {
    let stat: WidgetStat
    let reading: WidgetStatReading
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 3) {
                Image(systemName: stat.icon)
                    .font(.system(size: compact ? 9 : 11))
                    .foregroundStyle(stat.color)
                Text(stat.title)
                    .font(.system(size: compact ? 9 : 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            StatValueText(stat: stat, reading: reading)
                .font(compact ? .callout.bold() : .title3.bold())
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            if !compact, let progress = reading.progress {
                ProgressView(value: progress).tint(stat.color)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// One stat as a full-width row (large).
private struct StatRow: View {
    let stat: WidgetStat
    let reading: WidgetStatReading

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: stat.icon)
                    .foregroundStyle(stat.color)
                    .frame(width: 20)
                Text(stat.title)
                    .font(.subheadline)
                Spacer()
                StatValueText(stat: stat, reading: reading)
                    .font(.subheadline.bold())
            }
            if let progress = reading.progress {
                ProgressView(value: progress).tint(stat.color)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// "1,240 / 2,000", "85 g", "3" — the value with its goal where it has one.
private struct StatValueText: View {
    let stat: WidgetStat
    let reading: WidgetStatReading

    var body: some View {
        switch stat {
        case .carbs, .fat:
            Text("\(reading.value) g")
        case .protein where (reading.goal ?? 0) == 0:
            Text("\(reading.value) g")
        default:
            if let goal = reading.goal, goal > 0 {
                Text(verbatim: "\(reading.value)/\(goal)")
            } else {
                Text(verbatim: "\(reading.value)")
            }
        }
    }
}

extension WidgetStat {
    var title: LocalizedStringKey {
        switch self {
        case .calories: "Calories"
        case .protein: "Protein"
        case .carbs: "Carbs"
        case .fat: "Fat"
        case .water: "Water"
        case .streak: "Workout streak"
        case .weekWorkouts: "Workout days"
        case .weekMeals: "Days with meals"
        case .weekSleep: "Nights logged"
        }
    }

    var icon: String {
        switch self {
        case .calories: "flame"
        case .protein: "p.circle"
        case .carbs: "c.circle"
        case .fat: "f.circle"
        case .water: "drop.fill"
        case .streak: "flame.fill"
        case .weekWorkouts: "dumbbell"
        case .weekMeals: "fork.knife"
        case .weekSleep: "moon.zzz"
        }
    }

    var color: Color {
        switch self {
        case .calories: .green
        case .protein: .blue
        case .carbs: .orange
        case .fat: .yellow
        case .water: .cyan
        case .streak: .orange
        case .weekWorkouts: .blue
        case .weekMeals: .orange
        case .weekSleep: .purple
        }
    }
}
