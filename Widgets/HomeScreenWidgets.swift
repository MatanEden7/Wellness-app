import AppIntents
import Charts
import SwiftUI
import WidgetKit
import WellnessModels
import WellnessServices

// Every in-app Home widget as an iOS Home Screen widget (§25), and the key metrics on
// the Lock Screen. One WidgetKit kind per Home widget, so each shows in the iOS
// widget gallery under its own name and description. What each shows comes from
// `HomeScreenWidgetKind.content` (WellnessServices, unit-tested); this file only draws.
//
// Gating: `HomeScreenWidgetGate.families` — no families (so not in the gallery) while
// `ReleaseScope.showsHomeEditor` is off; the fasting timer needs its Pro feature's flag;
// large needs Pro Custom Home. A placed widget whose feature lapses draws its
// "turned off" or "part of Pro" state instead of vanishing.

// MARK: - Kinds as types (a `Widget` needs `init()`, so one tag type per kind)

protocol HomeKindTag {
    static var kind: HomeScreenWidgetKind { get }
}

enum CaloriesKind: HomeKindTag { static var kind: HomeScreenWidgetKind { .calories } }
enum ProteinKind: HomeKindTag { static var kind: HomeScreenWidgetKind { .protein } }
enum CarbsKind: HomeKindTag { static var kind: HomeScreenWidgetKind { .carbs } }
enum FatKind: HomeKindTag { static var kind: HomeScreenWidgetKind { .fat } }
enum WaterKind: HomeKindTag { static var kind: HomeScreenWidgetKind { .water } }
enum StepsKind: HomeKindTag { static var kind: HomeScreenWidgetKind { .steps } }
enum SleepKind: HomeKindTag { static var kind: HomeScreenWidgetKind { .sleep } }
enum WeightKind: HomeKindTag { static var kind: HomeScreenWidgetKind { .weight } }
enum WeightTrendKind: HomeKindTag { static var kind: HomeScreenWidgetKind { .weightTrend } }
enum NextWorkoutKind: HomeKindTag { static var kind: HomeScreenWidgetKind { .nextWorkout } }
enum TodayWorkoutsKind: HomeKindTag { static var kind: HomeScreenWidgetKind { .todayWorkouts } }
enum StreakKind: HomeKindTag { static var kind: HomeScreenWidgetKind { .streak } }
enum LastNightKind: HomeKindTag { static var kind: HomeScreenWidgetKind { .lastNight } }
enum FastTimerKind: HomeKindTag { static var kind: HomeScreenWidgetKind { .fastTimer } }
enum QuickLogKind: HomeKindTag { static var kind: HomeScreenWidgetKind { .quickLog } }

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
    let content: HomeWidgetContent

    static func at(_ date: Date, kind: HomeScreenWidgetKind, family: HomeWidgetFamily) -> HomeKindEntry {
        let snapshot = WidgetSnapshotStore.loadResolved(at: date)
        return HomeKindEntry(
            date: date, kind: kind,
            content: kind.content(snapshot: snapshot, family: family, at: date, unlocked: WidgetProState.load()))
    }
}

struct HomeKindProvider: TimelineProvider {
    let kind: HomeScreenWidgetKind

    func placeholder(in context: Context) -> HomeKindEntry {
        HomeKindEntry(date: .now, kind: kind, content: .previewContent(kind))
    }

    func getSnapshot(in context: Context, completion: @escaping (HomeKindEntry) -> Void) {
        // The gallery shows sample numbers before the app has written any.
        let entry = HomeKindEntry.at(.now, kind: kind, family: HomeWidgetFamily(context.family))
        if context.isPreview, entry.content == .noSnapshot {
            completion(placeholder(in: context))
        } else {
            completion(entry)
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<HomeKindEntry>) -> Void) {
        let now = Date.now
        let family = HomeWidgetFamily(context.family)
        var dates = WidgetSnapshotStore.timelineDates(from: now)
        // A fast reaching its goal, or the next workout starting, changes what shows.
        if let snapshot = WidgetSnapshotStore.loadResolved(at: now) {
            if let end = snapshot.fasting?.active?.targetEnd, end > now { dates.append(end) }
            if let start = snapshot.nextWorkouts?.first?.scheduledAt, start > now {
                dates.append(start.addingTimeInterval(1))
            }
        }
        let entries = Set(dates).sorted().map { HomeKindEntry.at($0, kind: kind, family: family) }
        let nextUpdate = now.addingTimeInterval(15 * 60)
        completion(Timeline(entries: entries, policy: .after(nextUpdate)))
    }
}

