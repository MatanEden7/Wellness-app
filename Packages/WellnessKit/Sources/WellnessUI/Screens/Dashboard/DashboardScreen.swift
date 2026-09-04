import SwiftUI
import WellnessModels
import WellnessStores

private func deduplicatedEvents(_ events: [ScheduledEvent]) -> [ScheduledEvent] {
    var seen: [String: ScheduledEvent] = [:]
    for event in events {
        let key = "\(event.type.rawValue)|\(event.title)"
        if let existing = seen[key] {
            if event.status == .completed && existing.status != .completed {
                seen[key] = event
            }
        } else {
            seen[key] = event
        }
    }
    return Array(seen.values)
}

private enum DashboardTimeframe: String {
    case day, week
}

public struct DashboardScreen: View {
    @Environment(ProfileFeatureStore.self) private var profileStore
    @Environment(MealFeatureStore.self) private var mealStore
    @Environment(WorkoutFeatureStore.self) private var workoutStore
    @Environment(SleepFeatureStore.self) private var sleepStore
    @Environment(CalendarFeatureStore.self) private var calendarStore

    @AppStorage("global_timeframe_mode") private var timeframeRaw = "day"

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
                if let profile = profileStore.profile {
                    calorieCard(profile: profile)
                }

                todayEventsCard

                HStack(spacing: 12) {
                    quickStatCard(
                        value: workoutCountText,
                        subtitle: String(localized: "sessions", bundle: .module),
                        icon: "dumbbell",
                        color: .blue
                    )
                    quickStatCard(
                        value: sleepAvgText,
                        subtitle: timeframe == .week
                            ? String(localized: "avgHours", bundle: .module)
                            : String(localized: "yesterdaySleep", bundle: .module),
                        icon: "moon.zzz",
                        color: .purple
                    )
                }

                if workoutStore.activeSession != nil {
                    activeWorkoutBanner
                }

                if sleepStore.activeSleep != nil {
                    activeSleepBanner
                }
            }
            .padding()
        }
        .task(id: timeframeRaw) {
            await loadRangeData()
        }
    }

    private func loadRangeData() async {
        let cal = Calendar.current
        let todayStart = cal.startOfDay(for: Date())
        let end = todayStart.addingTimeInterval(86400)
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
    }

    // MARK: - Nutrition Card

    @ViewBuilder
    private func calorieCard(profile: UserProfile) -> some View {
        let isWeek = timeframe == .week
        let days = 7.0
        let kcal = rangeMeals.reduce(0) { $0 + $1.totalKcal }
        let protein = rangeMeals.reduce(0) { $0 + $1.totalProtein }
        let carbs = rangeMeals.reduce(0) { $0 + $1.totalCarbs }
        let fat = rangeMeals.reduce(0) { $0 + $1.totalFat }
        let kcalTarget = isWeek ? profile.calorieTarget * days : profile.calorieTarget
        let proteinTarget = isWeek ? profile.proteinTargetG * days : profile.proteinTargetG
        let carbsTarget = isWeek ? profile.carbsTargetG * days : profile.carbsTargetG
        let fatTarget = isWeek ? profile.fatTargetG * days : profile.fatTargetG

        VStack(spacing: 14) {
            Text(isWeek ? "weeklyNutrition" : "todaysNutrition", bundle: .module)
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)

            VStack(spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(Int(kcalTarget))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("/")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("\(Int(kcal))")
                        .font(.title.bold())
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
                macroRow(String(localized: "protein", bundle: .module), current: protein, target: proteinTarget, color: .blue)
                macroRow(String(localized: "carbs", bundle: .module), current: carbs, target: carbsTarget, color: .orange)
                macroRow(String(localized: "fat", bundle: .module), current: fat, target: fatTarget, color: .yellow)
            }
        }
        .padding()
        .background(.fill.tertiary)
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
        let events = deduplicatedEvents(calendarStore.eventsForDate(Date()))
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
        .background(.fill.tertiary)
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
        .background(.fill.tertiary)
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
                .foregroundStyle(.purple)
            Text("sleepTrackingActive", bundle: .module)
                .font(.subheadline.bold())
            Spacer()
            Text("sleepSince \(sleepStore.activeSleep!.startedAt.formatted(date: .omitted, time: .shortened))", bundle: .module)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding()
        .background(.purple.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}
