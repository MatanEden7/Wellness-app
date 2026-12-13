import StoreKit
import SwiftUI
import WellnessDomain
import WellnessModels
import WellnessServices
import WellnessStores

private struct RatingPromptsKey: EnvironmentKey {
    static let defaultValue: RatingPromptStore? = nil
}

public extension EnvironmentValues {
    /// Where L9's rating-prompt history lives. Nil (the default: tests, previews and
    /// UI-test runs) never asks for a review.
    var ratingPrompts: RatingPromptStore? {
        get { self[RatingPromptsKey.self] }
        set { self[RatingPromptsKey.self] = newValue }
    }
}

/// Onboarding counts as still running until setup has built the plan and its reveal
/// has been seen.
@MainActor
func isStillOnboarding(_ defaults: UserDefaults = .standard) -> Bool {
    !SetupFlags.isSetupComplete(defaults) || SetupFlags.isPlanRevealPending(defaults)
}

/// L9: the 7th logged day. Checked when the shell appears and whenever the app comes
/// forward; asks Apple's sheet once the policy allows, a moment after, so it never
/// lands on top of a launch.
struct LoggedDaysRatingTrigger: ViewModifier {
    @Environment(\.ratingPrompts) private var ratingPrompts
    @Environment(\.requestReview) private var requestReview
    @Environment(\.scenePhase) private var scenePhase
    @Environment(AnalyticsFeatureStore.self) private var analytics
    @Environment(WorkoutFeatureStore.self) private var workouts

    func body(content: Content) -> some View {
        content
            .task { await check() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await check() } }
            }
    }

    private func check() async {
        guard let store = ratingPrompts,
              store.shouldRequest(.loggedDaysMilestone, isOnboarding: isStillOnboarding(),
                                  isInWorkout: workouts.activeSession != nil)
        else { return }
        let today = Date()
        let start = Calendar.current.date(byAdding: .day, value: -RatingPrompt.yearDays, to: today) ?? today
        guard let snapshot = await analytics.snapshot(
            in: DateRange(start, today.addingTimeInterval(1)), exercises: workouts.allExercises)
        else { return }
        guard let moment = RatingPrompt.loggedDaysMoment(loggedDays: snapshot.loggedDays().count) else { return }
        try? await Task.sleep(for: .seconds(2))
        guard !Task.isCancelled,
              store.claim(moment, isOnboarding: isStillOnboarding(), isInWorkout: workouts.activeSession != nil)
        else { return }
        requestReview()
    }
}
