import Foundation

public enum TestDefaults {
    /// A fresh, uniquely-named `UserDefaults` suite, empty on return, so a test never
    /// reads or writes the app's real preferences and never sees another test's.
    public static func make() -> UserDefaults {
        let name = "wellness.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }
}