// MARK: - Widget

struct HomeKindWidget<Tag: HomeKindTag>: Widget {
    /// Previews draw every family whatever the flags say.
    var allFamilies = false

    var body: some WidgetConfiguration {
        let kind = Tag.kind
        return StaticConfiguration(kind: kind.widgetKind, provider: HomeKindProvider(kind: kind)) { entry in
            HomeKindWidgetView(entry: entry)
                .widgetURL(kind.deepLink.url)
                .containerBackground(for: .widget) { HomeWidgetBackground() }
        }
        .configurationDisplayName(Text(kind.galleryName))
        .description(Text(kind.galleryDescription))
        .supportedFamilies(families(kind))
    }

    private func families(_ kind: HomeScreenWidgetKind) -> [WidgetFamily] {
        let all: [HomeWidgetFamily] = allFamilies
            ? HomeWidgetFamily.allCases.filter { !$0.isLockScreen || kind.onLockScreen }
            : HomeScreenWidgetGate.families(kind, unlocked: WidgetProState.load())
        return all.map(\.widgetFamily)
    }
}

struct HomeWidgetBackground: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryCircular, .accessoryRectangular, .accessoryInline:
            Color.clear
        default:
            Rectangle().fill(.fill.tertiary)
        }
    }
}

// MARK: - Copy and style per kind

extension HomeScreenWidgetKind {
    /// The name in the iOS widget gallery.
    var galleryName: LocalizedStringResource {
        switch self {
        case .calories: "Calories"
        case .protein: "Protein"
        case .carbs: "Carbs"
        case .fat: "Fat"
        case .water: "Water"
        case .steps: "Steps"
        case .sleep: "Sleep"
        case .weight: "Weight"
        case .weightTrend: "Weight trend"
        case .nextWorkout: "Next workout"
        case .todayWorkouts: "Today's workouts"
        case .streak: "Streak"
        case .lastNight: "Last night"
        case .fastTimer: "Fasting timer"
        case .quickLog: "Quick log"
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
        case .steps: "Today's steps from Apple Health."
        case .sleep: "How long you slept, against your goal."
        case .weight: "Your latest weigh-in."
        case .weightTrend: "Your weight over the last 30 days."
        case .nextWorkout: "Your next planned workout."
        case .todayWorkouts: "Workouts done today out of those planned."
        case .streak: "Days in a row with a workout."
        case .lastNight: "Last night's sleep at a glance."
        case .fastTimer: "Your fast as it runs, with start and stop."
        case .quickLog: "Log water, a meal, your weight or a fast in one tap."
        }
    }

    var icon: String {
        switch self {
        case .calories: "flame.fill"
        case .protein: "fish.fill"
        case .carbs: "leaf.fill"
        case .fat: "drop.halffull"
        case .water: "drop.fill"
        case .steps: "figure.walk"
        case .sleep: "moon.zzz.fill"
        case .weight: "scalemass.fill"
        case .weightTrend: "chart.line.uptrend.xyaxis"
        case .nextWorkout: "figure.strengthtraining.traditional"
        case .todayWorkouts: "dumbbell.fill"
        case .streak: "flame"
        case .lastNight: "bed.double.fill"
        case .fastTimer: "timer"
        case .quickLog: "plus.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .calories, .streak: .orange
        case .protein: .red
        case .carbs: .yellow
        case .fat: .pink
        case .water: .cyan
        case .steps: .green
        case .sleep, .lastNight: .indigo
        case .weight, .weightTrend: .purple
        case .nextWorkout, .todayWorkouts: .blue
        case .fastTimer: .teal
        case .quickLog: .accentColor
        }
    }
}

