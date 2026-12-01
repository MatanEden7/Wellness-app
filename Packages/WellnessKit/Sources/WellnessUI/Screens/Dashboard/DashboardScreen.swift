import SwiftUI
import WellnessDomain
import WellnessModels
import WellnessServices
import WellnessStores

private enum DashboardTimeframe: String {
    case day, week
}

public struct DashboardScreen: View {
    @Environment(\.wellnessTheme) private var theme
    @Environment(ProfileFeatureStore.self) private var profileStore
    @Environment(MealFeatureStore.self) private var mealStore
    @Environment(WorkoutFeatureStore.self) private var workoutStore
    @Environment(SleepFeatureStore.self) private var sleepStore
    @Environment(CalendarFeatureStore.self) private var calendarStore
    @Environment(AnalyticsFeatureStore.self) private var analyticsStore

    @Environment(\.scenePhase) private var scenePhase

    /// The one Day/Week mode for the whole app (GAP-6); every section reads
    /// this key rather than keeping its own.
    @AppStorage("global_timeframe_mode") private var timeframeRaw = "day"
    /// Bumped on foreground and at midnight so range data and "today" refresh
    /// instead of freezing at first appearance (UI-10).
    @State private var refreshTick = 0
    @State private var showWeightSheet = false

    @State private var rangeMeals: [Meal] = []
    @State private var rangeSessions: [WorkoutSession] = []
    @State private var rangeSleep: [SleepEntry] = []
    @State private var yesterdaySleep: [SleepEntry] = []

    private var timeframe: DashboardTimeframe {
        DashboardTimeframe(rawValue: timeframeRaw) ?? .day
    }

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Picker(String(localized: "timeframe", bundle: .module), selection: $timeframeRaw) {
                    Text("timeframeDay", bundle: .module).tag(DashboardTimeframe.day.rawValue)
                    Text("timeframeWeek", bundle: .module).tag(DashboardTimeframe.week.rawValue)
                }
                .pickerStyle(.segmented)

                if let profile = profileStore.profile {
                    calorieCard(profile: profile)
                    TargetSuggestionCard(
                        estimate: analyticsStore.energyEstimate,
                        currentTarget: Preferences().effectiveTargets(for: profile).kcal
                    ) { refreshTick += 1 }
                    .id(refreshTick)
                }

                todayEventsCard

