import SwiftUI
import Charts
import WellnessModels
import WellnessDomain
import WellnessStores
import WellnessServices

public struct AnalyticsScreen: View {
    @Environment(AnalyticsFeatureStore.self) private var analyticsStore
    @Environment(MealFeatureStore.self) private var mealStore
    @Environment(WorkoutFeatureStore.self) private var workoutStore
    @Environment(SleepFeatureStore.self) private var sleepStore
    @Environment(ProfileFeatureStore.self) private var profileStore
    @Environment(\.proFeatures) private var proFeatures
    /// Only the sections of shown areas (L14); insights stay, limited to them.
    @Environment(\.areaChoices) private var areas
    /// Optional: previews and tests host the screen without a router.
    @Environment(AppRouter.self) private var router: AppRouter?
    @State private var allTimeLoaded = false
    @State private var selectedRange: AnalyticsRange = .week
    @State private var showWeightSheet = false

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Picker(String(localized: "range", bundle: .module), selection: $selectedRange) {
                    Text("analyticsRangeWeek", bundle: .module).tag(AnalyticsRange.week)
                    Text("analyticsRangeMonth", bundle: .module).tag(AnalyticsRange.month)
                    Text("analyticsRangeSixMonths", bundle: .module).tag(AnalyticsRange.sixMonths)
                    Text("analyticsRangeYear", bundle: .module).tag(AnalyticsRange.year)
                }
                .pickerStyle(.segmented)
                .padding()

                LazyVStack(spacing: 16) {
                    InsightsSection(insights: analyticsStore.insights, readiness: analyticsStore.insightReadiness,
                                    isOnAnalytics: true)
                    // Pro (I-7): the monthly report.
                    if proFeatures.deepInsights {
                        MonthlyReportEntry()
                    }
                    if areas.meals {
                        NutritionChartSection(meals: analyticsStore.meals, range: selectedRange, targetKcal: targetKcal)
                    }
                    if areas.workouts {
                        TrainingChartSection(sessions: analyticsStore.sessions, range: selectedRange)
                        StrengthProgressSection(allSessions: analyticsStore.allSessions, period: period)
                    }
                    if areas.bodyWeight {
                        BodyWeightChartSection(
                            entries: analyticsStore.bodyWeightEntries,
                            goal: WeightGoalDirection(goal: profileStore.profile?.goal ?? "maintenance")
                        ) {
                            showWeightSheet = true
                        }
                        // Pro (F5): body measurements and progress photos, with weight.
                        if proFeatures.measurements {
                            BodyMeasurementsChartSection()
                        } else if proFeatures.isLocked(.measurements) {
                            ProLockedEntry(feature: .measurements) {
                                Label(String(localized: "measurementsTitle", bundle: .module), systemImage: "ruler")
                            }
                            .padding()
                            .frame(maxWidth: .infinity)
                            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 16))
                        }
                    }
                    if areas.sleep {
                        SleepChartSection(entries: analyticsStore.sleepEntries, range: selectedRange,
                                          goalHours: Preferences().sleepGoalHours)
                    }
                }
                .padding(.horizontal)
            }
        }
        .navigationTitle(Text("analyticsTitle", bundle: .module))
        // Share the week as a picture (L12).
        .toolbar {
            ToolbarItem(placement: .primaryAction) { ShareWeekButton() }
        }
        // `.task(id:)` cancels the previous load when the range changes, and the
        // store publishes all four series together, so a quick Year -> Week can't
        // leave year data under "Week" (UI-6).
        .task(id: selectedRange) { await loadRange() }
        .onDisappear { allTimeLoaded = false }
        .task(id: areas) {
            await workoutStore.loadExercises()
            await loadInsights()
        }
        // The widget's "Weigh in" button (§25 H6).
        .onChange(of: router?.weighInRequested ?? false, initial: true) { _, requested in
            guard requested else { return }
            router?.weighInRequested = false
            if areas.bodyWeight { showWeightSheet = true }
        }
        .sheet(isPresented: $showWeightSheet) {
            BodyWeightSheet { Task { await loadRange() } }
        }
        .alert(Text("somethingWentWrong", bundle: .module),
               isPresented: Binding(get: { analyticsStore.didFail },
                                    set: { if !$0 { analyticsStore.didFail = false } })) {
            Button { } label: { Text("ok", bundle: .module) }
        } message: {
            Text("loadFailed", bundle: .module)
        }
    }

    /// The range is whole calendar days ending today: "week" is the last 7 days
    /// including today, not now-7d..now (which spanned 8 calendar days: UI-7).
    private var period: DateInterval {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        let end = cal.date(byAdding: .day, value: 1, to: today) ?? today
        let start = cal.date(byAdding: .day, value: -selectedRange.days, to: end) ?? today
        return DateInterval(start: start, end: end)
    }

    /// All-time history is read once per visit, not on every range switch (PERF-2).
    private func loadRange() async {
        let p = period
        await analyticsStore.load(range: p.start...p.end, includeAllTime: !allTimeLoaded)
        allTimeLoaded = true
    }

    private func loadInsights() async {
        await refreshInsights(analytics: analyticsStore, profile: profileStore.profile, workouts: workoutStore,
                              includeDeep: proFeatures.deepInsights)
    }

    /// Daily calorie target (the user's override if set), drawn as the goal line.
    private var targetKcal: Double? {
        profileStore.profile.map { Preferences().effectiveTargets(for: $0).kcal }
    }
}

