import Foundation

/// A write the app's stores didn't make themselves, so their observation can't see it:
/// a widget, control or Live Activity button queued a tap, the Watch sent one, a Siri /
/// Shortcuts intent wrote to the database through its own store. The app answers each
/// with `OutsideWriteRefresh` (WellnessStores): write the taps / reload the store, then
/// rebuild the snapshot, which reloads the right widget kinds and pushes the Watch glance.
public enum OutsideWrite: String, CaseIterable, Sendable {
    /// Taps waiting in the App Group queue (`WidgetActionQueue`).
    case taps
    /// A weigh-in saved by an intent's own store.
    case bodyWeight

    /// The Darwin notification name (cross-process: the widget extension → the app).
    public var darwinName: String { "com.matan.wellnessx123.outside-write.\(rawValue)" }
}

/// Tells the running app about an `OutsideWrite`. In the app's process (Live Activity and
/// Siri intents) it calls `handler` directly; from the widget extension it posts a Darwin
/// notification the app observes while it runs (`observeDarwin`). An app that isn't
/// running picks the write up when it is next active, as before.
@MainActor
public enum OutsideWriteSignal {
    /// Set by the app once its stores exist. Nil: nobody in this process to tell.
    public static var handler: (@MainActor (OutsideWrite) async -> Void)?
    private static var observing = false

    /// In-process: runs the handler and returns once the refresh is done. True if handled.
    @discardableResult
    public static func post(_ write: OutsideWrite) async -> Bool {
        guard let handler else { return false }
        await handler(write)
        return true
    }

    /// Cross-process: for code running in the widget extension.
    public nonisolated static func postToApp(_ write: OutsideWrite) {
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(write.darwinName as CFString),
            nil, nil, true)
    }

    /// Starts listening for the extension's notifications (idempotent).
    public static func observeDarwin() {
        guard !observing else { return }
        observing = true
        for write in OutsideWrite.allCases {
            CFNotificationCenterAddObserver(
                CFNotificationCenterGetDarwinNotifyCenter(), nil,
                { _, _, name, _, _ in
                    guard let raw = name?.rawValue as String?,
                          let write = OutsideWrite.allCases.first(where: { $0.darwinName == raw }) else { return }
                    Task { @MainActor in _ = await OutsideWriteSignal.post(write) }
                },
                write.darwinName as CFString, nil, .deliverImmediately)
        }
    }
}
