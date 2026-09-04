import SwiftUI
import Charts
import WellnessModels
import WellnessStores

public struct AnalyticsScreen: View {
    @Environment(AnalyticsFeatureStore.self) private var analyticsStore
    @Environment(MealFeatureStore.self) private var mealStore
    @Environment(WorkoutFeatureStore.self) private var workoutStore
    @Environment(SleepFeatureStore.self) private var sleepStore
    @State private var selectedRange: AnalyticsRange = .week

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
                    NutritionChartSection(meals: analyticsStore.meals, range: selectedRange)
                    TrainingChartSection(sessions: analyticsStore.sessions, range: selectedRange)
                    SleepChartSection(entries: analyticsStore.sleepEntries, range: selectedRange)
                    BodyWeightChartSection(entries: analyticsStore.bodyWeightEntries)
                }
                .padding(.horizontal)
            }
        }
        .navigationTitle(Text("analyticsTitle", bundle: .module))
        .onChange(of: selectedRange) { _, _ in loadRange() }
        .task { loadRange() }
    }

    private func loadRange() {
        let end = Date.now
        let start = Calendar.current.date(byAdding: .day, value: -selectedRange.days, to: end) ?? end
        Task { await analyticsStore.load(range: start...end) }
    }
}

// MARK: - Nutrition

struct NutritionChartSection: View {
    let meals: [Meal]
    let range: AnalyticsRange

    var body: some View {
        ChartCard(title: "nutrition", icon: "fork.knife") {
            let data = dailyCalories
            if data.isEmpty {
                emptyChart
            } else {
                Chart(data) { item in
                    BarMark(
                        x: .value("Date", item.date, unit: .day),
                        y: .value("Calories", item.value)
                    )
                    .foregroundStyle(.orange.gradient)
                }
                .chartYAxisLabel(String(localized: "kcal", bundle: .module))
                .frame(height: 180)
            }

            let totals = macroTotals
            HStack(spacing: 16) {
                MacroStat(label: "analyticsAvgKcal", value: "\(Int(totals.avgKcal))", color: .orange)
                MacroStat(label: "analyticsAvgProtein", value: gramsValue(Int(totals.avgProtein)), color: .blue)
                MacroStat(label: "analyticsAvgCarbs", value: gramsValue(Int(totals.avgCarbs)), color: .green)
                MacroStat(label: "analyticsAvgFat", value: gramsValue(Int(totals.avgFat)), color: .yellow)
            }
            .padding(.top, 4)
        }
    }

    private var dailyCalories: [ChartDataPoint] {
        let cal = Calendar.current
        var byDay: [Date: Double] = [:]
        for meal in meals {
            let day = cal.startOfDay(for: MealFeatureStore.date(from: meal.date))
            byDay[day, default: 0] += meal.totalKcal
        }
        return byDay.map { ChartDataPoint(date: $0.key, value: $0.value) }
            .sorted { $0.date < $1.date }
    }