// MARK: - Bucketing (UI-7: Year used to draw 365 bars)

extension AnalyticsBucket {
    var calendarComponent: Calendar.Component {
        switch self {
        case .day: .day
        case .week: .weekOfYear
        case .month: .month
        }
    }

    func start(of date: Date, calendar cal: Calendar = .current) -> Date {
        switch self {
        case .day: cal.startOfDay(for: date)
        case .week: cal.dateInterval(of: .weekOfYear, for: date)?.start ?? cal.startOfDay(for: date)
        case .month: cal.dateInterval(of: .month, for: date)?.start ?? cal.startOfDay(for: date)
        }
    }
}

/// Collapses per-day values into one point per bucket (mean or sum).
func bucketedPoints(_ days: [Date: Double], bucket: AnalyticsBucket, mean: Bool) -> [ChartDataPoint] {
    var sums: [Date: (total: Double, days: Int)] = [:]
    for (day, value) in days {
        let key = bucket.start(of: day)
        let cur = sums[key] ?? (0, 0)
        sums[key] = (cur.total + value, cur.days + 1)
    }
    return sums.map { ChartDataPoint(date: $0.key, value: mean ? $0.value.total / Double($0.value.days) : $0.value.total) }
        .sorted { $0.date < $1.date }
}

func chartSummary(_ points: Int, _ average: String) -> String {
    String(format: String(localized: "a11yChartSummary", bundle: .module), points, average)
}

// MARK: - Nutrition

struct NutritionChartSection: View {
    @Environment(\.wellnessTheme) private var theme
    let meals: [Meal]
    let range: AnalyticsRange
    var targetKcal: Double?