// MARK: - Numbers

/// A metric's number with its unit, localized ("1,240 kcal", "7.5 h", "3 of 8").
struct MetricText: View {
    let metric: HomeScreenWidgetMetric
    var compact = false

    var body: some View {
        switch metric.unit {
        case .kcal: Text("\(Int(metric.value.rounded())) kcal")
        case .grams: Text("\(Int(metric.value.rounded())) g")
        case .glasses:
            if let goal = metric.goal, !compact {
                Text("\(Int(metric.value)) of \(Int(goal)) glasses")
            } else {
                Text("\(Int(metric.value)) glasses")
            }
        case .steps: Text("\(Int(metric.value)) steps")
        case .hours: Text("\(metric.value.formatted(.number.precision(.fractionLength(1)))) h")
        case .kg: Text("\(metric.value.formatted(.number.precision(.fractionLength(1)))) kg")
        case .days: Text("\(Int(metric.value)) days")
        case .workouts:
            if let goal = metric.goal, !compact {
                Text("\(Int(metric.value)) of \(Int(goal)) workouts")
            } else {
                Text("\(Int(metric.value)) workouts")
            }
        }
    }
}

/// The bare number, for rings and the Lock Screen circle.
struct MetricNumber: View {
    let metric: HomeScreenWidgetMetric

    var body: some View {
        switch metric.unit {
        case .hours, .kg: Text(metric.value.formatted(.number.precision(.fractionLength(1))))
        case .steps where metric.value >= 10_000:
            Text((metric.value / 1000).formatted(.number.precision(.fractionLength(0))) + "K")
        default: Text(Int(metric.value.rounded()).formatted())
        }
    }
}

/// "320 left" / "Goal reached" under a metric with a goal.
struct MetricGoalLine: View {
    let metric: HomeScreenWidgetMetric

    var body: some View {
        if let remaining = metric.remaining, let goal = metric.goal {
            if remaining <= 0 {
                Text("Goal reached")
            } else {
                switch metric.unit {
                case .kcal: Text("\(Int(remaining.rounded())) kcal left")
                case .grams: Text("\(Int(remaining.rounded())) g left")
                case .hours: Text("Goal \(goal.formatted(.number.precision(.fractionLength(0...1)))) h")
                default: Text("Goal \(Int(goal))")
                }
            }
        }
    }
}

// MARK: - The view

struct HomeKindWidgetView: View {
    let entry: HomeKindEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryCircular: HomeKindCircular(entry: entry)
        case .accessoryRectangular: HomeKindRectangular(entry: entry)
        case .accessoryInline: HomeKindInline(entry: entry)
        default: HomeKindSystemView(entry: entry, family: HomeWidgetFamily(family))
        }
    }
}

/// Small, medium and large.
struct HomeKindSystemView: View {
    let entry: HomeKindEntry
    let family: HomeWidgetFamily
    @Environment(\.widgetRenderingMode) private var renderingMode

    private var kind: HomeScreenWidgetKind { entry.kind }

