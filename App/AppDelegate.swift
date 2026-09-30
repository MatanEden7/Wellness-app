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
        scheduler.registerCategories(language: Preferences().contentLanguage)
        clearLegacyNotificationsOnce()
        // A BGTaskScheduler handler has to be registered before launch finishes (PROD-5).
        BackgroundRefresh.shared.register()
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
        let eventId = payload.eventId
        let templateId = payload.templateId
        let title = payload.title
        let type = payload.type

        switch response.actionIdentifier {
        case "meal_approve":
            await MainActor.run {
                NotificationActionHandler.shared.mealApprove(eventId: eventId, templateId: templateId, title: title)
            }
        case "meal_remove":
            await MainActor.run { NotificationActionHandler.shared.mealRemove(eventId: eventId) }
        case "meal_snooze", "workout_snooze", "sleep_snooze":
            // A real delayed request that keeps the category and userInfo, so
            // the reminder comes back with its actions (NTF-5).
            let minutes = type == .sleep ? 30 : 10
            let prefs = prefsStore.load()
            do {
                try await scheduler.scheduleSnooze(
                    eventId: eventId, eventType: type,
                    eventTitle: title ?? "", templateId: templateId,
                    delayMinutes: minutes, soundEnabled: prefs.soundEnabled,
                    language: Preferences().contentLanguage
                )
            } catch {
                Log.notifications.error("snooze failed: \(error.localizedDescription, privacy: .public)")
            }
        case "workout_start":
            await MainActor.run {
                NotificationActionHandler.shared.workoutStart(eventId: eventId, templateId: templateId)
            }
        case "sleep_start":
            await MainActor.run { NotificationActionHandler.shared.sleepStart(eventId: eventId) }
        case "sleep_stop":
            await MainActor.run { NotificationActionHandler.shared.sleepStop() }
        case UNNotificationDefaultActionIdentifier:
            await MainActor.run { NotificationActionHandler.shared.tapped(type: type) }
        default:
            break
        }
    }
}