    var body: some View {
        ChartCard(title: "nutrition", icon: "fork.knife") {
            let data = chartData
            if data.isEmpty {
                emptyChart
            } else {
                Chart(data) { item in
                    BarMark(
                        x: .value(String(localized: "date", bundle: .module), item.date,
                                  unit: range.bucket.calendarComponent),
                        y: .value(String(localized: "calories", bundle: .module), item.value)
                    )
                    .foregroundStyle(theme.nutrition.gradient)
                    if let targetKcal, targetKcal > 0 {
                        RuleMark(y: .value(String(localized: "analyticsTarget", bundle: .module), targetKcal))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                            .foregroundStyle(.secondary)
                            .annotation(position: .top, alignment: .leading) {
                                Text("analyticsTarget", bundle: .module).font(.caption2).foregroundStyle(.secondary)
                            }
                    }
                }
                .chartYAxisLabel(String(localized: "kcal", bundle: .module))
                .frame(height: 180)
                .accessibilityLabel(Text("nutrition", bundle: .module))
                .accessibilityValue(chartSummary(
                    data.count, "\(FoodNutritionMath.roundedInt(macroTotals.avgKcal)) \(String(localized: "kcal", bundle: .module))"))
            }

            let totals = macroTotals
            HStack(spacing: 16) {
                MacroStat(label: "analyticsAvgKcal", value: "\(FoodNutritionMath.roundedInt(totals.avgKcal))", color: theme.nutrition)
                MacroStat(label: "analyticsAvgProtein", value: gramsValue(totals.avgProtein.rounded()), color: theme.protein)
                MacroStat(label: "analyticsAvgCarbs", value: gramsValue(totals.avgCarbs.rounded()), color: theme.carbs)
                MacroStat(label: "analyticsAvgFat", value: gramsValue(totals.avgFat.rounded()), color: theme.fat)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 4)
        }
    }

    private var dailyCalories: [Date: Double] {
        let cal = Calendar.current
        var byDay: [Date: Double] = [:]
        for meal in meals {
            let day = cal.startOfDay(for: MealFeatureStore.date(from: meal.date))
            byDay[day, default: 0] += meal.totalKcal
        }
        return byDay
    }

    private var chartData: [ChartDataPoint] {
        bucketedPoints(dailyCalories, bucket: range.bucket, mean: true)
    }

    /// Averages are per day since the first logged day in the range (a new user
    /// with two logged days isn't averaged over a whole year, but days with no
    /// meals after that still count as zero).
    private var macroTotals: (avgKcal: Double, avgProtein: Double, avgCarbs: Double, avgFat: Double) {
        guard let first = meals.map(\.date).min() else { return (0, 0, 0, 0) }
        let cal = Calendar.current
        let start = cal.startOfDay(for: MealFeatureStore.date(from: first))
        let last = meals.map(\.date).max().map { cal.startOfDay(for: MealFeatureStore.date(from: $0)) } ?? start
        let days = max(1, Double((cal.dateComponents([.day], from: start, to: last).day ?? 0) + 1))
        return (
            meals.reduce(0) { $0 + $1.totalKcal } / days,
            meals.reduce(0) { $0 + $1.totalProtein } / days,
            meals.reduce(0) { $0 + $1.totalCarbs } / days,
            meals.reduce(0) { $0 + $1.totalFat } / days
        )
    }

    private var emptyChart: some View {
        Text("noMealData", bundle: .module)
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(height: 100)
            .frame(maxWidth: .infinity)
    }
}

// MARK: - Training

struct TrainingChartSection: View {
    @Environment(\.wellnessTheme) private var theme
    let sessions: [WorkoutSession]
    let range: AnalyticsRange

    private var completed: [WorkoutSession] { sessions.filter(\.isCompleted) }

    var body: some View {
        ChartCard(title: "training", icon: "dumbbell") {
            let data = chartData
            if data.isEmpty {
                Text("noWorkoutData", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(height: 100)
                    .frame(maxWidth: .infinity)
            } else {
                Chart(data) { item in
                    BarMark(
                        x: .value(String(localized: "date", bundle: .module), item.date,
                                  unit: range.bucket.calendarComponent),
                        y: .value(String(localized: "sets", bundle: .module), item.value)
                    )
                    .foregroundStyle(theme.workout.gradient)
                }
                .chartYAxisLabel(String(localized: "sets", bundle: .module))
                .frame(height: 180)
                .accessibilityLabel(Text("training", bundle: .module))
                .accessibilityValue(chartSummary(
                    data.count, "\(Int(data.map(\.value).reduce(0, +)))"))
            }

            HStack(spacing: 16) {
                MacroStat(label: "analyticsSessions", value: "\(completed.count)", color: theme.workout)
                // Completed sessions only: an abandoned one isn't training done.
                MacroStat(label: "analyticsTotalSets", value: "\(completed.flatMap(\.sets).count)", color: theme.workout.opacity(0.7))
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 4)
        }
    }

    private var chartData: [ChartDataPoint] {
        let cal = Calendar.current
        var byDay: [Date: Double] = [:]
        for session in completed {
            byDay[cal.startOfDay(for: session.startedAt), default: 0] += Double(session.sets.count)
        }
        return bucketedPoints(byDay, bucket: range.bucket, mean: false)
    }
}

// MARK: - Sleep

struct SleepChartSection: View {
    @Environment(\.wellnessTheme) private var theme
    let entries: [SleepEntry]
    let range: AnalyticsRange
    var goalHours: Double?

