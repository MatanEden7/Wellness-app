import AppIntents
import Charts
import SwiftUI
import WidgetKit
import WellnessModels
import WellnessServices
import WellnessWidgetsUI

// Every in-app Home widget as an iOS Home Screen widget (§25), and the key metrics on
// the Lock Screen. One WidgetKit kind per Home widget, so each shows in the iOS
// widget gallery under its own name and description. What each shows comes from
// `HomeScreenWidgetKind.content` (WellnessServices, unit-tested) — the in-app widget's
// own reading — and small / medium / large draw it with the in-app widget's view
// (`HomeWidgetView`, WellnessWidgetsUI), so both look the same.
//
// Gating: `HomeScreenWidgetGate.families` — no families (so not in the gallery) while
// `ReleaseScope.showsHomeEditor` is off; the fasting timer needs its Pro feature's flag.
// A placed widget whose feature lapses draws its "turned off" or "part of Pro" state
// instead of vanishing.

// MARK: - Kinds as types (a `Widget` needs `init()`, so one tag type per kind)

protocol HomeKindTag {
    static var kind: HomeScreenWidgetKind { get }
}

enum CaloriesKind: HomeKindTag { static var kind: HomeScreenWidgetKind { .calories } }
enum ProteinKind: HomeKindTag { static var kind: HomeScreenWidgetKind { .protein } }
enum CarbsKind: HomeKindTag { static var kind: HomeScreenWidgetKind { .carbs } }
enum FatKind: HomeKindTag { static var kind: HomeScreenWidgetKind { .fat } }
enum WaterKind: HomeKindTag { static var kind: HomeScreenWidgetKind { .water } }
enum TodayScheduleKind: HomeKindTag { static var kind: HomeScreenWidgetKind { .todaySchedule } }
enum NextWorkoutKind: HomeKindTag { static var kind: HomeScreenWidgetKind { .nextWorkout } }
enum FastTimerKind: HomeKindTag { static var kind: HomeScreenWidgetKind { .fastTimer } }
enum TodayWorkoutsKind: HomeKindTag { static var kind: HomeScreenWidgetKind { .todayWorkouts } }
enum StreakKind: HomeKindTag { static var kind: HomeScreenWidgetKind { .streak } }
enum SleepKind: HomeKindTag { static var kind: HomeScreenWidgetKind { .sleep } }
enum LastNightKind: HomeKindTag { static var kind: HomeScreenWidgetKind { .lastNight } }
enum WeightKind: HomeKindTag { static var kind: HomeScreenWidgetKind { .weight } }
enum WeightTrendKind: HomeKindTag { static var kind: HomeScreenWidgetKind { .weightTrend } }
enum StepsKind: HomeKindTag { static var kind: HomeScreenWidgetKind { .steps } }
enum ActiveEnergyKind: HomeKindTag { static var kind: HomeScreenWidgetKind { .activeEnergy } }
enum HeartRateKind: HomeKindTag { static var kind: HomeScreenWidgetKind { .heartRate } }
enum InsightsKind: HomeKindTag { static var kind: HomeScreenWidgetKind { .insights } }
enum QuickLogKind: HomeKindTag { static var kind: HomeScreenWidgetKind { .quickLog } }
enum NutritionKind: HomeKindTag { static var kind: HomeScreenWidgetKind { .nutrition } }

// MARK: - Families

extension HomeWidgetFamily {
    var widgetFamily: WidgetFamily {
        switch self {
        case .small: .systemSmall
        case .medium: .systemMedium
        case .large: .systemLarge
        case .circular: .accessoryCircular
        case .rectangular: .accessoryRectangular
        case .inline: .accessoryInline
        }
    }

    init(_ family: WidgetFamily) {
        switch family {
        case .systemMedium: self = .medium
        case .systemLarge, .systemExtraLarge: self = .large
        case .accessoryCircular: self = .circular
        case .accessoryRectangular: self = .rectangular
        case .accessoryInline: self = .inline
        default: self = .small
        }
    }
}

// MARK: - Timeline

struct HomeKindEntry: TimelineEntry {
    let date: Date
    let kind: HomeScreenWidgetKind
    let content: HomeScreenWidgetContent
    /// Smart Stack: how much this entry wants the top (`HomeScreenWidgetKind.relevance`).
    var relevance: TimelineEntryRelevance? = nil
    /// The edit menu was set without Pro Custom Home: the widget says so in one line.
    var settingsNeedPro = false
    /// The app hasn't written for 6 hours: "open the app to update" under today's numbers.
    var stale = false