    var body: some View {
        VStack(alignment: .leading, spacing: family == .small ? 6 : 10) {
            header
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var header: some View {
        Label {
            Text(kind.galleryName)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        } icon: {
            Image(systemName: kind.icon)
                .foregroundStyle(kind.tint)
                .widgetAccentable()
        }
        .font(.caption.bold())
        .foregroundStyle(.secondary)
    }

    @ViewBuilder
    private var content: some View {
        switch entry.content {
        case .metric(let metric): metricView(metric)
        case .trend(let points, let change): trendView(points, change: change)
        case .event(let event): eventView(event)
        case .fastRunning(let active): fastRunningView(active)
        case .fastIdle(let minutes): fastIdleView(minutes)
        case .quickLog(let log): QuickLogButtons(log: log, family: family)
        case .empty: note("No data yet", icon: kind.icon)
        case .hidden: note("Turned off in What to show", icon: "eye.slash")
        case .locked: note("Part of Pro", icon: "lock.fill")
        case .noSnapshot: note("Open the app to get started", icon: "arrow.up.forward.app")
        }
    }

    // A number toward its goal: a ring in small, a bar beside the numbers otherwise.
    @ViewBuilder
    private func metricView(_ metric: HomeScreenWidgetMetric) -> some View {
        if family == .small, let progress = metric.progress {
            VStack(alignment: .leading, spacing: 4) {
                ZStack {
                    Circle().stroke(kind.tint.opacity(renderingMode == .fullColor ? 0.2 : 0.35), lineWidth: 8)
                    Circle().trim(from: 0, to: progress)
                        .stroke(kind.tint, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .widgetAccentable()
                    MetricNumber(metric: metric)
                        .font(.title3.bold())
                        .minimumScaleFactor(0.5)
                        .lineLimit(1)
                        .padding(10)
                }
                .frame(maxWidth: .infinity)
                HStack(spacing: 4) {
                    MetricGoalLine(metric: metric)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if kind == .water {
                        Button(intent: AddWaterGlassIntent()) {
                            Image(systemName: "plus.circle.fill")
                                .font(.title3)
                                .foregroundStyle(.cyan)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("Add a glass of water"))
                    }
                }
                .frame(maxWidth: .infinity)
            }
        } else {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    MetricText(metric: metric)
                        .font(family == .large ? .largeTitle.bold() : .title.bold())
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .widgetAccentable()
                    if let progress = metric.progress {
                        ProgressView(value: progress)
                            .tint(kind.tint)
                        MetricGoalLine(metric: metric)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    if family == .large { Spacer(minLength: 0) }
                }
                if kind == .water, family != .small {
                    Spacer(minLength: 0)
                    AddWaterButton()
                        .fixedSize()
                }
            }
        }
    }

    @ViewBuilder
    private func trendView(_ points: [WidgetWeightPoint], change: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let last = points.last {
                Text("\(last.kg.formatted(.number.precision(.fractionLength(1)))) kg")
                    .font(family == .small ? .title3.bold() : .title2.bold())
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .widgetAccentable()
            }
            Text("\(change.formatted(.number.precision(.fractionLength(1)).sign(strategy: .always()))) kg in 30 days")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Chart(Array(points.enumerated()), id: \.offset) { item in
                LineMark(x: .value("Date", item.element.date), y: .value("kg", item.element.kg))
                    .interpolationMethod(.monotone)
                    .foregroundStyle(kind.tint)
            }
            .chartXAxis(family == .large ? .automatic : .hidden)
            .chartYAxis(family == .small ? .hidden : .automatic)
            .chartYScale(domain: .automatic(includesZero: false))
            .widgetAccentable()
        }
    }

    private func eventView(_ event: WidgetEvent) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(event.title)
                .font(family == .small ? .headline : .title3.bold())
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .widgetAccentable()
            Text(event.scheduledAt, format: .dateTime.weekday(.abbreviated).hour().minute())
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }

    private func fastRunningView(_ active: WidgetFasting.Active) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(active.startedAt, style: .timer)
                .font(family == .small ? .title2.bold() : .largeTitle.bold())
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .widgetAccentable()
            ProgressView(timerInterval: active.startedAt...max(active.targetEnd, active.startedAt.addingTimeInterval(60)),
                         countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                .tint(kind.tint)
            Text("Goal \(active.targetMinutes / 60) h")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer(minLength: 0)
            ToggleFastButton(running: true)
        }
    }

    private func fastIdleView(_ minutes: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Not fasting")
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text("Next fast: \(minutes / 60) h")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            ToggleFastButton(running: false)
        }
    }

    private func note(_ text: LocalizedStringKey, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(.secondary)
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(3)
                .minimumScaleFactor(0.7)
        }
    }
}

// MARK: - Buttons

/// Start / stop fast (§25): queues the tap; the app writes it when next active.
struct ToggleFastIntent: AppIntent {
    static let title: LocalizedStringResource = "Start or stop the fast"
    static let isDiscoverable = false

