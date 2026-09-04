import UIKit
@preconcurrency import UserNotifications
import WellnessModels
import WellnessServices
import WellnessStores

final class AppDelegate: NSObject, UIApplicationDelegate, @unchecked Sendable {
    private let scheduler = NotificationScheduler()
    private let prefsStore = NotificationPreferencesStore()

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        scheduler.registerCategories()
        clearLegacyNotificationsOnce()
        return true
    }

    private func clearLegacyNotificationsOnce() {
        let key = "did_clear_legacy_notifications_v1"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
        UserDefaults.standard.set(true, forKey: key)
    }
}

extension AppDelegate: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .badge]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let userInfo = response.notification.request.content.userInfo
        guard let payload = NotificationScheduler.parsePayload(userInfo) else { return }

        switch response.actionIdentifier {
        case "meal_approve":
            await MainActor.run {
                NotificationCenter.default.post(
                    name: .notificationMealApprove,
                    object: nil,
                    userInfo: ["eventId": payload.eventId, "templateId": payload.templateId as Any]
                )
            }
        case "meal_snooze", "workout_snooze", "sleep_snooze":
            let minutes = payload.type == .sleep ? 30 : 10
            let prefs = prefsStore.load()
            try? await scheduler.showImmediate(
                title: snoozedTitle(for: payload.type),
                body: "Snoozed for \(minutes) minutes",
                type: payload.type,
                soundEnabled: prefs.soundEnabled
            )
        case "workout_start":
            await MainActor.run {
                NotificationCenter.default.post(
                    name: .notificationWorkoutStart,
                    object: nil,
                    userInfo: ["eventId": payload.eventId, "templateId": payload.templateId as Any]
                )
            }
        case "sleep_start":
            await MainActor.run {
                NotificationCenter.default.post(
                    name: .notificationSleepStart,
                    object: nil,
                    userInfo: ["eventId": payload.eventId]
                )
            }
        case "sleep_stop":
            await MainActor.run {
                NotificationCenter.default.post(
                    name: .notificationSleepStop,
                    object: nil,
                    userInfo: ["eventId": payload.eventId]
                )
            }
        case UNNotificationDefaultActionIdentifier:
            await MainActor.run {
                NotificationCenter.default.post(
                    name: .notificationTapped,
                    object: nil,
                    userInfo: ["eventType": payload.type.rawValue, "eventId": payload.eventId]
                )
            }
        default:
            break
        }
    }

    private nonisolated func snoozedTitle(for type: EventType) -> String {
        switch type {
        case .meal: "🍽️ Meal Reminder"
        case .workout: "💪 Workout Reminder"
        case .sleep: "😴 Sleep Reminder"
        }
    }
}

extension Notification.Name {
    static let notificationMealApprove = Notification.Name("notificationMealApprove")
    static let notificationWorkoutStart = Notification.Name("notificationWorkoutStart")
    static let notificationSleepStart = Notification.Name("notificationSleepStart")
    static let notificationSleepStop = Notification.Name("notificationSleepStop")
    static let notificationTapped = Notification.Name("notificationTapped")
}
