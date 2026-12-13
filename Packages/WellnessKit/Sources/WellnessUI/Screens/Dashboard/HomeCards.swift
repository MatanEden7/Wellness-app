import Charts
import SwiftUI
import WellnessDomain
import WellnessModels
import WellnessServices
import WellnessStores

// The gallery cards of Custom Home (F6 H2, `docs/FEATURE_BRIEFS.md` §25). Each is a
// small summary card that reads an existing store; centered like every Home summary
// card (docs/UI_ALIGNMENT.md). `size` is the size it is drawn at (small = half width).

/// A card's title and icon, for the gallery, VoiceOver and the cards themselves.
enum HomeCardCopy {
    static func titleKey(_ kind: HomeCardKind) -> String {
        switch kind {
        case .nutrition: "todaysNutrition"
        case .schedule: "todaysSchedule"
        case .water: "water"
        case .fasting: "fastingTitle"
        case .quickStats: "homeCardQuickStats"
        case .health: "healthActivityTitle"
        case .insights: "homeCardInsights"
        case .workoutsStat: "homeCardWorkouts"
        case .sleepStat: "homeCardSleepAverage"
        case .weightStat: "homeCardWeight"
        case .macroRings: "homeCardMacroRings"
        case .nextWorkout: "homeCardNextWorkout"
        case .streak: "homeCardStreak"
        case .lastNightSleep: "homeCardLastNight"
        case .weightTrend: "homeCardWeightTrend"
        case .steps: "healthSteps"
        case .quickLog: "homeCardQuickLog"
        }
    }

    static func title(_ kind: HomeCardKind) -> String {
        String(localized: String.LocalizationValue(titleKey(kind)), bundle: .module)
    }

    static func icon(_ kind: HomeCardKind) -> String {
        switch kind {
        case .nutrition: "fork.knife"
        case .schedule: "calendar"
        case .water: "drop.fill"
        case .fasting: "timer"
        case .quickStats: "square.grid.3x1.below.line.grid.1x2"
        case .health: "heart.fill"
        case .insights: "lightbulb"
        case .workoutsStat: "dumbbell"
        case .sleepStat: "moon.zzz"
        case .weightStat: "scalemass"
        case .macroRings: "circle.circle"
        case .nextWorkout: "figure.strengthtraining.traditional"
        case .streak: "flame.fill"
        case .lastNightSleep: "bed.double.fill"
        case .weightTrend: "chart.line.uptrend.xyaxis"
        case .steps: "figure.walk"
        case .quickLog: "plus.circle"
        }
    }

    static func sizeKey(_ size: HomeCardSize) -> String {
        switch size {
        case .small: "homeSizeSmall"
        case .medium: "homeSizeMedium"
        case .large: "homeSizeLarge"
        }
    }
}

