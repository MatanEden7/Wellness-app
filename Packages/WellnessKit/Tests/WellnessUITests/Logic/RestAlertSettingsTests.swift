import Foundation
import Testing
import WellnessServices
import WellnessTestSupport
@testable import WellnessUI

// `RestAlert` is the rest-over beep / haptic / notification (GAP-8, WO-3), not a view, so the
// render suite cannot host it; its `fire` and `scheduleEnd` reach the system (audio, haptics,
// `UNUserNotificationCenter`). What is testable is which channels the preferences switch on.
@Suite("Rest alert settings")
struct RestAlertSettingsTests {
    @Test @MainActor func settingsFollowTheRestTimerAndNotificationPreferences() {
        let prefs = Preferences(defaults: TestDefaults.make())
        prefs.restTimerSoundEnabled = false
        prefs.restTimerVolume = 0.3
        let notificationDefaults = NotificationPreferencesStore(defaults: TestDefaults.make())
        var notif = notificationDefaults.load()
        notif.vibrationEnabled = false
        notificationDefaults.save(notif)

        let settings = RestAlert.Settings.current(prefs: prefs, notif: notificationDefaults)

        #expect(!settings.soundEnabled)
        #expect(settings.volume == 0.3)
        #expect(!settings.vibrate)
    }

    @Test @MainActor func everyChannelIsOnByDefault() {
        let settings = RestAlert.Settings.current(
            prefs: Preferences(defaults: TestDefaults.make()),
            notif: NotificationPreferencesStore(defaults: TestDefaults.make()))

        #expect(settings.soundEnabled)
        #expect(settings.volume == 1.0)
        #expect(settings.vibrate)
    }
}