    static func at(_ date: Date, kind: HomeScreenWidgetKind, family: HomeWidgetFamily,
                   options: HomeWidgetOptions = .standard) -> HomeKindEntry {
        timeline(at: [date], kind: kind, family: family, options: options)[0]
    }

    /// Entries for `dates`, from one read of the snapshot, the taps and the Pro state —
    /// the extension's memory budget is small.
    static func timeline(at dates: [Date], kind: HomeScreenWidgetKind, family: HomeWidgetFamily,
                         options: HomeWidgetOptions) -> [HomeKindEntry] {
        let unlocked = WidgetProState.load()
        let needsPro = kind.settingsNeedPro(options, unlocked: unlocked)
        return zip(dates, WidgetSnapshotStore.loadResolved(at: dates)).map { date, snapshot in
            let content = kind.content(snapshot: snapshot, family: family, at: date, unlocked: unlocked, options: options)
            let relevance = kind.relevance(content: content, snapshot: snapshot, at: date)
            return HomeKindEntry(
                date: date, kind: kind, content: content,
                relevance: relevance.map { TimelineEntryRelevance(score: $0.score, duration: $0.duration) },
                settingsNeedPro: needsPro,
                stale: kind.isStale(content, snapshot: snapshot, at: date))
        }
    }

    /// Now, midnight, the moment a running fast reaches its goal and the moment the next
    /// workout starts — a handful of entries. A running fast's clock is drawn live
    /// (`Text(.timer)`), so it needs no entry per minute.
    static func timeline(kind: HomeScreenWidgetKind, family: HomeWidgetFamily,
                         options: HomeWidgetOptions) -> Timeline<HomeKindEntry> {
        let now = Date.now
        var dates = WidgetSnapshotStore.timelineDates(from: now)
        if let snapshot = WidgetSnapshotStore.loadResolved(at: [now])[0] {
            if kind == .fastTimer, let end = snapshot.fasting?.active?.targetEnd, end > now { dates.append(end) }
            if kind == .nextWorkout, let start = snapshot.nextWorkouts?.first?.scheduledAt, start > now {
                dates.append(start.addingTimeInterval(1))
            }
            // Smart Stack: an entry where the relevance changes (an hour before a workout,
            // the water afternoon).
            dates += kind.relevanceDates(snapshot: snapshot, from: now)
            // The moment the numbers turn stale gets its own entry.
            if kind.showsStaleness, snapshot.staleAt > now { dates.append(snapshot.staleAt) }
        }
        let sorted = Set(dates).sorted()
        let entries = timeline(at: sorted, kind: kind, family: family, options: options)
        // The app reloads on change; the timeline only asks again after its last moment.
        return Timeline(entries: entries, policy: .after(WidgetTimelinePolicy.refreshDate(entries: sorted, now: now)))
    }

    static func placeholder(_ kind: HomeScreenWidgetKind) -> HomeKindEntry {
        HomeKindEntry(date: .now, kind: kind, content: .previewContent(kind))
    }

    /// The gallery shows sample numbers before the app has written any.
    static func gallery(_ kind: HomeScreenWidgetKind, family: HomeWidgetFamily, isPreview: Bool,
                        options: HomeWidgetOptions) -> HomeKindEntry {
        let entry = at(.now, kind: kind, family: family, options: options)
        return isPreview && entry.content == .noSnapshot ? placeholder(kind) : entry
    }
}

struct HomeKindProvider: TimelineProvider {
    let kind: HomeScreenWidgetKind

    func placeholder(in context: Context) -> HomeKindEntry { .placeholder(kind) }

    func getSnapshot(in context: Context, completion: @escaping (HomeKindEntry) -> Void) {
        completion(.gallery(kind, family: HomeWidgetFamily(context.family), isPreview: context.isPreview,
                            options: .standard))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<HomeKindEntry>) -> Void) {
        completion(HomeKindEntry.timeline(kind: kind, family: HomeWidgetFamily(context.family), options: .standard))
    }
}

// MARK: - Per-widget settings (Pro Custom Home)

/// The edit menu of a widget that has settings in the app (§25): "show what's left",
/// "hide the trend". Applied only while Pro Custom Home is unlocked
/// (`HomeScreenWidgetKind.effectiveOptions`), as the app ignores them without it.
protocol HomeWidgetSettingsIntent: WidgetConfigurationIntent {
    var options: HomeWidgetOptions { get }
}

