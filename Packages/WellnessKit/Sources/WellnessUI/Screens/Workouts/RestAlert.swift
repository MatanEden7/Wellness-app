import Foundation
import os
import SwiftUI
import WellnessServices
#if canImport(AVFoundation)
import AVFoundation
#endif
#if canImport(UIKit)
import UIKit
#endif

/// The rest-over alert: in-app beep + haptic, honouring the rest-timer preferences
/// (`restTimerSoundEnabled`, `restTimerVolume`, `vibrationEnabled`), plus a local
/// notification when the app isn't in the foreground (GAP-8, WO-3).
@MainActor
final class RestAlert {
    private static let log = Logger(subsystem: "com.matan.wellnessx", category: "RestAlert")
    #if canImport(AVFoundation)
    private var player: AVAudioPlayer?
    #endif

    struct Settings {
        var soundEnabled: Bool
        var volume: Double
        var vibrate: Bool

        @MainActor
        static func current(
            prefs: Preferences = Preferences(),
            notif: NotificationPreferencesStore = NotificationPreferencesStore()
        ) -> Settings {
            Settings(
                soundEnabled: prefs.restTimerSoundEnabled,
                volume: prefs.restTimerVolume,
                vibrate: notif.load().vibrationEnabled
            )
        }
    }

    func fire(_ settings: Settings, notify: Bool, using scheduler: NotificationScheduler = NotificationScheduler()) {
        if settings.soundEnabled { playBeep(volume: settings.volume) }
        if settings.vibrate { haptic() }
        if notify { postNotification(soundEnabled: settings.soundEnabled, using: scheduler) }
    }

    /// Schedules the background rest-over notification for `end`, replacing any
    /// earlier one. The in-app beep still comes from `fire` when the view is live.
    func scheduleEnd(
        at end: Date, soundEnabled: Bool, using scheduler: NotificationScheduler = NotificationScheduler()
    ) {
        #if canImport(UserNotifications)
        let title = String(localized: "restOverTitle", bundle: .module)
        let body = String(localized: "restOverBody", bundle: .module)
        Task {
            do {
                try await scheduler
                    .scheduleRestEnd(at: end, title: title, body: body, soundEnabled: soundEnabled)
            } catch {
                Self.log.error("rest schedule failed: \(error.localizedDescription, privacy: .public)")
            }
        }
        #endif
    }

    func cancelEnd(using scheduler: NotificationScheduler = NotificationScheduler()) {
        #if canImport(UserNotifications)
        scheduler.cancelRestEnd()
        #endif
    }

    private func playBeep(volume: Double) {
        #if canImport(AVFoundation)
        guard let url = Bundle.module.url(forResource: "rest_timer_beep", withExtension: "wav") else {
            Self.log.error("rest_timer_beep.wav missing from bundle")
            return
        }
        do {
            let p = try AVAudioPlayer(contentsOf: url)
            p.volume = Float(min(max(volume, 0), 1))
            p.prepareToPlay()
            p.play()
            player = p
        } catch {
            Self.log.error("beep failed: \(error.localizedDescription, privacy: .public)")
        }
        #endif
    }

    private func haptic() {
        #if canImport(UIKit) && !os(watchOS)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
    }

    private func postNotification(soundEnabled: Bool, using scheduler: NotificationScheduler) {
        #if canImport(UserNotifications)
        let title = String(localized: "restOverTitle", bundle: .module)
        let body = String(localized: "restOverBody", bundle: .module)
        Task {
            do {
                try await scheduler
                    .showRestTimerNotification(title: title, body: body, soundEnabled: soundEnabled)
            } catch {
                Self.log.error("rest notification failed: \(error.localizedDescription, privacy: .public)")
            }
        }
        #endif
    }
}

// MARK: - Scheduler injection

/// The scheduler the rest alert posts through. The default is the system one; a
/// host with no app bundle (render tests, previews) supplies its own, because
/// `UNUserNotificationCenter.current()` traps there.
private struct RestNotificationSchedulerKey: EnvironmentKey {
    static let defaultValue = NotificationScheduler()
}

extension EnvironmentValues {
    var restNotificationScheduler: NotificationScheduler {
        get { self[RestNotificationSchedulerKey.self] }
        set { self[RestNotificationSchedulerKey.self] = newValue }
    }
}