    init() {}

    func perform() async throws -> some IntentResult {
        if WidgetIntentHandler.toggleFast(at: .now) {
            WidgetCenter.shared.reloadAllTimelines()
        }
        return .result()
    }
}

struct ToggleFastButton: View {
    let running: Bool

    var body: some View {
        Button(intent: ToggleFastIntent()) {
            Label(running ? LocalizedStringKey("Stop fast") : LocalizedStringKey("Start fast"),
                  systemImage: running ? "stop.fill" : "play.fill")
                .font(.caption.bold())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .tint(.teal)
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
            Button(intent: ToggleFastIntent()) { tileLabel("Fast", "timer", .teal) }
                .buttonStyle(.plain)
        case .meal:
            Link(destination: WellnessDeepLink.newMeal.url) { tileLabel("Meal", "fork.knife", .orange) }
        case .weight:
            Link(destination: WellnessDeepLink.weighIn.url) { tileLabel("Weigh in", "scalemass", .purple) }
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

struct HomeKindCircular: View {
    let entry: HomeKindEntry

    var body: some View {
        switch entry.content {
        case .metric(let metric):
            if let progress = metric.progress {
                Gauge(value: progress) {
                    Image(systemName: entry.kind.icon)
                } currentValueLabel: {
                    MetricNumber(metric: metric).minimumScaleFactor(0.5)
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .widgetAccentable()
            } else {
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 0) {
                        Image(systemName: entry.kind.icon).font(.caption).widgetAccentable()
                        MetricNumber(metric: metric)
                            .font(.headline)
                            .minimumScaleFactor(0.5)
                            .lineLimit(1)
                    }
                    .padding(4)
                }
            }
        case .fastRunning(let active):
            ProgressView(timerInterval: active.startedAt...max(active.targetEnd, active.startedAt.addingTimeInterval(60)),
                         countsDown: false) {
                Image(systemName: "timer")
            }
            .progressViewStyle(.circular)
            .widgetAccentable()
        case .event(let event):
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: entry.kind.icon).font(.caption).widgetAccentable()
                    Text(event.scheduledAt, format: .dateTime.hour().minute())
                        .font(.caption2.bold())
                        .minimumScaleFactor(0.5)
                        .lineLimit(1)
                }
                .padding(4)
            }
        default:
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: entry.kind.icon).widgetAccentable()
            }
        }
    }
}

