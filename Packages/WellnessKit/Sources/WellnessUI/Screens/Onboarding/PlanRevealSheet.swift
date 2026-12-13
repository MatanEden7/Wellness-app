import SwiftUI
import WellnessModels
import WellnessStores
import WellnessDomain
import WellnessServices

/// What the reveal offers as the first thing to do (O-7).
enum PlanFirstAction: Equatable {
    /// A workout is planned today: start it.
    case startWorkout(ScheduledEvent)
    /// No workout today: log the first meal.
    case logFirstMeal
    /// Neither workouts nor meals tracked (L14): the sleep tab.
    case openSleep

    /// The first planned workout today, else a meal — only from areas the user
    /// tracks (L14); sleep alone opens the Sleep tab.
    static func choose(todayEvents: [ScheduledEvent], areas: AreaChoices = .allOn) -> PlanFirstAction {
        let workout = todayEvents
            .filter { $0.type == .workout && $0.status == .planned }
            .min { $0.scheduledAt < $1.scheduledAt }
        if areas.workouts, let workout { return .startWorkout(workout) }
        return areas.meals ? .logFirstMeal : .openSleep
    }
}

/// Shows the plan reveal once, after onboarding's setup has built the plan.
/// Attached to the app shell; reads `SetupFlags` so it fires for a new profile
/// only, never for existing users.
struct PlanRevealPresenter: ViewModifier {
    @Environment(CalendarFeatureStore.self) private var calendarStore
    @State private var isPresented = false

    func body(content: Content) -> some View {
        content
            .onAppear(perform: check)
            // Setup ends with `loadAll()`; the calendar filling is the signal.
            .onChange(of: calendarStore.events.count) { _, _ in check() }
            .sheet(isPresented: $isPresented, onDismiss: { SetupFlags.setPlanRevealPending(false) }) {
                PlanRevealSheet()
            }
    }

    private func check() {
        if !isPresented && SetupFlags.shouldRevealPlan() { isPresented = true }
    }
}

/// "Your plan is ready" + one first action: today's workout or the first meal.
struct PlanRevealSheet: View {
    @Environment(ProfileFeatureStore.self) private var profileStore
    @Environment(CalendarFeatureStore.self) private var calendarStore
    @Environment(WorkoutFeatureStore.self) private var workoutStore
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    /// Only the areas chosen in onboarding (L14).
    @Environment(\.areaChoices) private var areas

    private let prefs = Preferences()
    /// Captured once, so the action can't change under the user's finger.
    @State private var today = Date()
    @State private var isStarting = false

    private var action: PlanFirstAction {
        PlanFirstAction.choose(todayEvents: calendarStore.eventsForDate(today), areas: areas)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                    .padding(.top, 24)
                Text("planReadyTitle", bundle: .module)
                    .font(.title.bold())

                if let profile = profileStore.profile {
                    let targets = prefs.effectiveTargets(for: profile)
                    if areas.meals {
                        PlanDayCard(kcal: Int(targets.kcal), proteinG: Int(targets.protein))
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(RoundedRectangle(cornerRadius: 16).fill(.thinMaterial))
                    }
                    PlanWeekCard(week: OnboardingWeekPlan(
                        trainingDays: profile.trainingDaysPerWeek,
                        sessionMinutes: prefs.sessionLengthMinutes,
                        mealCount: profile.mealCountPerDay),
                        sleepHours: Int(prefs.sleepGoalHours), areas: areas)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(RoundedRectangle(cornerRadius: 16).fill(.thinMaterial))
                }

                firstAction

                Button { dismiss() } label: {
                    Text("lookAroundFirst", bundle: .module)
                }
                .buttonStyle(.borderless)
                .accessibilityIdentifier("planReveal.later")
            }
            .multilineTextAlignment(.center)
            .padding()
        }
        .presentationDetents([.large])
        .accessibilityIdentifier("planReveal")
    }

    @ViewBuilder
    private var firstAction: some View {
        switch action {
        case .startWorkout(let event):
            VStack(spacing: 10) {
                Text("todayWorkoutLine \(event.title)", bundle: .module)
                    .font(.headline)
                Button { start(event) } label: {
                    Label(String(localized: "start", bundle: .module), systemImage: "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(isStarting)
                .accessibilityIdentifier("planReveal.startWorkout")
            }
        case .logFirstMeal:
            VStack(spacing: 10) {
                Text("firstMealPrompt", bundle: .module)
                    .font(.headline)
                Button { logMeal() } label: {
                    Label(String(localized: "logFirstMeal", bundle: .module), systemImage: "fork.knife")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .accessibilityIdentifier("planReveal.logMeal")
            }
        case .openSleep:
            VStack(spacing: 10) {
                Text("planRevealSleepPrompt", bundle: .module)
                    .font(.headline)
                Button { dismiss(); router.open(.sleep) } label: {
                    Label(String(localized: "planRevealOpenSleep", bundle: .module), systemImage: "moon.zzz")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .accessibilityIdentifier("planReveal.openSleep")
            }
        }
    }

    private func start(_ event: ScheduledEvent) {
        isStarting = true
        Task {
            defer { isStarting = false }
            do {
                let session = try await workoutStore.startSession(templateId: event.templateId, sourceEventId: event.id)
                dismiss()
                router.popToRoot(tab: .workouts)
                router.select(.workouts)
                router.navigate(to: .workoutSession(id: session.id), in: .workouts)
            } catch {
                Log.setup.error("plan reveal start failed: \(error.localizedDescription, privacy: .public)")
                router.select(.workouts)
                dismiss()
            }
        }
    }

    private func logMeal() {
        dismiss()
        router.open(.newMeal)
    }
}