    var body: some View {
        ChartCard(title: "sleep", icon: "moon.zzz") {
            let data = chartData
            if data.isEmpty {
                Text("noSleepData", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(height: 100)
                    .frame(maxWidth: .infinity)
            } else {
                Chart(data) { item in
                    BarMark(
                        x: .value(String(localized: "date", bundle: .module), item.date,
                                  unit: range.bucket.calendarComponent),
                        y: .value(String(localized: "hours", bundle: .module), item.value)
                    )
                    .foregroundStyle(item.quality >= 4 ? theme.sleep : item.quality >= 3 ? theme.sleep.opacity(0.6) : Color.red.opacity(0.7))
                    if let goalHours, goalHours > 0 {
                        RuleMark(y: .value(String(localized: "analyticsGoal", bundle: .module), goalHours))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                            .foregroundStyle(.secondary)
                            .annotation(position: .top, alignment: .leading) {
                                Text("analyticsGoal", bundle: .module).font(.caption2).foregroundStyle(.secondary)
                            }
                    }
                }
                .chartYAxisLabel(String(localized: "hours", bundle: .module))
                .frame(height: 180)
                .accessibilityLabel(Text("sleep", bundle: .module))
                .accessibilityValue(chartSummary(data.count, String(format: "%.1f", averageHours ?? 0)))
            }

            let avgQ = entries.filter { $0.endedAt != nil }.compactMap(\.quality)
            HStack(spacing: 16) {
                MacroStat(
                    label: "analyticsAvgHours",
                    value: averageHours.map { String(format: "%.1f", $0) } ?? "—",
                    color: theme.sleep
                )
                MacroStat(
                    label: "analyticsAvgQuality",
                    value: avgQ.isEmpty ? "—" : String(format: "%.1f/5", Double(avgQ.reduce(0, +)) / Double(avgQ.count)),
                    color: theme.sleep.opacity(0.7)
                )
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 4)
        }
    }

    private var averageHours: Double? {
        let hours = entries.filter { $0.endedAt != nil }.compactMap(\.durationInHours)
        return hours.isEmpty ? nil : hours.reduce(0, +) / Double(hours.count)
    }

    /// Nights are keyed by the day they START on (bedtime), summed per day, then
    /// averaged per bucket.
    private var chartData: [SleepChartPoint] {
        let cal = Calendar.current
        var hoursByDay: [Date: Double] = [:]
        var qualityByBucket: [Date: [Int]] = [:]
        for entry in entries {
            guard let hours = entry.durationInHours else { continue }
            let day = cal.startOfDay(for: entry.startedAt)
            hoursByDay[day, default: 0] += hours
            qualityByBucket[range.bucket.start(of: day), default: []].append(entry.quality ?? 3)
        }
        return bucketedPoints(hoursByDay, bucket: range.bucket, mean: true).map { p in
            let q = qualityByBucket[p.date] ?? [3]
            return SleepChartPoint(date: p.date, value: p.value, quality: q.reduce(0, +) / q.count)
        }
    }
}

// MARK: - Body Weight

struct BodyWeightChartSection: View {
    @Environment(\.wellnessTheme) private var theme
    let entries: [BodyWeightEntry]
    let goal: WeightGoalDirection
    let onLog: () -> Void

