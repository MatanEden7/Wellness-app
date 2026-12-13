#if canImport(UserNotifications)
import Foundation
import UserNotifications
import WellnessModels

/// The words on the reminder buttons (and the locked-screen placeholder). The app
/// builds it from the WellnessUI string catalog (`NotificationCategoryCopy.catalog`);
/// `builtIn` is the fallback the services layer uses on its own.
public struct NotificationCategoryCopy: Equatable, Sendable {
    public var hiddenPreview: String
    public var mealDone: String
    public var workoutStart: String
    public var workoutDone: String
    public var sleepStart: String
    public var sleepStop: String
    public var snooze10: String
    public var snooze30: String
    public var skipToday: String
    public var skipTonight: String

    public init(
        hiddenPreview: String, mealDone: String, workoutStart: String, workoutDone: String,
        sleepStart: String, sleepStop: String, snooze10: String, snooze30: String,
        skipToday: String, skipTonight: String
    ) {
        self.hiddenPreview = hiddenPreview
        self.mealDone = mealDone
        self.workoutStart = workoutStart
        self.workoutDone = workoutDone
        self.sleepStart = sleepStart
        self.sleepStop = sleepStop
        self.snooze10 = snooze10
        self.snooze30 = snooze30
        self.skipToday = skipToday
        self.skipTonight = skipTonight
    }

    public static func builtIn(language: AppLanguage) -> NotificationCategoryCopy {
        language == .hebrew
            ? NotificationCategoryCopy(
                hiddenPreview: "תזכורת בריאות", mealDone: "אכלתי", workoutStart: "התחילו אימון",
                workoutDone: "התאמנתי", sleepStart: "התחילו שינה", sleepStop: "עצרו שינה",
                snooze10: "נודניק 10 דק׳", snooze30: "נודניק 30 דק׳",
                skipToday: "דלגו היום", skipTonight: "דלגו הלילה")
            : NotificationCategoryCopy(
                hiddenPreview: "Wellness reminder", mealDone: "Ate it", workoutStart: "Start Workout",
                workoutDone: "Done", sleepStart: "Start Sleep", sleepStop: "Stop Sleep",
                snooze10: "Snooze 10m", snooze30: "Snooze 30m",
                skipToday: "Skip today", skipTonight: "Skip tonight")
    }
}

/// What a tapped reminder or reminder button asks the app to do. Resolved here,
/// as plain data, so the routing is fast-testable; `AppDelegate` only performs it.
/// Buttons pressed on the Apple Watch arrive through the same path (P2).
public enum NotificationResponseRoute: Equatable, Sendable {
    case openLink(WellnessDeepLink)
    /// Log the planned meal and complete today's occurrence.
    case mealDone(eventId: String, templateId: String?, title: String?)
    /// Mark today's occurrence completed, nothing logged (workout "I trained").
    case markDone(eventId: String)
    /// Skip today's occurrence only; the series stays.
    case skipToday(eventId: String)
    case snooze(eventId: String, type: EventType, title: String?, templateId: String?, minutes: Int)
    case workoutStart(eventId: String, templateId: String?)
    case sleepStart(eventId: String)
    case sleepStop
    /// The notification body: open the event's tab.
    case open(EventType)
    /// Dismissed, or nothing this app understands.
    case ignore

    /// Snooze length per event type: sleep reminders come back after 30 minutes,
    /// everything else after 10 (the button titles say so).
    public static func snoozeMinutes(for type: EventType) -> Int {
        type == .sleep ? 30 : 10
    }

    public static func resolve(actionIdentifier: String, userInfo: [AnyHashable: Any]) -> NotificationResponseRoute {
        if let link = NotificationScheduler.deepLink(in: userInfo) {
            // Only the body tap opens a link; a dismissal does nothing.
            return actionIdentifier == UNNotificationDefaultActionIdentifier ? .openLink(link) : .ignore
        }
        guard let payload = NotificationScheduler.parsePayload(userInfo) else { return .ignore }
        let eventId = payload.eventId
        if actionIdentifier == UNNotificationDefaultActionIdentifier { return .open(payload.type) }
        guard let action = NotificationAction(rawValue: actionIdentifier) else { return .ignore }
        switch action {
        case .mealApprove:
            return .mealDone(eventId: eventId, templateId: payload.templateId, title: payload.title)
        case .workoutDone:
            return .markDone(eventId: eventId)
        case .mealRemove, .workoutSkip, .sleepSkip:
            return .skipToday(eventId: eventId)
        case .mealSnooze, .workoutSnooze, .sleepSnooze:
            return .snooze(
                eventId: eventId, type: payload.type, title: payload.title,
                templateId: payload.templateId, minutes: snoozeMinutes(for: payload.type))
        case .workoutStart:
            return .workoutStart(eventId: eventId, templateId: payload.templateId)
        case .sleepStart:
            return .sleepStart(eventId: eventId)
        case .sleepStop:
            return .sleepStop
        case .open:
            return .open(payload.type)
        }
    }
}
#endif