/// Goal widgets (calories, macros, water): both settings.
struct HomeGoalWidgetSettings: HomeWidgetSettingsIntent {
    static let title: LocalizedStringResource = "Widget settings"
    static let description = IntentDescription("Part of Pro: show what's left to your goal, or hide the trend line.")

    @Parameter(title: "Show what's left", default: false)
    var showsRemaining: Bool

    @Parameter(title: "Hide the trend", default: false)
    var hidesTrend: Bool

    init() {}

    var options: HomeWidgetOptions { HomeWidgetOptions(showsRemaining: showsRemaining, hidesTrend: hidesTrend) }
}

/// Widgets with a trend line only (workouts, sleep, weight).
struct HomeTrendWidgetSettings: HomeWidgetSettingsIntent {
    static let title: LocalizedStringResource = "Widget settings"
    static let description = IntentDescription("Part of Pro: hide the trend line.")

    @Parameter(title: "Hide the trend", default: false)
    var hidesTrend: Bool

    init() {}

    var options: HomeWidgetOptions { HomeWidgetOptions(hidesTrend: hidesTrend) }
}

struct HomeKindSettingsProvider<Intent: HomeWidgetSettingsIntent>: AppIntentTimelineProvider {
    let kind: HomeScreenWidgetKind

    func placeholder(in context: Context) -> HomeKindEntry { .placeholder(kind) }

    func snapshot(for configuration: Intent, in context: Context) async -> HomeKindEntry {
        .gallery(kind, family: HomeWidgetFamily(context.family), isPreview: context.isPreview,
                 options: configuration.options)
    }

    func timeline(for configuration: Intent, in context: Context) async -> Timeline<HomeKindEntry> {
        HomeKindEntry.timeline(kind: kind, family: HomeWidgetFamily(context.family), options: configuration.options)
    }
}

/// A Home widget kind with settings: the same widget as `HomeKindWidget`, with an edit menu.
struct HomeKindSettingsWidget<Tag: HomeKindTag, Intent: HomeWidgetSettingsIntent>: Widget {
    var allFamilies = false

    var body: some WidgetConfiguration {
        let kind = Tag.kind
        return AppIntentConfiguration(kind: kind.widgetKind, intent: Intent.self,
                                      provider: HomeKindSettingsProvider<Intent>(kind: kind)) { entry in
            HomeKindWidgetView(entry: entry)
                .widgetURL(kind.tapLink(entry.content).url)
                .widgetTypeCap()
                .containerBackground(for: .widget) { HomeWidgetBackground() }
        }
        .configurationDisplayName(Text(kind.galleryName))
        .description(Text(kind.galleryDescription))
        .supportedFamilies(homeKindFamilies(kind, allFamilies: allFamilies))
        // Host mode leaves the margins to the system.
    }
}

/// The families a kind offers: per `HomeScreenWidgetGate`, or all of them for previews.
func homeKindFamilies(_ kind: HomeScreenWidgetKind, allFamilies: Bool) -> [WidgetFamily] {
    let all: [HomeWidgetFamily] = allFamilies
        ? HomeWidgetFamily.allCases.filter {
            kind == .nutrition ? ($0 == .medium || $0 == .large) : (!$0.isLockScreen || kind.onLockScreen)
        }
        : WidgetGallery.families(kind.widgetKind)
    return all.map(\.widgetFamily)
}

/// The sizes the gallery offers for `kind` now (`WidgetGallery`, one list for every widget).
func galleryFamilies(_ kind: String) -> [WidgetFamily] {
    WidgetGallery.families(kind).map(\.widgetFamily)
}

// MARK: - Widget

struct HomeKindWidget<Tag: HomeKindTag>: Widget {
    /// Previews draw every family whatever the flags say.
    var allFamilies = false

    var body: some WidgetConfiguration {
        let kind = Tag.kind
        return StaticConfiguration(kind: kind.widgetKind, provider: HomeKindProvider(kind: kind)) { entry in
            HomeKindWidgetView(entry: entry)
                .widgetURL(kind.tapLink(entry.content).url)
                .widgetTypeCap()
                .containerBackground(for: .widget) { HomeWidgetBackground() }
        }
        .configurationDisplayName(Text(kind.galleryName))
        .description(Text(kind.galleryDescription))
        .supportedFamilies(homeKindFamilies(kind, allFamilies: allFamilies))
        // Host mode leaves the margins to the system.
    }
}

struct HomeWidgetBackground: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryCircular, .accessoryRectangular, .accessoryInline:
            Color.clear
        default:
            // The in-app widget's surface (`HomeWidgetPalette.standard`).
            Rectangle().fill(.fill.tertiary)
        }
    }
}

