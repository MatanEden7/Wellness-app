import SwiftUI
import Charts
import WellnessModels
import WellnessDomain
import WellnessStores

/// "Am I getting stronger?" — one lift at a time. Defaults to the most-trained lift
/// in the period; the user can switch lift and between top-set weight and
/// estimated 1RM. Three numbers under the chart, nothing more.
struct StrengthProgressSection: View {
    @Environment(\.wellnessTheme) private var theme
    @Environment(WorkoutFeatureStore.self) private var workoutStore
    let allSessions: [WorkoutSession]
    let period: DateInterval

    enum Metric: String, CaseIterable { case topSet, oneRepMax }

    @State private var selectedId: String?
    @State private var metric: Metric = .topSet

    private var lifts: [String] { LiftProgressBuilder.trainedLifts(allSessions, in: period) }

    var body: some View {
        let lifts = lifts
        ChartCard(title: "analyticsStrength", icon: "chart.line.uptrend.xyaxis") {
            if let liftId = currentLift(in: lifts) {
                let progress = LiftProgressBuilder.build(exerciseId: liftId, allSessions: allSessions, period: period)
                controls(lifts: lifts, selected: liftId)
                chart(progress)
                stats(progress)
            } else {
                Text("noStrengthData", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(height: 100)
                    .frame(maxWidth: .infinity)
            }

            NavigationLink {
                ExerciseProgressListScreen()
            } label: {
                Label(String(localized: "analyticsAllExercises", bundle: .module), systemImage: "list.bullet")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("analytics.strength.allExercises")
        }
    }

    /// Keeps the user's pick while it's still trained in the period; otherwise the
    /// most-trained lift.
    private func currentLift(in lifts: [String]) -> String? {
        if let selectedId, lifts.contains(selectedId) { return selectedId }
        return lifts.first
    }

    // MARK: - Pieces

    @ViewBuilder
    private func controls(lifts: [String], selected: String) -> some View {
        HStack {
            Picker(selection: Binding(get: { selected }, set: { selectedId = $0 })) {
                ForEach(lifts, id: \.self) { id in
                    Text(name(id)).tag(id)
                }
            } label: {
                Text("analyticsExercise", bundle: .module)
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("analytics.strength.exercise")
            Spacer()
            Picker(selection: $metric) {
                Text("analyticsTopSetLabel", bundle: .module).tag(Metric.topSet)
                Text("analyticsOneRepMax", bundle: .module).tag(Metric.oneRepMax)
            } label: {
                Text("analyticsMetric", bundle: .module)
            }
            .pickerStyle(.segmented)
            .fixedSize()
            .accessibilityIdentifier("analytics.strength.metric")
        }
    }

    private func value(_ p: LiftPoint) -> Double { metric == .topSet ? p.topWeightKg : p.e1rm }

    @ViewBuilder
    private func chart(_ progress: LiftProgress) -> some View {
        let dateLabel = String(localized: "date", bundle: .module)
        let valueLabel = String(localized: metric == .topSet ? "analyticsTopSetLabel" : "analyticsOneRepMax", bundle: .module)
        let best = progress.bestInPeriod
        Chart(progress.points, id: \.day) { p in
            LineMark(x: .value(dateLabel, p.day), y: .value(valueLabel, value(p)))
                .foregroundStyle(theme.workout)
                .interpolationMethod(.monotone)
            PointMark(x: .value(dateLabel, p.day), y: .value(valueLabel, value(p)))
                .foregroundStyle(p.day == best?.day && progress.setsNewRecord ? Color.orange : theme.workout)
                .symbolSize(p.day == best?.day && progress.setsNewRecord ? 90 : 36)
        }
        .chartYScale(domain: .automatic(includesZero: false))
        .chartYAxisLabel(String(localized: "kg", bundle: .module))
        .frame(height: 180)
        .accessibilityLabel(Text("analyticsStrength", bundle: .module))
        .accessibilityValue(Text(verbatim: progress.latest.map { "\(formatWeight(value($0))) \(String(localized: "kg", bundle: .module))" } ?? "—"))
    }

    @ViewBuilder
    private func stats(_ progress: LiftProgress) -> some View {
        let change = metric == .topSet ? progress.weightChangeKg : progress.e1rmChange
        HStack(spacing: 16) {
            MacroStat(
                label: "analyticsLatest",
                value: progress.latest.map { "\(formatWeight($0.topWeightKg)) × \($0.reps)" } ?? "—",
                color: theme.workout
            )
            MacroStat(
                label: "analyticsChange",
                value: change.map { signedKgText($0) } ?? "—",
                color: (change ?? 0) > 0 ? .green : .secondary
            )
            MacroStat(
                label: progress.setsNewRecord ? "analyticsNewRecord" : "analyticsBest",
                value: progress.bestInPeriod.map { kgText(value($0)) } ?? "—",
                color: theme.workout
            )
        }
        .padding(.top, 4)
    }

    private func name(_ id: String) -> String {
        workoutStore.exercise(byId: id)?.name ?? String(localized: "unknownExercise", bundle: .module)
    }
}
