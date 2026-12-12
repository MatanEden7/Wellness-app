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
        QuickActions.install(on: application)
        return true
    }

    /// Routes home-screen quick actions through a scene delegate (SwiftUI's
    /// adaptor alone never receives them).
    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let config = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        config.delegateClass = QuickActionSceneDelegate.self
        return config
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
        if let link = NotificationScheduler.deepLink(in: userInfo) {
            await MainActor.run { NotificationActionHandler.shared.open(link: link) }
            return
        }
        guard let payload = NotificationScheduler.parsePayload(userInfo) else { return }
        let eventId = payload.eventId
        let templateId = payload.templateId
        let title = payload.title
        let type = payload.type

        switch response.actionIdentifier {
        case "meal_approve":
            await NotificationActionHandler.shared.mealApprove(eventId: eventId, templateId: templateId, title: title)
        case "meal_remove":
            await NotificationActionHandler.shared.mealRemove(eventId: eventId)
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
                    language: Preferences().contentLanguage,
                    quietWindow: prefs.shabbatModeEnabled ? prefs.shabbatWindow : nil
                )
            } catch {
                Log.notifications.error("snooze failed: \(error.localizedDescription, privacy: .public)")
            }
        case "workout_start":
            await MainActor.run {
                NotificationActionHandler.shared.workoutStart(eventId: eventId, templateId: templateId)
            }
        case "sleep_start":
            await NotificationActionHandler.shared.sleepStart(eventId: eventId)
        case "sleep_stop":
            await NotificationActionHandler.shared.sleepStop()
        case UNNotificationDefaultActionIdentifier:
            await MainActor.run { NotificationActionHandler.shared.tapped(type: type) }
        default:
            break
        }
    }
}


// MARK: - Home-screen quick actions

/// Long-press the app icon: New meal, Workouts, Sleep, Calendar. Each carries a
/// `wellness://` link; it is left in `PendingDeepLinkStore`, which the app opens
/// as soon as it is active (cold or warm launch alike).
enum QuickActions {
    private static let linkKey = "link"

    @MainActor
    static func install(on application: UIApplication) {
        let items: [(String.LocalizationValue, String, WellnessDeepLink)] = [
            ("quickActionNewMeal", "fork.knife", .newMeal),
            ("quickActionWorkouts", "dumbbell", .workouts),
            ("quickActionSleep", "moon.zzz", .sleep),
            ("quickActionCalendar", "calendar", .calendar),
        ]
        application.shortcutItems = items.map { title, symbol, link in
            UIApplicationShortcutItem(
                type: "wellness.\(link.url.absoluteString)",
                localizedTitle: String(localized: title),
                localizedSubtitle: nil,
                icon: UIApplicationShortcutIcon(systemImageName: symbol),
                userInfo: [linkKey: link.url.absoluteString as NSString]
            )
        }
    }

    static func handle(_ item: UIApplicationShortcutItem) -> Bool {
        guard let raw = item.userInfo?[linkKey] as? String, let url = URL(string: raw),
              let link = WellnessDeepLink(url: url) else { return false }
        PendingDeepLinkStore().set(link)
        return true
    }
}

final class QuickActionSceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        if let item = connectionOptions.shortcutItem { _ = QuickActions.handle(item) }
    }

    func windowScene(
        _ windowScene: UIWindowScene,
        performActionFor shortcutItem: UIApplicationShortcutItem,
        completionHandler: @escaping (Bool) -> Void
    ) {
        completionHandler(QuickActions.handle(shortcutItem))
    }
}