// MARK: - Gallery copy

extension HomeScreenWidgetKind {
    /// The name in the iOS widget gallery.
    var galleryName: LocalizedStringResource {
        switch self {
        case .calories: "Calories"
        case .protein: "Protein"
        case .carbs: "Carbs"
        case .fat: "Fat"
        case .water: "Water"
        case .todaySchedule: "Today's plan"
        case .nextWorkout: "Next workout"
        case .fastTimer: "Fasting timer"
        case .todayWorkouts: "Today's workouts"
        case .streak: "Streak"
        case .sleep: "Sleep"
        case .lastNight: "Last night"
        case .weight: "Weight"
        case .weightTrend: "Weight trend"
        case .steps: "Steps"
        case .activeEnergy: "Active energy"
        case .heartRate: "Heart rate"
        case .insights: "Insights"
        case .quickLog: "Quick log"
        case .nutrition: "Calories & macros"
        }
    }

    /// The line under the name in the gallery.
    var galleryDescription: LocalizedStringResource {
        switch self {
        case .calories: "Today's calories against your goal."
        case .protein: "Today's protein against your goal."
        case .carbs: "Carbs eaten today."
        case .fat: "Fat eaten today."
        case .water: "Glasses of water today, with a button to add one."
        case .todaySchedule: "How much of today's plan is done."
        case .nextWorkout: "Your next planned workout."
        case .fastTimer: "Your fast as it runs, with start and stop."
        case .todayWorkouts: "Workouts done today."
        case .streak: "Days in a row with a workout."
        case .sleep: "How long you slept, against your goal."
        case .lastNight: "Last night's sleep at a glance."
        case .weight: "Your latest weigh-in."
        case .weightTrend: "Your weight over the last 30 days."
        case .steps: "Today's steps from Apple Health."
        case .activeEnergy: "Active energy burned today, from Apple Health."
        case .heartRate: "Your latest heart rate from Apple Health."
        case .insights: "Your top insight from the last weeks."
        case .quickLog: "Log water, a meal, your weight or a fast in one tap."
        case .nutrition: "Today's calories with protein, carbs and fat — and the week's trend in large."
        }
    }

    var icon: String { HomeWidgetCopy.icon(homeCard) }
    var accent: Color { HomeWidgetPalette.defaultAccent(homeCard.category) }
}

// MARK: - Numbers

extension HomeWidgetReading {
    /// The value as the widgets write it: h:mm for a fast, one decimal for hours and kg.
    var valueText: String {
        let v = value ?? 0
        if unit == .duration {
            let minutes = Int(v)
            return "\(minutes / 60):" + String(format: "%02d", minutes % 60)
        }
        return v.formatted(.number.precision(.fractionLength(unit.decimals)))
    }

    /// The value with its localized unit ("1,240 kcal").
    var valueWithUnit: String {
        [valueText, HomeWidgetCopy.unit(unit, value: value)].compactMap { $0 }.joined(separator: " ")
    }

    var isRunningFast: Bool { unit == .duration && empty == nil && date != nil }
}

// MARK: - The view

struct HomeKindWidgetView: View {
    let entry: HomeKindEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryCircular: HomeKindCircular(entry: entry).modifier(LockScreenSpeech(entry: entry))
        case .accessoryRectangular: HomeKindRectangular(entry: entry).modifier(LockScreenSpeech(entry: entry))
        case .accessoryInline: HomeKindInline(entry: entry).modifier(LockScreenSpeech(entry: entry))
        default: HomeKindSystemView(entry: entry, family: HomeWidgetFamily(family))
        }
    }
}

/// Small, medium and large: the in-app widget (`HomeWidgetView`) at the matching layout
/// — small = ½, medium = full, large = big — with the widget's buttons under it.
struct HomeKindSystemView: View {
    let entry: HomeKindEntry
    let family: HomeWidgetFamily
    /// False in StandBy (the background removed): a small reading turns into one big numeral.
    @Environment(\.showsWidgetContainerBackground) private var showsBackground

    private var kind: HomeScreenWidgetKind { entry.kind }
    private var width: HomeWidgetWidth { family == .small ? .half : .full }
    private var big: Bool { family == .large }

