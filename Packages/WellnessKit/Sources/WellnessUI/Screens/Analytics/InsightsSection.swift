import SwiftUI
import WellnessModels
import WellnessDomain
import WellnessStores
import WellnessServices

/// Up to three short observations about the last four weeks (`RecentInsights`).
/// A new user with too little data sees a "getting to know you" line instead
/// (I-3); otherwise draws nothing when there is nothing worth saying.
struct InsightsSection: View {
    @Environment(\.wellnessTheme) private var theme
    @Environment(WorkoutFeatureStore.self) private var workoutStore
    @Environment(AnalyticsFeatureStore.self) private var analyticsStore
    @Environment(ProfileFeatureStore.self) private var profileStore
    @Environment(AppRouter.self) private var router
    @Environment(\.proFeatures) private var proFeatures
    let insights: [Insight]
    var readiness: InsightReadiness? = nil
    /// On the Analytics screen an insight that points at Analytics has nowhere to go.
    var isOnAnalytics = false

    var body: some View {
        if insights.isEmpty, let readiness, readiness.isLearning {
            ChartCard(title: "analyticsInsights", icon: "lightbulb") {
                Text(insightLearningText(readiness))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else if !insights.isEmpty {
            ChartCard(title: "analyticsInsights", icon: "lightbulb") {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(insights, id: \.self) { insight in
                        tappableRow(insight)
                            .contextMenu {
                                Button {
                                    dismiss(insight)
                                } label: {
                                    Label(String(localized: "insightNotRelevant", bundle: .module),
                                          systemImage: "hand.thumbsdown")
                                }
                            }
                            .accessibilityAction(named: Text("insightNotRelevant", bundle: .module)) {
                                dismiss(insight)
                            }
                    }
                }
            }
        }
    }

    private func row(_ insight: Insight) -> some View {
        Label {
            Text(insightText(insight, exerciseName: exerciseName(insight.subjectId)))
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: icon(insight.tone))
                .foregroundStyle(color(insight.tone))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    /// The row as a button to the place the insight can be acted on (I-2).
    @ViewBuilder
    private func tappableRow(_ insight: Insight) -> some View {
        let destination = InsightDestination(insight.kind)
        if isOnAnalytics && destination.isAnalytics {
            row(insight)
        } else {
            Button {
                router.open(destination)
            } label: {
                HStack(spacing: 8) {
                    row(insight)
                    Image(systemName: "chevron.forward")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
            }
            .buttonStyle(.plain)
            .accessibilityHint(Text("insightOpenHint", bundle: .module))
        }
    }

    /// "Not relevant": hidden for a week (I-5), and the next insight moves up.
    private func dismiss(_ insight: Insight) {
        let dismissals = InsightDismissalStore().dismiss(insight, now: .now)
        analyticsStore.hideInsight(insight)
        Task {
            await refreshInsights(analytics: analyticsStore, profile: profileStore.profile,
                                  workouts: workoutStore, dismissals: dismissals,
                                  includeDeep: proFeatures.deepInsights)
        }
    }

    private func exerciseName(_ id: String?) -> String? {
        id.flatMap { workoutStore.exercise(byId: $0)?.name }
    }

    private func icon(_ tone: InsightTone) -> String {
        switch tone {
        case .positive: "checkmark.circle.fill"
        case .neutral:  "info.circle.fill"
        case .warning:  "exclamationmark.circle.fill"
        }
    }

    private func color(_ tone: InsightTone) -> Color {
        switch tone {
        case .positive: .green
        case .neutral:  .secondary
        case .warning:  theme.accent
        }
    }
}

/// Recomputes the insights from the profile's effective targets. Shared by the
/// Dashboard and Analytics so both show the same three.
@MainActor
func refreshInsights(
    analytics: AnalyticsFeatureStore, profile: UserProfile?, workouts: WorkoutFeatureStore,
    dismissals: InsightDismissals? = nil, includeDeep: Bool = false
) async {
    guard let profile else { return }
    if workouts.allExercises.isEmpty { await workouts.loadExercises() }
    await analytics.loadInsights(
        exercises: workouts.allExercises,
        targets: insightTargets(profile),
        profile: profile,
        dismissals: dismissals ?? InsightDismissalStore().load(),
        includeDeep: includeDeep,
        // Only insights about the areas the user shows (L14).
        areas: AreaChoices.effective(stored: Preferences().areaChoices))
}

/// The goals insights are judged against: the profile's effective targets.
@MainActor
func insightTargets(_ profile: UserProfile) -> GoalTargets {
    let prefs = Preferences()
    let targets = prefs.effectiveTargets(for: profile)
    return GoalTargets(
        calorieGoal: targets.kcal, proteinGoal: targets.protein,
        trainingDaysPerWeek: profile.trainingDaysPerWeek,
        sleepGoalHours: prefs.sleepGoalHours, profileGoal: profile.goal)
}

/// "Getting to know you" (I-3): the days left while the rules still lack their
/// minimum data, then a line that promises no timing.
func insightLearningText(_ readiness: InsightReadiness) -> String {
    readiness.remainingDays > 0
        ? String(localized: "\(readiness.remainingDays) more days to first insight", bundle: .module)
        : String(localized: "insightLearningOngoing", bundle: .module)
}

/// The sentence for one insight. `exerciseName` resolves `subjectId` for the
/// exercise-based kinds; a deleted exercise falls back to the generic label.
func insightText(_ insight: Insight, exerciseName: String?) -> String {
    func value(_ key: InsightValue) -> Double { insight.value(key) }
    func int(_ key: InsightValue) -> String { Int(value(key).rounded()).formatted() }
    func fmt(_ key: LocalizationValue, _ args: CVarArg...) -> String {
        String(format: String(localized: key, bundle: .module), arguments: args)
    }
    let kcal = String(localized: "kcal", bundle: .module)
    let kg = String(localized: "kg", bundle: .module)
    let exercise = exerciseName ?? String(localized: "analyticsExercise", bundle: .module)

    switch insight.kind {
    case .plateau:
        return fmt("insightPlateau", exercise, "\(formatWeight(value(.weight))) \(kg)", int(.sessions))
    case .personalBest:
        return fmt("insightPersonalBest", exercise, "\(formatWeight(value(.e1rm))) \(kg)")
    case .proteinShortfall:
        return fmt("insightProteinShortfall", gramsValue(value(.actual).rounded()), gramsValue(value(.goal).rounded()))
    case .calorieDrift:
        let key: LocalizationValue = value(.direction) >= 0 ? "insightCalorieDriftHigh" : "insightCalorieDriftLow"
        return fmt(key, "\(int(.actual)) \(kcal)", "\(int(.goal)) \(kcal)")
    case .volumeDrop:
        return fmt("insightVolumeDrop", value(.drop).formatted(.percent.precision(.fractionLength(0))))
    case .sleepDebt:
        let hours = "\(formatWeight(value(.goal))) \(String(localized: "hoursShort", bundle: .module))"
        return fmt("insightSleepDebt", int(.nights), hours)
    case .consistencyWin:
        return fmt("insightConsistencyWin", int(.days))
    case .neglectedMuscle:
        return fmt("insightNeglectedMuscle", int(.sets), muscleLabel(insight.subjectId ?? ""))
    case .sleepPerformance:
        let hours = "\(formatWeight(value(.hours))) \(String(localized: "hoursShort", bundle: .module))"
        return fmt("insightSleepPerformance", hours, percent(value(.lift)))
    case .proteinStrength:
        if insight.subjectId == "short" {
            return fmt("insightProteinStrengthShort", gramsValue(value(.actual).rounded()),
                       gramsValue(value(.goal).rounded()), int(.weeks))
        }
        return fmt("insightProteinStrengthMet", percent(value(.share)), percent(value(.change)), int(.weeks))
    case .consistencyWeight:
        return fmt("insightConsistencyWeight", int(.days), "\(formatWeight(value(.rate))) \(kg)")
    case .bestTrainingTime:
        return fmt("insightBestTrainingTime", trainingSlotLabel(insight.subjectId), percent(value(.lift)))
    case .bestTrainingDay:
        return fmt("insightBestTrainingDay", weekdayName(Int(value(.weekday))), percent(value(.lift)))
    }
}

private func percent(_ share: Double) -> String {
    share.formatted(.percent.precision(.fractionLength(0)))
}

/// "in the morning" / "in the afternoon" / "in the evening" for `TrainingTimeSlot`.
func trainingSlotLabel(_ raw: String?) -> String {
    switch raw.flatMap(TrainingTimeSlot.init(rawValue:)) {
    case .morning: String(localized: "trainingSlotMorning", bundle: .module)
    case .afternoon: String(localized: "trainingSlotAfternoon", bundle: .module)
    case .evening, nil: String(localized: "trainingSlotEvening", bundle: .module)
    }
}

/// The weekday's full name (1 = Sunday … 7 = Saturday) in the app's language.
func weekdayName(_ weekday: Int) -> String {
    var calendar = Calendar.wellnessGregorian
    calendar.locale = Bundle.module.preferredLocalizations.first.map(Locale.init(identifier:)) ?? .current
    let names = calendar.weekdaySymbols
    return names[min(max(weekday, 1), 7) - 1]
}

private typealias LocalizationValue = String.LocalizationValue

/// The top insight in words — or the "getting to know you" line — for the iOS widgets'
/// snapshot (§25): the widget extension can't load this catalog, so the app words it.
@MainActor
public func widgetTopInsight(analytics: AnalyticsFeatureStore, workouts: WorkoutFeatureStore) -> String? {
    if let top = analytics.insights.first {
        return insightText(top, exerciseName: top.subjectId.flatMap { workouts.exercise(byId: $0)?.name })
    }
    if let readiness = analytics.insightReadiness, readiness.isLearning {
        return insightLearningText(readiness)
    }
    return nil
}
