import Foundation
import WellnessDomain
import WellnessModels
import WellnessServices
import WellnessStores

/// The Saturday-night weekly summary (W1). A local notification can't compute its
/// text when it fires, so the copy is rebuilt from the week's data whenever the app
/// launches, comes forward, goes to the background or refreshes in the background —
/// every log happens in the app, so the pending summary is always current.
@MainActor
public enum WeeklySummaryNotifier {

    /// Replaces the pending summary for the coming Saturday, or clears it when the
    /// summary is off, there is no profile yet or the week has almost no logs.
    @discardableResult
    public static func refresh(
        analytics: AnalyticsFeatureStore,
        profile: UserProfile?,
        workouts: WorkoutFeatureStore,
        calendar: CalendarFeatureStore
    ) async -> Bool {
        await calendar.rescheduleWeeklySummary { saturday in
            guard let profile else { return nil }
            if workouts.allExercises.isEmpty { await workouts.loadExercises() }
            let week = WeeklySummary.week(endingOn: saturday.startOfDay())
            guard let snapshot = await analytics.snapshot(in: week, exercises: workouts.allExercises)
            else { return nil }
            let prefs = Preferences()
            let targets = prefs.effectiveTargets(for: profile)
            let goals = GoalTargets(
                calorieGoal: targets.kcal, proteinGoal: targets.protein,
                trainingDaysPerWeek: profile.trainingDaysPerWeek,
                sleepGoalHours: prefs.sleepGoalHours, profileGoal: profile.goal)
            // Only the areas the user shows (L14).
            guard let full = WeeklySummary.compute(snapshot: snapshot, targets: goals, week: week),
                  let summary = AreaChoices.effective(stored: prefs.areaChoices).limit(full)
            else { return nil }
            return copy(for: summary)
        }
    }

    /// Title and body for one summary, from the string catalog in the app's language.
    /// Upbeat title only from things worth cheering (training), never from calories.
    nonisolated public static func copy(for summary: WeeklySummary) -> (title: String, body: String) {
        let title = summary.metWorkoutGoal
            ? String(localized: "weeklySummaryTitleGoalMet", bundle: .module)
            : String(localized: "weeklySummaryTitle", bundle: .module)
        var parts: [String] = []
        if summary.workouts > 0 {
            parts.append(String(localized: "weeklySummaryWorkouts \(summary.workouts)", bundle: .module))
        }
        if let kcal = summary.averageKcal {
            parts.append(String(
                localized: "weeklySummaryKcal \(kcal.formatted(.number.grouping(.automatic)))", bundle: .module))
        }
        if let change = summary.weightChangeKg {
            if abs(change) < 0.05 {
                parts.append(String(localized: "weeklySummaryWeightSteady", bundle: .module))
            } else {
                parts.append(String(localized: "weeklySummaryWeight \(signed(change))", bundle: .module))
            }
        }
        let list = parts.joined(separator: ", ")
        return (title, String(localized: "weeklySummaryBody \(list)", bundle: .module))
    }

    /// "+0.4" / "−0.3", kept left-to-right inside Hebrew text so the sign stays put.
    nonisolated static func signed(_ kg: Double) -> String {
        let number = abs(kg).formatted(.number.precision(.fractionLength(1)))
        return "\u{2066}\(kg > 0 ? "+" : "\u{2212}")\(number)\u{2069}"
    }
}