struct HomeKindRectangular: View {
    let entry: HomeKindEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label {
                Text(entry.kind.galleryName)
            } icon: {
                Image(systemName: entry.kind.icon)
            }
            .font(.caption.bold())
            .lineLimit(1)
            .widgetAccentable()
            switch entry.content {
            case .metric(let metric):
                MetricText(metric: metric, compact: false)
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if let progress = metric.progress {
                    ProgressView(value: progress)
                }
            case .event(let event):
                Text(event.title).font(.headline).lineLimit(1).minimumScaleFactor(0.6)
                Text(event.scheduledAt, format: .dateTime.weekday(.abbreviated).hour().minute())
                    .font(.caption)
                    .lineLimit(1)
            case .fastRunning(let active):
                Text(active.startedAt, style: .timer)
                    .font(.headline)
                    .monospacedDigit()
                    .lineLimit(1)
                ProgressView(timerInterval: active.startedAt...max(active.targetEnd, active.startedAt.addingTimeInterval(60)),
                             countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
            case .fastIdle:
                Text("Not fasting").font(.headline).lineLimit(1)
            case .locked:
                Text("Part of Pro").font(.caption).lineLimit(1)
            case .hidden:
                Text("Turned off in What to show").font(.caption).lineLimit(2).minimumScaleFactor(0.7)
            default:
                Text("No data yet").font(.caption).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct HomeKindInline: View {
    let entry: HomeKindEntry

    var body: some View {
        switch entry.content {
        case .metric(let metric):
            Label { MetricText(metric: metric, compact: true) } icon: { Image(systemName: entry.kind.icon) }
        case .event(let event):
            Label {
                Text("\(event.title) \(event.scheduledAt.formatted(date: .omitted, time: .shortened))")
            } icon: { Image(systemName: entry.kind.icon) }
        case .fastRunning(let active):
            Label { Text(active.startedAt, style: .timer) } icon: { Image(systemName: "timer") }
        case .fastIdle:
            Label("Not fasting", systemImage: "timer")
        default:
            Label { Text(entry.kind.galleryName) } icon: { Image(systemName: entry.kind.icon) }
        }
    }
}

// MARK: - Sample content (gallery placeholder and previews)

extension HomeWidgetContent {
    /// What a kind looks like in the gallery before the app has written a snapshot.
    static func previewContent(_ kind: HomeScreenWidgetKind) -> HomeWidgetContent {
        kind.content(snapshot: .sample, family: .small, at: WidgetSnapshot.sampleNow,
                     unlocked: Set(ProFeature.allCases.map(\.rawValue)), subscriptionEnabled: false)
            .sampleFallback(kind)
    }

    private func sampleFallback(_ kind: HomeScreenWidgetKind) -> HomeWidgetContent {
        switch self {
        case .hidden, .locked, .noSnapshot:
            kind == .fastTimer ? .fastIdle(targetMinutes: 16 * 60) : self
        default: self
        }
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
            steps: 6_842, lastNightMinutes: 450, lastNightEndedAt: now, sleepGoalHours: 8,
            weightKg: 74.2, weightRecordedAt: now,
            weightTrend: (0..<8).map { WidgetWeightPoint(date: now.addingTimeInterval(Double($0 - 7) * 4 * 86_400),
                                                         kg: 75.6 - Double($0) * 0.2) },
            nextWorkouts: [WidgetEvent(id: "sample|2026-12-14", title: "Upper body", type: "workout",
                                       scheduledAt: now.addingTimeInterval(3 * 3600))],
            todayWorkoutsDone: 1, todayWorkoutsPlanned: 2,
            fasting: WidgetFasting(active: .init(startedAt: now.addingTimeInterval(-9 * 3600), targetMinutes: 16 * 60),
                                   nextTargetMinutes: 16 * 60))
    }
}

// MARK: - Previews (every family; flags ignored)

private func previewEntries(_ kind: HomeScreenWidgetKind) -> [HomeKindEntry] {
    [HomeKindEntry(date: WidgetSnapshot.sampleNow, kind: kind, content: .previewContent(kind))]
}

#Preview("Calories · small", as: .systemSmall) {
    HomeKindWidget<CaloriesKind>(allFamilies: true)
} timeline: { previewEntries(.calories)[0] }

#Preview("Water · medium", as: .systemMedium) {
    HomeKindWidget<WaterKind>(allFamilies: true)
} timeline: { previewEntries(.water)[0] }

#Preview("Weight trend · large", as: .systemLarge) {
    HomeKindWidget<WeightTrendKind>(allFamilies: true)
} timeline: { previewEntries(.weightTrend)[0] }

#Preview("Fasting · medium", as: .systemMedium) {
    HomeKindWidget<FastTimerKind>(allFamilies: true)
} timeline: { previewEntries(.fastTimer)[0] }

#Preview("Quick log · medium", as: .systemMedium) {
    HomeKindWidget<QuickLogKind>(allFamilies: true)
} timeline: { previewEntries(.quickLog)[0] }

#Preview("Protein · circular", as: .accessoryCircular) {
    HomeKindWidget<ProteinKind>(allFamilies: true)
} timeline: { previewEntries(.protein)[0] }

#Preview("Next workout · rectangular", as: .accessoryRectangular) {
    HomeKindWidget<NextWorkoutKind>(allFamilies: true)
} timeline: { previewEntries(.nextWorkout)[0] }

#Preview("Streak · inline", as: .accessoryInline) {
    HomeKindWidget<StreakKind>(allFamilies: true)
} timeline: { previewEntries(.streak)[0] }