    var body: some View {
        Group {
            switch entry.content {
            case .reading(let reading) where standBy(reading):
                StandByReadingView(kind: kind, reading: reading, stale: entry.stale)
            case .reading(let reading):
                HomeWidgetView(kind: kind.homeCard, reading: reading, width: width, big: big,
                               accessoryInCorner: inCorner) {
                    accessory(reading)
                    if entry.stale { StaleHint() }
                    if entry.settingsNeedPro {
                        Label("Settings need Pro", systemImage: "lock.fill")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                }
            case .nutrition(let nutrition):
                VStack(alignment: .leading, spacing: 2) {
                    HomeNutritionWidgetView(reading: nutrition, big: big)
                    if entry.stale { StaleHint() }
                }
            case .quickLog(let log):
                HomeWidgetView(kind: .quickLog, reading: HomeWidgetReading(), width: width, big: big) {
                    QuickLogButtons(log: log, family: family)
                }
            case .hidden: note("Turned off in What to show", icon: "eye.slash")
            case .locked: note("Part of Pro", icon: "lock.fill")
            case .noSnapshot: note("Open the app to get started", icon: "arrow.up.forward.app")
            }
        }
        // The widget's own surface is the container background; host mode fills the
        // system's size inside its margins, ticks a fast live and marks accent parts.
        .environment(\.homeWidgetPalette, HomeWidgetPalette(background: Color.clear))
        .environment(\.homeWidgetIsWidgetKitHost, true)
    }

    @ViewBuilder
    private func accessory(_ reading: HomeWidgetReading) -> some View {
        switch kind {
        case .water:
            if family == .small {
                // An icon in the corner beside the title (shared view's corner slot).
                Button(intent: AddWaterGlassIntent()) {
                    Image(systemName: "plus.circle.fill")
                        .font(.title2)
                        .foregroundStyle(kind.accent)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Add a glass of water"))
            } else {
                AddWaterButton()
            }
        case .fastTimer:
            ToggleFastButton(running: reading.isRunningFast, compact: inCorner)
        default:
            EmptyView()
        }
    }

    /// StandBy: small, no background, a number to show (an empty reading keeps the
    /// card's own "no data yet" layout). Buttons stay off: StandBy is for glancing.
    private func standBy(_ reading: HomeWidgetReading) -> Bool {
        family == .small && !showsBackground && reading.empty == nil
            && (reading.value != nil || reading.isRunningFast)
    }

    /// Small water / fast widgets put their button in the corner, so it never takes the
    /// value's room. Not while the one-line "Settings need Pro" hint has to show.
    private var inCorner: Bool {
        family == .small && (kind == .water || kind == .fastTimer) && !entry.settingsNeedPro
    }

    private func note(_ text: LocalizedStringKey, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label {
                Text(kind.galleryName).lineLimit(1).minimumScaleFactor(0.7)
            } icon: {
                Image(systemName: kind.icon).foregroundStyle(kind.accent).widgetAccentable()
            }
            .font(.caption.bold())
            .foregroundStyle(.secondary)
            Spacer(minLength: 0)
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(.secondary)
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(3)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// Parked: the shared view's host mode now ticks a running fast live
/// (`homeWidgetIsWidgetKitHost`). Kept as a fallback.
/// A running fast, ticking live: the in-app fast widget's layout with the clock drawn by
/// the system (`Text(.timer)`, `ProgressView(timerInterval:)`) instead of a fixed number,
/// so it moves every second without timeline entries.
struct LiveFastView: View {
    let reading: HomeWidgetReading
    let width: HomeWidgetWidth
    let big: Bool

    private var accent: Color { HomeScreenWidgetKind.fastTimer.accent }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: HomeScreenWidgetKind.fastTimer.icon)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(accent)
                    .frame(width: 22, height: 22)
                    .background(accent.opacity(0.15), in: Circle())
                    .widgetAccentable()
                Text(HomeWidgetCopy.title(.fasting))
                    .font(width == .full ? .subheadline.weight(.semibold) : .caption.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
            if let range = fastRange(reading) {
                Text(range.lowerBound, style: .timer)
                    .font(.system(big ? .largeTitle : (width == .full ? .title : .title2), design: .rounded).bold())
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .widgetAccentable()
                ProgressView(timerInterval: range, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                    .tint(accent)
                    .widgetAccentable()
                if let goal = reading.goal, width == .full {
                    Text(range.upperBound, style: .time)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .accessibilityLabel(Text("\(Int(goal / 60)) h"))
                }
            }
            ToggleFastButton(running: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(HomeWidgetMetrics.padding(width))
    }
}

// MARK: - Buttons

/// Parked: the button now uses `ToggleFastActivityIntent` (WellnessServices), which also
/// starts / ends the fasting Live Activity. Start / stop fast (§25): queues the tap.
struct ToggleFastIntent: AppIntent {
    static let title: LocalizedStringResource = "Start or stop the fast"
    static let isDiscoverable = false

    init() {}

    func perform() async throws -> some IntentResult {
        if WidgetIntentHandler.toggleFast(at: .now) { WidgetReloader.reload(after: .stopFast) }
        return .result()
    }
}

struct ToggleFastButton: View {
    let running: Bool
    /// An icon only, for the corner of a small widget.
    var compact = false

    var body: some View {
        if compact {
            Button(intent: ToggleFastActivityIntent()) {
                Image(systemName: running ? "stop.circle.fill" : "play.circle.fill")
                    .font(.title2)
                    .foregroundStyle(HomeScreenWidgetKind.fastTimer.accent)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(running ? Text("Stop fast") : Text("Start fast"))
        } else {
            full
        }
    }

    private var full: some View {
        Button(intent: ToggleFastActivityIntent()) {
            Label(running ? LocalizedStringKey("Stop fast") : LocalizedStringKey("Start fast"),
                  systemImage: running ? "stop.fill" : "play.fill")
                .font(.caption.bold())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .tint(HomeScreenWidgetKind.fastTimer.accent)
    }
}

/// The quick-log tiles: water and fast are buttons that work in place; meal and
/// weight open the app (links, so only in medium and large).
struct QuickLogButtons: View {
    let log: HomeWidgetQuickLog
    let family: HomeWidgetFamily

    var body: some View {
        let columns = family == .small ? 1 : 2
        if tiles.isEmpty {
            // Small, with only links left (meal, weight): the whole widget opens the app.
            Text("Tap to log")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
        }
        Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            ForEach(Array(tiles.chunked(columns).enumerated()), id: \.offset) { _, row in
                GridRow {
                    ForEach(row, id: \.self) { tile in tileView(tile) }
                }
            }
        }
    }

    private enum Tile: Hashable { case water, meal, weight, fast }

    private var tiles: [Tile] {
        var result: [Tile] = []
        if log.water { result.append(.water) }
        if log.fast { result.append(.fast) }
        // A small widget is one tap target: links can't work there.
        if family != .small {
            if log.meal { result.append(.meal) }
            if log.weight { result.append(.weight) }
        }
        return result
    }

    @ViewBuilder
    private func tileView(_ tile: Tile) -> some View {
        switch tile {
        case .water:
            Button(intent: AddWaterGlassIntent()) { tileLabel("+1 glass", "drop.fill", .cyan) }
                .buttonStyle(.plain)
        case .fast:
            Button(intent: ToggleFastActivityIntent()) { tileLabel("Fast", "timer", HomeScreenWidgetKind.fastTimer.accent) }
                .buttonStyle(.plain)
        case .meal:
            Link(destination: WellnessDeepLink.newMeal.url) { tileLabel("Meal", "fork.knife", .green) }
        case .weight:
            Link(destination: WellnessDeepLink.weighIn.url) {
                tileLabel("Weigh in", "scalemass", HomeScreenWidgetKind.weight.accent)
            }
        }
    }

    private func tileLabel(_ title: LocalizedStringKey, _ icon: String, _ color: Color) -> some View {
        Label(title, systemImage: icon)
            .font(.caption.bold())
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, minHeight: 32)
            .background(color.opacity(0.15), in: RoundedRectangle(cornerRadius: 10))
            .foregroundStyle(color)
            .widgetAccentable()
    }
}

private extension Array {
    func chunked(_ size: Int) -> [[Element]] {
        stride(from: 0, to: count, by: Swift.max(size, 1)).map { Array(self[$0..<Swift.min($0 + size, count)]) }
    }
}

// MARK: - Lock Screen

private func fastRange(_ reading: HomeWidgetReading) -> ClosedRange<Date>? {
    guard let start = reading.date else { return nil }
    let minutes = max(reading.goal ?? 60, 1)
    return start...start.addingTimeInterval(minutes * 60)
}

/// The shared Lock Screen form (`HomeWidgetAccessoryView`, WellnessWidgetsUI) for a
/// reading, with the WidgetKit-only touches: accent in tinted mode, hidden values on a
/// locked phone when the user asks iOS to. A running fast stays live (`.timer`), and a
/// placed widget's own states (off, Pro, no data yet) are drawn here.
/// The subtle line under numbers the app hasn't refreshed for 6 hours.
struct StaleHint: View {
    var body: some View {
        Label("Open the app to update", systemImage: "arrow.clockwise")
            .font(.caption2)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }
}

/// VoiceOver on the Lock Screen reads one phrase — "1,200 מתוך 2,670 קלוריות", the next
/// workout and its time, a fast's start and goal (`HomeScreenWidgetKind.spokenLabel`).
/// Readings with nothing to phrase keep the shared view's own label.
struct LockScreenSpeech: ViewModifier {
    @Environment(\.locale) private var locale
    let entry: HomeKindEntry

    func body(content: Content) -> some View {
        if let reading = entry.content.reading, let label = entry.kind.spokenLabel(reading, locale: locale) {
            content.accessibilityElement(children: .ignore).accessibilityLabel(Text(label))
        } else {
            content
        }
    }
}

@MainActor
private func sharedAccessory(_ entry: HomeKindEntry, _ style: HomeWidgetAccessoryStyle) -> AnyView? {
    // The shared form ticks a running fast live too.
    guard let reading = entry.content.reading else { return nil }
    return AnyView(HomeWidgetAccessoryView(kind: entry.kind.homeCard, reading: reading, style: style)
        .widgetAccentable()
        .privacySensitive())
}

struct HomeKindCircular: View {
    let entry: HomeKindEntry

    var body: some View {
        if let shared = sharedAccessory(entry, .circular) {
            shared
        } else if let reading = entry.content.reading, let range = fastRange(reading) {
            ProgressView(timerInterval: range, countsDown: false) {
                Image(systemName: entry.kind.icon)
            }
            .progressViewStyle(.circular)
            .widgetAccentable()
        } else {
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: stateIcon(entry.content) ?? entry.kind.icon).widgetAccentable()
            }
        }
    }
}

struct HomeKindRectangular: View {
    let entry: HomeKindEntry

    var body: some View {
        if let shared = sharedAccessory(entry, .rectangular) {
            shared
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Label {
                    Text(entry.kind.galleryName)
                } icon: {
                    Image(systemName: entry.kind.icon)
                }
                .font(.caption.weight(.semibold))
                .lineLimit(1).minimumScaleFactor(0.7)
                .widgetAccentable()
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch entry.content {
        case .reading(let reading):
            if let range = fastRange(reading) {
                Text(range.lowerBound, style: .timer)
                    .font(.system(.title3, design: .rounded).bold())
                    .monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.7)
                ProgressView(timerInterval: range, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                    .widgetAccentable()
            }
        case .locked:
            Text("Part of Pro").font(.caption).lineLimit(1).minimumScaleFactor(0.7)
        case .hidden:
            Text("Turned off in What to show").font(.caption).lineLimit(2).minimumScaleFactor(0.7)
        case .quickLog, .nutrition, .noSnapshot:
            Text("Open the app to get started").font(.caption).lineLimit(2).minimumScaleFactor(0.7)
        }
    }
}

struct HomeKindInline: View {
    let entry: HomeKindEntry

    var body: some View {
        if let reading = entry.content.reading, entry.kind == .nextWorkout, reading.empty == nil,
           let text = reading.text, let date = reading.date {
            // Inline is one short line beside the date: time first, the name cut short.
            Label {
                Text("\(date.formatted(date: .omitted, time: .shortened)) \(text.prefix(14))")
            } icon: { Image(systemName: entry.kind.icon) }
        } else if let shared = sharedAccessory(entry, .inline) {
            shared
        } else if let reading = entry.content.reading, let start = reading.date, reading.isRunningFast {
            Label { Text(start, style: .timer) } icon: { Image(systemName: entry.kind.icon) }
        } else {
            Label { Text(entry.kind.galleryName) } icon: { Image(systemName: stateIcon(entry.content) ?? entry.kind.icon) }
        }
    }
}

private func stateIcon(_ content: HomeScreenWidgetContent) -> String? {
    switch content {
    case .locked: "lock.fill"
    case .hidden: "eye.slash"
    default: nil
    }
}

// MARK: - Sample content (gallery placeholder and previews)

extension HomeScreenWidgetContent {
    /// What a kind looks like in the gallery before the app has written a snapshot.
    static func previewContent(_ kind: HomeScreenWidgetKind) -> HomeScreenWidgetContent {
        kind.content(snapshot: .sample, family: .small, at: WidgetSnapshot.sampleNow,
                     unlocked: Set(ProFeature.allCases.map(\.rawValue)), subscriptionEnabled: false,
                     flagOn: { _ in true })
    }
}

extension WidgetSnapshot {
    static let sampleNow = Date(timeIntervalSinceReferenceDate: 820_000_000) // fixed, for stable previews

    static var sample: WidgetSnapshot {
        let now = sampleNow
        return WidgetSnapshot(
            todayKcal: 1_240, kcalGoal: 2_100, todayProtein: 82, proteinGoal: 140,
            todayCarbs: 130, todayFat: 45, workoutStreak: 5, lastWorkoutDate: now,
            updatedAt: now, waterGlasses: 5, waterGoal: 8,
            steps: 6_842, lastNightMinutes: 450, lastNightEndedAt: now.addingTimeInterval(-5 * 3600), sleepGoalHours: 8,
            weightKg: 74.2, weightRecordedAt: now,
            weightTrend: (0..<8).map { WidgetWeightPoint(date: now.addingTimeInterval(Double($0 - 7) * 4 * 86_400),
                                                         kg: 75.6 - Double($0) * 0.2) },
            nextWorkouts: [WidgetEvent(id: "sample|2026-12-14", title: String(localized: "Upper body"), type: "workout",
                                       scheduledAt: now.addingTimeInterval(3 * 3600))],
            todayWorkoutsDone: 1, todayWorkoutsPlanned: 2,
            fasting: WidgetFasting(active: .init(startedAt: now.addingTimeInterval(-9 * 3600), targetMinutes: 16 * 60),
                                   nextTargetMinutes: 16 * 60),
            healthConnected: true, activeEnergyKcal: 420, heartRate: 64,
            todayEventsDone: 3, todayEventsTotal: 5,
            insight: String(localized: "You sleep longer on days you train."))
    }
}

// MARK: - Previews (every family; flags ignored)

private func previewEntry(_ kind: HomeScreenWidgetKind) -> HomeKindEntry {
    HomeKindEntry(date: WidgetSnapshot.sampleNow, kind: kind, content: .previewContent(kind))
}

#Preview("Calories · small", as: .systemSmall) {
    HomeKindSettingsWidget<CaloriesKind, HomeGoalWidgetSettings>(allFamilies: true)
} timeline: { previewEntry(.calories) }

#Preview("Water · medium", as: .systemMedium) {
    HomeKindSettingsWidget<WaterKind, HomeGoalWidgetSettings>(allFamilies: true)
} timeline: { previewEntry(.water) }

#Preview("Weight trend · large", as: .systemLarge) {
    HomeKindWidget<WeightTrendKind>(allFamilies: true)
} timeline: { previewEntry(.weightTrend) }

#Preview("Fasting · medium", as: .systemMedium) {
    HomeKindWidget<FastTimerKind>(allFamilies: true)
} timeline: { previewEntry(.fastTimer) }