    private var progress: BodyWeightProgress {
        BodyWeightProgress.build(entries.map { WeightPoint(date: $0.recordedAt, kg: $0.kg) })
    }

    var body: some View {
        let progress = progress
        ChartCard(title: "analyticsBodyWeight", icon: "scalemass") {
            if progress.latest == nil {
                Text("noWeightData", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(height: 100)
                    .frame(maxWidth: .infinity)
            } else {
                let dateLabel = String(localized: "date", bundle: .module)
                let kgLabel = String(localized: "kg", bundle: .module)
                // Weigh-ins are faint dots; the smoothed trend is the line people read.
                Chart {
                    ForEach(entries, id: \.id) { entry in
                        PointMark(x: .value(dateLabel, entry.recordedAt), y: .value(kgLabel, entry.kg))
                            .foregroundStyle(theme.weight.opacity(0.35))
                            .symbolSize(24)
                    }
                    ForEach(progress.trend, id: \.date) { point in
                        LineMark(x: .value(dateLabel, point.date),
                                 y: .value(String(localized: "analyticsTrend", bundle: .module), point.kg))
                            .foregroundStyle(theme.weight)
                            .interpolationMethod(.monotone)
                    }
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .chartYAxisLabel(kgLabel)
                .frame(height: 180)
                .accessibilityLabel(Text("analyticsBodyWeight", bundle: .module))
                .accessibilityValue(chartSummary(
                    entries.count,
                    progress.latest.map { String(format: "%.1f", $0.kg) } ?? "—"))

                HStack(spacing: 16) {
                    MacroStat(label: "analyticsLatest",
                              value: progress.latest.map { kgText($0.kg) } ?? "—",
                              color: theme.weight)
                    MacroStat(label: "analyticsChange",
                              value: progress.changeKg.map { signedKgText($0) } ?? "—",
                              color: changeColor(progress.changeKg))
                    MacroStat(label: "analyticsPerWeek",
                              value: progress.weeklyRateKg.map { signedKgText($0) } ?? "—",
                              color: changeColor(progress.weeklyRateKg))
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 4)
            }

            Button(action: onLog) {
                Label(String(localized: "analyticsLogWeight", bundle: .module), systemImage: "plus.circle")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
    }

    /// Green when the change moves toward the goal; otherwise neutral, never red —
    /// a scale reading isn't a failure.
    private func changeColor(_ change: Double?) -> Color {
        guard let change else { return .secondary }
        return goal.isOnTrack(changeKg: change) ? .green : .secondary
    }
}

func kgText(_ kg: Double) -> String {
    "\(formatWeight(kg)) \(String(localized: "kg", bundle: .module))"
}

func signedKgText(_ kg: Double) -> String {
    let rounded = (kg * 10).rounded() / 10
    let sign = rounded > 0 ? "+" : (rounded < 0 ? "−" : "")
    return "\(sign)\(formatWeight(abs(rounded))) \(String(localized: "kg", bundle: .module))"
}

// MARK: - Shared Components

struct ChartDataPoint: Identifiable {
    let id = UUID()
    let date: Date
    let value: Double
}

struct SleepChartPoint: Identifiable {
    let id = UUID()
    let date: Date
    let value: Double
    let quality: Int
}

struct ChartCard<Content: View>: View {
    @Environment(\.wellnessTheme) private var theme
    let title: LocalizedStringKey
    let icon: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .foregroundStyle(.secondary)
                Text(title, bundle: .module)
                    .font(.headline)
            }
            .frame(maxWidth: .infinity)
            content
        }
        .padding()
        .background(theme.surface(or: .regularMaterial), in: RoundedRectangle(cornerRadius: 16))
    }
}

struct MacroStat: View {
    let label: LocalizedStringKey
    let value: String
    let color: Color

    var body: some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.subheadline.bold())
                .foregroundStyle(color)
            Text(label, bundle: .module)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

struct StatRow: View {
    let label: LocalizedStringKey
    let value: String

    var body: some View {
        HStack {
            Text(label, bundle: .module)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
        }
    }
}
