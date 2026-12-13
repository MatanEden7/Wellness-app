import Testing
import Foundation
@preconcurrency import UserNotifications
import WellnessModels
import WellnessTestSupport
@testable import WellnessServices

/// What a reminder button (pressed on the iPhone, the lock screen or the Apple
/// Watch — P2) or a tap on the body asks the app to do.
@Suite("NotificationResponseRoute")
struct NotificationResponseRouteTests {

    private func payload(_ type: EventType, templateId: String = "", title: String = "Lunch") -> [AnyHashable: Any] {
        ["eventId": "ev1", "eventType": type.rawValue, "templateId": templateId, "eventTitle": title]
    }

    private func route(_ action: String, _ info: [AnyHashable: Any]) -> NotificationResponseRoute {
        NotificationResponseRoute.resolve(actionIdentifier: action, userInfo: info)
    }

    @Test("Ate it logs the planned meal, carrying template and title")
    func mealDone() {
        #expect(route("meal_approve", payload(.meal, templateId: "t1")) == .mealDone(eventId: "ev1", templateId: "t1", title: "Lunch"))
        // Empty strings in the payload mean "none".
        #expect(route("meal_approve", payload(.meal, title: "")) == .mealDone(eventId: "ev1", templateId: nil, title: nil))
    }

    @Test("the workout's Done completes today's occurrence without a session")
    func workoutDone() {
        #expect(route("workout_done", payload(.workout)) == .markDone(eventId: "ev1"))
    }

    @Test("every Skip skips today's occurrence only", arguments: [
        ("meal_remove", EventType.meal), ("workout_skip", .workout), ("sleep_skip", .sleep),
    ])
    func skip(action: String, type: EventType) {
        #expect(route(action, payload(type)) == .skipToday(eventId: "ev1"))
    }

    @Test("snooze comes back after 10 minutes, sleep after 30, keeping the event's data", arguments: [
        ("meal_snooze", EventType.meal, 10), ("workout_snooze", .workout, 10), ("sleep_snooze", .sleep, 30),
    ])
    func snooze(action: String, type: EventType, minutes: Int) {
        #expect(route(action, payload(type, templateId: "t1")) == .snooze(
            eventId: "ev1", type: type, title: "Lunch", templateId: "t1", minutes: minutes))
    }

    @Test("start workout, start sleep and stop sleep")
    func startStop() {
        #expect(route("workout_start", payload(.workout, templateId: "t1")) == .workoutStart(eventId: "ev1", templateId: "t1"))
        #expect(route("sleep_start", payload(.sleep)) == .sleepStart(eventId: "ev1"))
        #expect(route("sleep_stop", payload(.sleep)) == .sleepStop)
    }

    @Test("a tap on the body opens the event's tab", arguments: [EventType.meal, .workout, .sleep])
    func bodyTap(type: EventType) {
        #expect(route(UNNotificationDefaultActionIdentifier, payload(type)) == .open(type))
    }

    @Test("dismissing, an unknown action or a foreign payload does nothing")
    func ignored() {
        #expect(route(UNNotificationDismissActionIdentifier, payload(.meal)) == .ignore)
        #expect(route("bogus", payload(.meal)) == .ignore)
        #expect(route("meal_approve", [:]) == .ignore)
        #expect(route("meal_approve", ["eventId": "ev1", "eventType": "nap"]) == .ignore)
        // The rest timer carries no payload.
        #expect(route(UNNotificationDefaultActionIdentifier, [:]) == .ignore)
    }

    @Test("the weekly summary opens its link on a tap, never on a dismissal")
    func weeklyLink() {
        let info: [AnyHashable: Any] = [NotificationScheduler.deepLinkKey: WellnessDeepLink.analytics.url.absoluteString]
        #expect(route(UNNotificationDefaultActionIdentifier, info) == .openLink(.analytics))
        #expect(route(UNNotificationDismissActionIdentifier, info) == .ignore)
    }

    @Test("every registered button resolves to something, never .ignore")
    func everyButtonRoutes() {
        let center = RecordingNotificationCenter()
        NotificationScheduler(center: center).registerCategories(language: .hebrew)
        for category in center.categories {
            let type: EventType = switch category.identifier {
            case NotificationScheduler.mealCategoryId: .meal
            case NotificationScheduler.workoutCategoryId: .workout
            default: .sleep
            }
            for action in category.actions {
                #expect(route(action.identifier, payload(type)) != .ignore, "\(action.identifier)")
            }
        }
    }

    @Test("the copy passed in is what the buttons say, and Skip is last and destructive in every category")
    func customCopyAndOrder() {
        let center = RecordingNotificationCenter()
        var copy = NotificationCategoryCopy.builtIn(language: .hebrew)
        copy.workoutDone = "X-done"
        NotificationScheduler(center: center).registerCategories(copy: copy)
        let actions = center.categories.flatMap(\.actions)
        #expect(actions.first { $0.identifier == "workout_done" }?.title == "X-done")
        #expect(actions.first { $0.identifier == "sleep_skip" }?.title == "דלגו הלילה")
        for category in center.categories where category.actions.contains(where: { $0.identifier.hasSuffix("_skip") || $0.identifier == "meal_remove" }) {
            #expect(category.actions.last?.options.contains(.destructive) == true, "\(category.identifier)")
        }
        #expect(center.categories.allSatisfy { $0.hiddenPreviewsBodyPlaceholder == "תזכורת בריאות" })
    }
}
