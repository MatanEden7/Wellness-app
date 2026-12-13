#if canImport(UserNotifications)
import Foundation
import WellnessServices

public extension NotificationCategoryCopy {
    /// The reminder buttons' words from the string catalog (Hebrew in the
    /// Hebrew-only release). Registered on launch; iOS mirrors them to the Watch.
    static var catalog: NotificationCategoryCopy {
        NotificationCategoryCopy(
            hiddenPreview: String(localized: "notifActionHiddenPreview", bundle: .module),
            mealDone: String(localized: "notifActionMealDone", bundle: .module),
            workoutStart: String(localized: "notifActionWorkoutStart", bundle: .module),
            workoutDone: String(localized: "notifActionWorkoutDone", bundle: .module),
            sleepStart: String(localized: "notifActionSleepStart", bundle: .module),
            sleepStop: String(localized: "notifActionSleepStop", bundle: .module),
            snooze10: String(localized: "notifActionSnooze10", bundle: .module),
            snooze30: String(localized: "notifActionSnooze30", bundle: .module),
            skipToday: String(localized: "notifActionSkipToday", bundle: .module),
            skipTonight: String(localized: "notifActionSkipTonight", bundle: .module)
        )
    }
}
#endif
