import SwiftUI
import WellnessModels
import WellnessDomain
import WellnessStores
import WellnessServices

/// The month across food, training and sleep, against the month before (I-7, Pro:
/// `ReleaseScope.proDeepInsights`). Opened from Analytics. Positive first: the
/// highlights list only good news, intake is shown as a plain figure and eating
/// less is never called progress.
struct MonthlyReportScreen: View {
    @Environment(AnalyticsFeatureStore.self) private var analyticsStore
    @Environment(WorkoutFeatureStore.self) private var workoutStore
    @Environment(ProfileFeatureStore.self) private var profileStore
    /// Only the cards, highlights and insights of shown areas (L14).
    @Environment(\.areaChoices) private var areas
    @State private var monthDate = Date.now
    @State private var report: MonthlyReport?

    private var isCurrentMonth: Bool {
        Calendar.wellnessGregorian.isDate(monthDate, equalTo: .now, toGranularity: .month)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                monthPicker
                if let report {
                    if report.current.isEmpty {
                        Text("monthlyReportNoData", bundle: .module)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 24)
                    } else {
                        highlightsCard(report)
                        if areas.workouts { trainingCard(report) }
                        if areas.meals { foodCard(report) }
                        if areas.sleep { sleepCard(report) }
                        if areas.bodyWeight { weightCard(report) }
                    }
                    deepCard(report)
                    Text("monthlyReportFooter", bundle: .module)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                } else {
                    ProgressView().padding(.vertical, 40)
                }
            }
            .padding()
        }
        .navigationTitle(Text("monthlyReportTitle", bundle: .module))
        .task(id: MonthlyReport.month(containing: monthDate).start) { await load() }
    }

    private func load() async {
        guard let profile = profileStore.profile else { return }
        if workoutStore.allExercises.isEmpty { await workoutStore.loadExercises() }
        report = await analyticsStore.monthlyReport(
            containing: monthDate, targets: insightTargets(profile), exercises: workoutStore.allExercises)
    }

    // MARK: - Month picker

    private var monthPicker: some View {
        HStack {
            Button { shiftMonth(-1) } label: {
                Image(systemName: "chevron.backward")
            }
            .accessibilityLabel(Text("monthlyReportPrevious", bundle: .module))
            Spacer()
            Text(monthDate, format: .dateTime.month(.wide).year())
                .font(.headline)
            Spacer()
            Button { shiftMonth(1) } label: {
                Image(systemName: "chevron.forward")
            }
            .disabled(isCurrentMonth)
            .accessibilityLabel(Text("monthlyReportNext", bundle: .module))
        }
        .padding(.horizontal, 8)
    }

    private func shiftMonth(_ by: Int) {
        guard let next = Calendar.wellnessGregorian.date(byAdding: .month, value: by, to: monthDate) else { return }
        report = nil
        monthDate = min(next, .now)
    }

    // MARK: - Cards

    private func highlightsCard(_ report: MonthlyReport) -> some View {
        let highlights = report.highlights.filter(areas.allows)
        return ChartCard(title: "monthlyReportHighlights", icon: "sparkles") {
            VStack(spacing: 8) {
                if highlights.isEmpty {
                    Text("monthlyReportFreshStart", bundle: .module)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(highlights.indices, id: \.self) { i in
                        Label {
                            Text(monthlyHighlightText(highlights[i]))
                        } icon: {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                        }
                    }
                }
            }
            .font(.subheadline)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
        }
    }

    private func trainingCard(_ report: MonthlyReport) -> some View {
        let now = report.current, before = report.previous
        return ChartCard(title: "monthlyReportTraining", icon: "dumbbell") {
            VStack(spacing: 12) {
                HStack {
                    CompareStat(label: "monthlyReportWorkouts", value: now.workouts.formatted(),
                                previous: before.workouts.formatted())
                    CompareStat(label: "monthlyReportTrainingTime", value: hours(now.trainingMinutes / 60),
                                previous: hours(before.trainingMinutes / 60))
                    CompareStat(label: "monthlyReportRecords", value: now.recordExerciseIds.count.formatted(),
                                previous: before.recordExerciseIds.count.formatted())
                }
                if !now.recordExerciseIds.isEmpty {
                    Text(now.recordExerciseIds.compactMap { workoutStore.exercise(byId: $0)?.name }
                        .formatted(.list(type: .and)))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private func foodCard(_ report: MonthlyReport) -> some View {
        let now = report.current, before = report.previous
        return ChartCard(title: "monthlyReportFood", icon: "fork.knife") {
            HStack {
                CompareStat(label: "monthlyReportAvgCalories", value: kcal(now.averageKcal),
                            previous: kcal(before.averageKcal))
                CompareStat(label: "monthlyReportAvgProtein", value: grams(now.averageProtein),
                            previous: grams(before.averageProtein))
                CompareStat(label: "monthlyReportCompleteDays", value: now.completeDays.formatted(),
                            previous: before.completeDays.formatted())
            }
        }
    }

    private func sleepCard(_ report: MonthlyReport) -> some View {
        let now = report.current, before = report.previous
        return ChartCard(title: "monthlyReportSleep", icon: "moon.zzz") {
            HStack {
                CompareStat(label: "monthlyReportAvgSleep", value: optionalHours(now.averageSleepHours),
                            previous: optionalHours(before.averageSleepHours))
                CompareStat(label: "monthlyReportNights", value: now.sleepNights.formatted(),
                            previous: before.sleepNights.formatted())
            }
        }
    }

    private func weightCard(_ report: MonthlyReport) -> some View {
        let now = report.current, before = report.previous
        return ChartCard(title: "monthlyReportWeight", icon: "scalemass") {
            HStack {
                CompareStat(label: "monthlyReportWeightChange", value: signedKg(now.weightChangeKg),
                            previous: signedKg(before.weightChangeKg))
            }
        }
    }

    private func deepCard(_ report: MonthlyReport) -> some View {
        ChartCard(title: "monthlyReportDeepInsights", icon: "lightbulb") {
            let insights = areas.filter(report.insights)
            VStack(spacing: 10) {
                if insights.isEmpty {
                    Text("monthlyReportNoDeepInsights", bundle: .module)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                } else {
                    ForEach(insights, id: \.self) { insight in
                        Text(insightText(insight, exerciseName: nil))
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .font(.subheadline)
        }
    }

    // MARK: - Formatting

    private func hours(_ value: Double) -> String {
        withUnit(value.formatted(.number.precision(.fractionLength(0...1))), key: "hoursShort")
    }

    private func optionalHours(_ value: Double?) -> String { value.map(hours) ?? "—" }

    private func kcal(_ value: Double?) -> String {
        value.map { withUnit(Int($0.rounded()).formatted(), key: "kcal") } ?? "—"
    }

    private func grams(_ value: Double?) -> String { value.map { gramsValue($0.rounded()) } ?? "—" }

    private func signedKg(_ value: Double?) -> String {
        guard let value else { return "—" }
        let number = value.formatted(.number.precision(.fractionLength(0...1)).sign(strategy: .always(includingZero: false)))
        return withUnit(number, key: "kg")
    }
}

/// One figure for the month, centered, with last month's under it. Read by
/// VoiceOver as one element: label, value, then last month.
private struct CompareStat: View {
    let label: LocalizedStringKey
    let value: String
    let previous: String

    var body: some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.title3.bold())
                .monospacedDigit()
            Text(label, bundle: .module)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(String(format: String(localized: "monthlyReportLastMonth", bundle: .module), previous))
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// The sentence for one monthly highlight.
func monthlyHighlightText(_ highlight: MonthlyHighlight) -> String {
    switch highlight {
    case .moreWorkouts(let n):
        return String(localized: "\(n) more workouts than last month", bundle: .module)
    case .records(let n):
        return String(localized: "\(n) new personal records this month", bundle: .module)
    case .moreCompleteDays(let n):
        return String(localized: "\(n) more fully logged days than last month", bundle: .module)
    case .moreSleep(let hours):
        let text = withUnit(hours.formatted(.number.precision(.fractionLength(0...1))), key: "hoursShort")
        return String(format: String(localized: "monthlyHighlightMoreSleep", bundle: .module), text)
    case .weightTowardGoal(let kg):
        let text = withUnit(abs(kg).formatted(.number.precision(.fractionLength(0...1))), key: "kg")
        return String(format: String(localized: "monthlyHighlightWeightTowardGoal", bundle: .module), text)
    case .weightSteady:
        return String(localized: "monthlyHighlightWeightSteady", bundle: .module)
    }
}

/// The entry to the monthly report on Analytics, shown only with the Pro flag.
struct MonthlyReportEntry: View {
    @Environment(\.wellnessTheme) private var theme

    var body: some View {
        NavigationLink {
            MonthlyReportScreen()
        } label: {
            VStack(spacing: 4) {
                Label {
                    Text("monthlyReportTitle", bundle: .module).font(.headline)
                } icon: {
                    Image(systemName: "calendar.badge.checkmark")
                }
                Text("monthlyReportEntryHint", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding()
            .background(theme.surface(or: .regularMaterial), in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }
}
