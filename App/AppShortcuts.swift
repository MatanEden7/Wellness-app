import AppIntents
import WellnessServices

/// App Shortcuts must be declared in the app target: the system reads
/// `AppShortcutsProvider` only from the app's own metadata, so a provider inside
/// the Swift package was compiled but never surfaced (0 auto-shortcuts extracted).
/// The intents themselves stay in WellnessServices.
struct WellnessShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: LogMealIntent(),
            phrases: [
                "Log a meal in \(.applicationName)",
                "תעד ארוחה ב\(.applicationName)"
            ],
            shortTitle: "Log Meal",
            systemImageName: "fork.knife"
        )
        AppShortcut(
            intent: StartWorkoutIntent(),
            phrases: [
                "Start a workout in \(.applicationName)",
                "התחל אימון ב\(.applicationName)"
            ],
            shortTitle: "Start Workout",
            systemImageName: "dumbbell"
        )
        AppShortcut(
            intent: StartSleepTimerIntent(),
            phrases: [
                "Start sleep timer in \(.applicationName)",
                "התחל מעקב שינה ב\(.applicationName)"
            ],
            shortTitle: "Start Sleep",
            systemImageName: "moon.zzz"
        )
        AppShortcut(
            intent: LogBodyWeightIntent(),
            phrases: [
                "Log my weight in \(.applicationName)",
                "תעד משקל ב\(.applicationName)"
            ],
            shortTitle: "Log Weight",
            systemImageName: "scalemass"
        )
    }
}