                HStack(spacing: 12) {
                    quickStatCard(
                        value: workoutCountText,
                        subtitle: String(localized: "sessions", bundle: .module),
                        icon: "dumbbell",
                        color: theme.workout
                    )
                    quickStatCard(
                        value: sleepAvgText,
                        subtitle: timeframe == .week
                            ? String(localized: "avgHours", bundle: .module)
                            : String(localized: "yesterdaySleep", bundle: .module),
                        icon: "moon.zzz",
                        color: theme.sleep
                    )
                    // Body weight's home (FR-C): it used to be a toolbar icon on Sleep.
                    Button { showWeightSheet = true } label: {
                        quickStatCard(
                            value: analyticsStore.latestWeight.map { formatWeight($0.kg) } ?? "—",
                            subtitle: analyticsStore.latestWeight == nil
                                ? String(localized: "analyticsLogWeight", bundle: .module)
                                : String(localized: "kg", bundle: .module),
                            icon: "scalemass",
                            color: theme.weight
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("analyticsLogWeight", bundle: .module))
                }

                InsightsSection(insights: analyticsStore.insights)

                if workoutStore.activeSession != nil {
                    activeWorkoutBanner
                }

                if sleepStore.activeSleep != nil {
                    activeSleepBanner
                }
            }
            .padding()
        }
        .sheet(isPresented: $showWeightSheet) {
            BodyWeightSheet { refreshTick += 1 }
        }
        .task(id: "\(timeframeRaw)-\(refreshTick)") {
            await loadRangeData()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { refreshTick += 1 }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            refreshTick += 1
        }
    }

    private func loadRangeData() async {
        let cal = Calendar.wellnessGregorian
        let todayStart = cal.startOfDay(for: Date())
        // Not `+ 86400`: a DST day is 23 or 25 hours (UI-8).
        let end = cal.date(byAdding: .day, value: 1, to: todayStart)!
        let start: Date
        if timeframe == .week {
            start = cal.date(byAdding: .day, value: -6, to: todayStart)!
        } else {
            start = todayStart
        }
        rangeMeals = await mealStore.mealsInRange(start: start, end: end)
        rangeSessions = await workoutStore.sessionsInRange(start: start, end: end)
        rangeSleep = await sleepStore.entriesInRange(start: start, end: end)
        if timeframe == .day {
            let yesterdayStart = cal.date(byAdding: .day, value: -1, to: todayStart)!
            yesterdaySleep = await sleepStore.entriesInRange(start: yesterdayStart, end: todayStart)
        }
        await refreshInsights(analytics: analyticsStore, profile: profileStore.profile, workouts: workoutStore)
    }

    // MARK: - Nutrition Card

    @ViewBuilder
    private func calorieCard(profile: UserProfile) -> some View {
        let isWeek = timeframe == .week
        let days = 7.0
        // Same rule as the Meals tab: the sum of the rounded meal rows (UI-9), so
        // the two screens show the same day total.
        let shown = DisplayedMacros(meals: rangeMeals)
        let kcal = Double(shown.kcal)
        let protein = Double(shown.protein)
        let carbs = Double(shown.carbs)
        let fat = Double(shown.fat)
        // Derived from the profile unless the user set an override (GAP-2).
        let targets = Preferences().effectiveTargets(for: profile)
        let kcalTarget = isWeek ? targets.kcal * days : targets.kcal
        let proteinTarget = isWeek ? targets.protein * days : targets.protein
        let carbsTarget = isWeek ? targets.carbs * days : targets.carbs
        let fatTarget = isWeek ? targets.fat * days : targets.fat

        VStack(spacing: 14) {
            Text(isWeek ? "weeklyNutrition" : "todaysNutrition", bundle: .module)
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)

            VStack(spacing: 6) {
                // consumed / target, the same order as the macro rows (UI-10).
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(Int(kcal))")
                        .font(.title.bold())
                    Text("/")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("\(Int(kcalTarget))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("kcal", bundle: .module)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if isWeek {
                        Text("(\(Int(kcal / days)) \(String(localized: "dailyAvg", bundle: .module)))")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }

                Capsule()
                    .fill(Color.green.opacity(0.2))
                    .frame(height: 10)
                    .overlay(alignment: .leading) {
                        GeometryReader { geo in
                            Capsule()
                                .fill(Color.green)
                                .frame(width: kcalTarget > 0 ? geo.size.width * min(kcal / kcalTarget, 1.0) : 0)
                        }
                    }
            }

            VStack(spacing: 10) {
                macroRow(String(localized: "protein", bundle: .module), current: protein, target: proteinTarget, color: theme.protein)
                macroRow(String(localized: "carbs", bundle: .module), current: carbs, target: carbsTarget, color: theme.carbs)
                macroRow(String(localized: "fat", bundle: .module), current: fat, target: fatTarget, color: theme.fat)
            }
        }
        .padding()
        .background(theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func macroRow(_ label: String, current: Double, target: Double, color: Color) -> some View {
        VStack(spacing: 4) {
            HStack {
                HStack(spacing: 5) {
                    Circle().fill(color).frame(width: 8, height: 8)
                    Text(label)
                }
                Spacer()
                HStack(spacing: 0) {
                    Text("\(Int(current))/\(Int(target))")
                    Text(String(localized: "grams", bundle: .module))
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            Capsule()
                .fill(color.opacity(0.2))
                .frame(height: 6)
                .overlay(alignment: .leading) {
                    GeometryReader { geo in
                        Capsule()
                            .fill(color)
                            .frame(width: target > 0 ? geo.size.width * min(current / target, 1.0) : 0)
                    }
                }
        }
    }

    // MARK: - Events Card

    private var todayEventsCard: some View {
        let events = calendarStore.eventsForDate(Date())
        let planned = events.filter { $0.status == .planned }.count
        let done = events.filter { $0.status == .completed }.count

        return VStack(alignment: .leading, spacing: 4) {
            Text("todaysSchedule", bundle: .module)
                .font(.headline)
            HStack {
                Label(String(localized: "doneCount \(done)", bundle: .module), systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                Label(String(localized: "plannedCount \(planned)", bundle: .module), systemImage: "circle")
                    .foregroundStyle(.secondary)
            }
            .font(.subheadline)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Quick Stats

    private var workoutCountText: String {
        "\(rangeSessions.filter { $0.endedAt != nil }.count)"
    }

    private var sleepAvgText: String {
        if timeframe == .week {
            let completed = rangeSleep.filter { $0.endedAt != nil }
            guard !completed.isEmpty else { return "--" }
            let total = completed.compactMap(\.durationInHours).reduce(0, +)
            return String(format: "%.1f", total / Double(completed.count))
        }
        let completed = yesterdaySleep.filter { $0.endedAt != nil }
        guard !completed.isEmpty else { return "--" }
        let total = completed.compactMap(\.durationInHours).reduce(0, +)
        return String(format: "%.1f", total)
    }

    private func quickStatCard(value: String, subtitle: String, icon: String, color: Color) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(color)
            Text(value)
                .font(.title2.bold())
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Banners

    private var activeWorkoutBanner: some View {
        NavigationLink(value: AppRoute.workoutSession(id: workoutStore.activeSession!.id)) {
            HStack {
                Image(systemName: "timer")
                    .foregroundStyle(.green)
                Text("workoutInProgress", bundle: .module)
                    .font(.subheadline.bold())
                Spacer()
                Text("resume", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding()
            .background(.green.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    private var activeSleepBanner: some View {
        HStack {
            Image(systemName: "moon.zzz.fill")
                .foregroundStyle(theme.sleep)
            Text("sleepTrackingActive", bundle: .module)
                .font(.subheadline.bold())
            Spacer()
            Text("sleepSince \(sleepStore.activeSleep!.startedAt.formatted(date: .omitted, time: .shortened))", bundle: .module)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding()
        .background(theme.sleep.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}
