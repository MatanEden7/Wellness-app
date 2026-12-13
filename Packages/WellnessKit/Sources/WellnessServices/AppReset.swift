import Foundation

/// "Delete all my data" (FR-E): everything the app keeps outside the database goes,
/// so the next launch — and the screen right after the reset — is a fresh install's
/// onboarding. The database itself is emptied by `SwiftDataStore.deleteAllData()`;
/// pending notifications by the caller.
public enum AppReset {
    /// Kept: the pinned interface language. Clearing it would let the next launch
    /// pick the device language for a moment before `ReleaseScope` pins it again.
    public static let keptKeys: Set<String> = ["AppleLanguages"]

    /// Removes every setting the app stored in `defaults` (preferences, setup and
    /// onboarding flags, appearance, insight dismissals, quiet hours…) and the
    /// widgets' snapshot.
    public static func clearSettings(
        _ defaults: UserDefaults = .standard,
        widgetDefaults: UserDefaults? = nil
    ) {
        Preferences(defaults: defaults).removeAll()
        SetupFlags.resetSetup(defaults)
        // Anything else the app wrote. Keys of the global domain show up here too;
        // removing them from the app's domain is a no-op.
        for key in defaults.dictionaryRepresentation().keys where !keptKeys.contains(key) {
            defaults.removeObject(forKey: key)
        }
        WidgetSnapshotStore.clear(defaults: widgetDefaults)
        // Widget-button taps not yet picked up would bring old data back (§25 H6).
        WidgetActionQueue(defaults: widgetDefaults).clear()
    }
}