extension View {
    /// The look every Home card shares: full width of its slot, padded, on the surface.
    func homeCardStyle(_ theme: WellnessTheme) -> some View {
        frame(maxWidth: .infinity)
            .padding()
            .background(theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

/// Centered card title with its icon.
private struct HomeCardTitle: View {
    let kind: HomeCardKind
    var color: Color = .secondary

    var body: some View {
        Label {
            Text(HomeCardCopy.title(kind)).font(.headline).lineLimit(1).minimumScaleFactor(0.8)
        } icon: {
            Image(systemName: HomeCardCopy.icon(kind)).foregroundStyle(color)
        }
    }
}

// MARK: - Macro rings

struct MacroRingsCard: View {
    @Environment(\.wellnessTheme) private var theme
    let shown: DisplayedMacros
    let targets: EffectiveTargets
    let size: HomeCardSize

    private struct Ring: Identifiable {
        let id: String
        let label: String
        let value: Int
        let target: Double
        let color: Color
        var progress: Double { target > 0 ? min(Double(value) / target, 1) : 0 }
    }

    private var rings: [Ring] {
        [
            Ring(id: "kcal", label: String(localized: "calories", bundle: .module), value: shown.kcal,
                 target: targets.kcal, color: .green),
            Ring(id: "protein", label: String(localized: "protein", bundle: .module), value: shown.protein,
                 target: targets.protein, color: theme.protein),
            Ring(id: "carbs", label: String(localized: "carbs", bundle: .module), value: shown.carbs,
                 target: targets.carbs, color: theme.carbs),
            Ring(id: "fat", label: String(localized: "fat", bundle: .module), value: shown.fat,
                 target: targets.fat, color: theme.fat),
        ]
    }

    var body: some View {
        VStack(spacing: 10) {
            HomeCardTitle(kind: .macroRings, color: .green)
            if size == .small {
                ring(rings[0], diameter: 64, showsValue: true)
            } else {
                HStack(spacing: 8) {
                    ForEach(rings) { ring($0, diameter: size == .large ? 64 : 44, showsValue: size == .large) }
                }
            }
        }
        .homeCardStyle(theme)
    }

    private func ring(_ r: Ring, diameter: CGFloat, showsValue: Bool) -> some View {
        VStack(spacing: 4) {
            ZStack {
                Circle().stroke(r.color.opacity(0.2), lineWidth: 6)
                Circle().trim(from: 0, to: r.progress)
                    .stroke(r.color, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(r.progress, format: .percent.precision(.fractionLength(0)))
                    .font(.caption2.monospacedDigit())
            }
            .frame(width: diameter, height: diameter)
            Text(r.label).font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
            if showsValue {
                Text("homeValueOfTarget \(r.value) \(Int(r.target.rounded()))", bundle: .module)
                    .font(.caption2.monospacedDigit())
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Next workout

struct NextWorkoutCard: View {
    @Environment(\.wellnessTheme) private var theme
    @Environment(CalendarFeatureStore.self) private var calendarStore
    let size: HomeCardSize

    /// The next planned workout in the coming week, from the calendar.
    private var next: WidgetEvent? {
        let cal = Calendar.wellnessGregorian
        let now = Date()
        var upcoming: [LocalDate: [ScheduledEvent]] = [:]
        for offset in 0..<8 {
            guard let day = cal.date(byAdding: .day, value: offset, to: cal.startOfDay(for: now)) else { continue }
            let workouts = calendarStore.eventsForDate(day).filter { $0.type == .workout }
            if !workouts.isEmpty { upcoming[LocalDate(day, calendar: cal)] = workouts }
        }
        return WidgetSnapshotBuilder.nextEvents(upcoming, now: now, calendar: cal).first
    }

    var body: some View {
        VStack(spacing: 6) {
            HomeCardTitle(kind: .nextWorkout, color: theme.workout)
            if let next {
                Text(next.title)
                    .font(size == .small ? .subheadline.bold() : .title3.bold())
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                Text(next.scheduledAt, format: .dateTime.weekday(.wide).hour().minute())
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("homeNoWorkoutPlanned", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .homeCardStyle(theme)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Streak

struct StreakCard: View {
    @Environment(\.wellnessTheme) private var theme
    @Environment(WorkoutFeatureStore.self) private var workoutStore
    let size: HomeCardSize
    @State private var streak = 0

    var body: some View {
        VStack(spacing: 4) {
            HomeCardTitle(kind: .streak, color: .orange)
            Text("homeStreakDays \(streak)", bundle: .module)
                .font(.title2.bold().monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text("homeStreakInARow", bundle: .module)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .homeCardStyle(theme)
        .accessibilityElement(children: .combine)
        .task {
            let cal = Calendar.wellnessGregorian
            let now = Date()
            let todayStart = cal.startOfDay(for: now)
            guard let start = cal.date(byAdding: .day, value: -120, to: todayStart),
                  let end = cal.date(byAdding: .day, value: 1, to: todayStart) else { return }
            let sessions = await workoutStore.sessionsInRange(start: start, end: end)
            streak = WidgetSnapshotBuilder.workoutStreak(
                sessions: sessions, today: LocalDate(now, calendar: cal), calendar: cal)
        }
    }
}

// MARK: - Last night's sleep

struct LastNightSleepCard: View {
    @Environment(\.wellnessTheme) private var theme
    @Environment(SleepFeatureStore.self) private var sleepStore
    let size: HomeCardSize
    @State private var hours: Double?

    var body: some View {
        VStack(spacing: 4) {
            HomeCardTitle(kind: .lastNightSleep, color: theme.sleep)
            Text(hours.map { String(format: "%.1f", $0) } ?? "—")
                .font(.title.bold().monospacedDigit())
            Text("homeSleepOfGoal \(String(format: "%.1f", Preferences().sleepGoalHours))", bundle: .module)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .homeCardStyle(theme)
        .accessibilityElement(children: .combine)
        .task {
            // The latest finished night that ended in the last 36 hours.
            let now = Date()
            let nights = await sleepStore.entriesInRange(start: now.addingTimeInterval(-48 * 3600), end: now)
            hours = nights.filter { ($0.endedAt ?? .distantPast) >= now.addingTimeInterval(-36 * 3600) }
                .max { ($0.endedAt ?? .distantPast) < ($1.endedAt ?? .distantPast) }?
                .durationInHours
        }
    }
}

// MARK: - Weight trend

struct WeightTrendCard: View {
    @Environment(\.wellnessTheme) private var theme
    @Environment(BodyWeightFeatureStore.self) private var weightStore: BodyWeightFeatureStore?
    let size: HomeCardSize
    var onLogWeight: () -> Void = {}

    /// The last 30 days of weigh-ins, oldest first.
    private var points: [BodyWeightEntry] {
        let cutoff = Date().addingTimeInterval(-30 * 86_400)
        return (weightStore?.entries ?? []).filter { $0.recordedAt >= cutoff }.sorted { $0.recordedAt < $1.recordedAt }
    }

    private var dateLabel: String { String(localized: "date", bundle: .module) }
    private var kgLabel: String { String(localized: "kg", bundle: .module) }

    var body: some View {
        let points = self.points
        Button(action: onLogWeight) {
            VStack(spacing: 6) {
                HomeCardTitle(kind: .weightTrend, color: theme.weight)
                if points.count >= 2, let first = points.first, let last = points.last {
                    Chart(points) { entry in
                        LineMark(x: .value(dateLabel, entry.recordedAt), y: .value(kgLabel, entry.kg))
                            .interpolationMethod(.catmullRom)
                            .foregroundStyle(theme.weight)
                        if size == .large {
                            PointMark(x: .value(dateLabel, entry.recordedAt), y: .value(kgLabel, entry.kg))
                                .foregroundStyle(theme.weight)
                                .symbolSize(18)
                        }
                    }
                    .chartXAxis(size == .large ? .automatic : .hidden)
                    .chartYAxis(size == .large ? .automatic : .hidden)
                    .chartYScale(domain: .automatic(includesZero: false))
                    .frame(height: size == .large ? 140 : 44)
                    .accessibilityHidden(true)
                    HStack(spacing: 4) {
                        Text(formatWeight(last.kg)).font(.headline.monospacedDigit())
                        Text("kg", bundle: .module).font(.caption).foregroundStyle(.secondary)
                    }
                    if size != .small {
                        Text("homeWeightChange \(signedWeight(last.kg - first.kg))", bundle: .module)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text("homeNoWeighIns", bundle: .module)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            .homeCardStyle(theme)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text("analyticsLogWeight", bundle: .module))
        .task { if let weightStore, weightStore.entries.isEmpty { await weightStore.load() } }
    }

    private func signedWeight(_ delta: Double) -> String {
        (delta > 0 ? "+" : "") + formatWeight(delta)
    }
}

// MARK: - Steps

struct StepsCard: View {
    @Environment(\.wellnessTheme) private var theme
    @Environment(HealthFeatureStore.self) private var health
    let size: HomeCardSize

    var body: some View {
        VStack(spacing: 4) {
            HomeCardTitle(kind: .steps, color: .green)
            if health.isEnabled {
                Text(health.today.steps.map { $0.formatted() } ?? "—")
                    .font(.title.bold().monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text("homeStepsToday", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                NavigationLink(value: AppRoute.settingsHealth) {
                    Text("healthConnect", bundle: .module)
                        .font(.subheadline)
                        .multilineTextAlignment(.center)
                }
            }
        }
        .homeCardStyle(theme)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Quick log

/// One-tap logging: a meal, a glass of water, a weigh-in — only the ones whose area
/// or feature is on.
struct QuickLogCard: View {
    @Environment(\.wellnessTheme) private var theme
    @Environment(\.areaChoices) private var areas
    @Environment(\.laterFeatures) private var laterFeatures
    @Environment(WaterFeatureStore.self) private var waterStore: WaterFeatureStore?
    @AppStorage(Preferences.waterTrackingEnabledKey) private var waterEnabled = false
    var onLogWeight: () -> Void = {}

    var body: some View {
        VStack(spacing: 10) {
            HomeCardTitle(kind: .quickLog, color: theme.accent)
            HStack(spacing: 10) {
                if areas.meals {
                    NavigationLink(value: AppRoute.mealEdit(id: nil)) {
                        tile("homeLogMeal", "fork.knife", theme.accent)
                    }
                    .accessibilityIdentifier("home.quickLog.meal")
                }
                if laterFeatures.showsWater(enabledByUser: waterEnabled), let waterStore {
                    Button {
                        Task { await waterStore.addGlass() }
                    } label: {
                        tile("homeLogWater", "drop.fill", .cyan)
                    }
                    .disabled(!waterStore.canAdd)
                    .accessibilityIdentifier("home.quickLog.water")
                }
                if areas.bodyWeight {
                    Button(action: onLogWeight) {
                        tile("homeLogWeight", "scalemass", theme.weight)
                    }
                    .accessibilityIdentifier("home.quickLog.weight")
                }
            }
            .buttonStyle(.plain)
        }
        .homeCardStyle(theme)
    }

    private func tile(_ key: String, _ icon: String, _ color: Color) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon).font(.title3).foregroundStyle(color)
            Text(String(localized: String.LocalizationValue(key), bundle: .module))
                .font(.caption)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
        .contentShape(Rectangle())
    }
}

// MARK: - Cards that can draw nothing

/// What decides whether a card's content draws anything. Some of today's cards hide
/// themselves (no profile yet, Health with no data and no connect offer, no insight
/// and not learning); in edit mode such a card gets a placeholder line, never an
/// empty box. Cards whose area or feature is off never get here: `HomeLayout`
/// filters them out.
struct HomeCardFacts: Equatable {
    var hasProfile: Bool
    var healthHasData: Bool
    var healthConnectOffered: Bool
    var insightsShown: Bool

    func drawsNothing(_ kind: HomeCardKind) -> Bool {
        switch kind {
        case .nutrition, .macroRings: !hasProfile
        case .health: !healthHasData && !healthConnectOffered
        case .insights: !insightsShown
        default: false
        }
    }
}

/// A card with nothing to draw yet, as edit mode shows it: its title and one line.
struct EmptyHomeCardPlaceholder: View {
    @Environment(\.wellnessTheme) private var theme
    let kind: HomeCardKind

    var body: some View {
        VStack(spacing: 4) {
            HomeCardTitle(kind: kind)
            Text("homeCardNothingYet", bundle: .module)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .homeCardStyle(theme)
    }
}

// MARK: - A locked Pro card

/// A Pro card while the user has no Pro: its usual title with the Pro badge; tapping
/// opens the paywall. Never an empty box.
struct LockedHomeCard: View {
    @Environment(\.wellnessTheme) private var theme
    let kind: HomeCardKind
    let feature: ProFeature

    var body: some View {
        ProLockedEntry(feature: feature) {
            Label(HomeCardCopy.title(kind), systemImage: HomeCardCopy.icon(kind))
                .font(.headline)
        }
        .homeCardStyle(theme)
    }
}