#Preview("Calories & macros · medium", as: .systemMedium) {
    HomeKindWidget<NutritionKind>(allFamilies: true)
} timeline: { previewEntry(.nutrition) }

#Preview("Calories & macros · large", as: .systemLarge) {
    HomeKindWidget<NutritionKind>(allFamilies: true)
} timeline: { previewEntry(.nutrition) }

#Preview("Quick log · medium", as: .systemMedium) {
    HomeKindWidget<QuickLogKind>(allFamilies: true)
} timeline: { previewEntry(.quickLog) }

#Preview("Protein · circular", as: .accessoryCircular) {
    HomeKindSettingsWidget<ProteinKind, HomeGoalWidgetSettings>(allFamilies: true)
} timeline: { previewEntry(.protein) }

#Preview("Next workout · rectangular", as: .accessoryRectangular) {
    HomeKindWidget<NextWorkoutKind>(allFamilies: true)
} timeline: { previewEntry(.nextWorkout) }

#Preview("Streak · inline", as: .accessoryInline) {
    HomeKindWidget<StreakKind>(allFamilies: true)
} timeline: { previewEntry(.streak) }

// MARK: - Text size cap

/// WidgetKit can't grow a widget, so text past the size its layouts fit is cut off.
/// Every widget caps Dynamic Type here: xxxLarge, the largest size at which every Home
/// widget, in Hebrew, fits small / medium / large on an iPhone SE and the Lock Screen's
/// circular and rectangular forms (`HomeWidgetOverflowTests`, which mirrors this value).
/// At accessibility sizes the text stays at xxxLarge; the in-app widgets grow instead.
enum WidgetTypeCap {
    static let largest = DynamicTypeSize.xxxLarge
}

extension View {
    func widgetTypeCap() -> some View { dynamicTypeSize(...WidgetTypeCap.largest) }
}