    private var macroTotals: (avgKcal: Double, avgProtein: Double, avgCarbs: Double, avgFat: Double) {
        guard !meals.isEmpty else { return (0, 0, 0, 0) }
        let days = max(1, Double(Set(meals.map(\.date)).count))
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
    let sessions: [WorkoutSession]
    let range: AnalyticsRange

    var body: some View {
        ChartCard(title: "training", icon: "dumbbell") {
            let data = dailyVolume
            if data.isEmpty {
                Text("noWorkoutData", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(height: 100)
                    .frame(maxWidth: .infinity)
            } else {
                Chart(data) { item in
                    BarMark(
                        x: .value("Date", item.date, unit: .day),
                        y: .value("Sets", item.value)
                    )
                    .foregroundStyle(.blue.gradient)
                }
                .chartYAxisLabel(String(localized: "sets", bundle: .module))
                .frame(height: 180)
            }

            HStack(spacing: 16) {
                MacroStat(label: "analyticsSessions", value: "\(sessions.filter(\.isCompleted).count)", color: .blue)
                MacroStat(label: "analyticsTotalSets", value: "\(sessions.flatMap(\.sets).count)", color: .cyan)
            }
            .padding(.top, 4)
        }
    }

    private var dailyVolume: [ChartDataPoint] {
        let cal = Calendar.current
        var byDay: [Date: Double] = [:]
        for session in sessions where session.isCompleted {
            let day = cal.startOfDay(for: session.startedAt)
            byDay[day, default: 0] += Double(session.sets.count)
        }
        return byDay.map { ChartDataPoint(date: $0.key, value: $0.value) }
            .sorted { $0.date < $1.date }
    }
}

// MARK: - Sleep

struct SleepChartSection: View {
    let entries: [SleepEntry]
    let range: AnalyticsRange

    var body: some View {
        ChartCard(title: "sleep", icon: "moon.zzz") {
            let data = dailySleep
            if data.isEmpty {
                Text("noSleepData", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(height: 100)
                    .frame(maxWidth: .infinity)
            } else {
                Chart(data) { item in
                    BarMark(
                        x: .value("Date", item.date, unit: .day),
                        y: .value("Hours", item.value)
                    )
                    .foregroundStyle(item.quality >= 4 ? Color.indigo : item.quality >= 3 ? Color.purple.opacity(0.7) : Color.red.opacity(0.7))
                }
                .chartYAxisLabel(String(localized: "hours", bundle: .module))
                .frame(height: 180)
            }

            let completed = entries.filter { $0.endedAt != nil }
            let avgH = completed.compactMap(\.durationInHours)
            let avgQ = completed.compactMap(\.quality)
            HStack(spacing: 16) {
                MacroStat(
                    label: "analyticsAvgHours",
                    value: avgH.isEmpty ? "—" : String(format: "%.1f", avgH.reduce(0, +) / Double(avgH.count)),
                    color: .indigo
                )
                MacroStat(
                    label: "analyticsAvgQuality",
                    value: avgQ.isEmpty ? "—" : String(format: "%.1f/5", Double(avgQ.reduce(0, +)) / Double(avgQ.count)),
                    color: .purple
                )
            }
            .padding(.top, 4)
        }
    }

    private var dailySleep: [SleepChartPoint] {
        let cal = Calendar.current
        return entries.compactMap { entry in
            guard let hours = entry.durationInHours else { return nil }
            let day = cal.startOfDay(for: entry.startedAt)
            return SleepChartPoint(date: day, value: hours, quality: entry.quality ?? 3)
        }
        .sorted { $0.date < $1.date }
    }
}

// MARK: - Body Weight

struct BodyWeightChartSection: View {
    let entries: [BodyWeightEntry]

    var body: some View {
        ChartCard(title: "analyticsBodyWeight", icon: "scalemass") {
            if entries.isEmpty {
                Text("noWeightData", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(height: 100)
                    .frame(maxWidth: .infinity)
            } else {
                Chart(entries.sorted { $0.recordedAt < $1.recordedAt }) { entry in
                    LineMark(
                        x: .value("Date", entry.recordedAt, unit: .day),
                        y: .value("kg", entry.kg)
                    )
                    .foregroundStyle(.teal)
                    PointMark(
                        x: .value("Date", entry.recordedAt, unit: .day),
                        y: .value("kg", entry.kg)
                    )
                    .foregroundStyle(.teal)
                }
                .chartYAxisLabel(String(localized: "kg", bundle: .module))
                .frame(height: 180)
            }

            if let latest = entries.sorted(by: { $0.recordedAt > $1.recordedAt }).first {
                HStack(spacing: 16) {
                    MacroStat(label: "analyticsLatest", value: String(format: "%.1f \(String(localized: "kg", bundle: .module))", latest.kg), color: .teal)
                }
                .padding(.top, 4)
            }
        }
    }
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
            content
        }
        .padding()
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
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
