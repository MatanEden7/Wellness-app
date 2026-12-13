import Foundation

/// A place in the app that something outside it (a widget tap, a Siri / Shortcuts
/// intent) can open. Shared by the app, the widget extension and App Intents, so
/// the URL a widget builds is the URL the app parses (WID-4 / INT-1).
public enum WellnessDeepLink: Equatable, Sendable {
    case dashboard
    case meals
    /// The new-meal editor on the Meals tab.
    case newMeal
    case workouts
    case sleep
    case calendar
    case analytics
    /// The weigh-in sheet (Analytics → body weight), from the widget's "Weigh in"
    /// button (§25 H6).
    case weighIn

    public static let scheme = "wellness"

    /// `wellness://tab/meals`, `wellness://meals/new`, `wellness://calendar` ...
    public var url: URL {
        switch self {
        case .dashboard: URL(string: "wellness://tab/dashboard")!
        case .meals: URL(string: "wellness://tab/meals")!
        case .newMeal: URL(string: "wellness://meals/new")!
        case .workouts: URL(string: "wellness://tab/workouts")!
        case .sleep: URL(string: "wellness://tab/sleep")!
        case .calendar: URL(string: "wellness://calendar")!
        case .analytics: URL(string: "wellness://analytics")!
        case .weighIn: URL(string: "wellness://weight/new")!
        }
    }

    /// Parses an incoming URL; unknown schemes or paths yield nil (ignored).
    public init?(url: URL) {
        guard url.scheme?.lowercased() == Self.scheme, let host = url.host?.lowercased() else { return nil }
        let path = url.pathComponents.filter { $0 != "/" }.map { $0.lowercased() }
        switch (host, path.first) {
        case ("tab", "dashboard"): self = .dashboard
        case ("tab", "meals"): self = .meals
        case ("tab", "workouts"): self = .workouts
        case ("tab", "sleep"): self = .sleep
        case ("meals", "new"): self = .newMeal
        case ("calendar", nil): self = .calendar
        case ("analytics", nil): self = .analytics
        case ("weight", "new"): self = .weighIn
        default: return nil
        }
    }

    /// Stable string for persisting a pending link.
    var storageValue: String { url.absoluteString }
}

/// A link left for the app to pick up when it next becomes active. An App Intent
/// with `openAppWhenRun` runs before the UI is ready (a cold launch has no router
/// yet), so it records where to go and the app drains this on activation (INT-1).
public struct PendingDeepLinkStore: Sendable {
    private static let key = "pending_deep_link"
    private let suiteName: String?

    /// `suiteName` nil = the standard defaults; tests pass their own suite.
    public init(suiteName: String? = nil) { self.suiteName = suiteName }

    private var defaults: UserDefaults { suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard }

    public func set(_ link: WellnessDeepLink) {
        defaults.set(link.storageValue, forKey: Self.key)
    }

    /// Returns and clears the pending link, if any.
    public func take() -> WellnessDeepLink? {
        let d = defaults
        guard let raw = d.string(forKey: Self.key) else { return nil }
        d.removeObject(forKey: Self.key)
        return URL(string: raw).flatMap(WellnessDeepLink.init(url:))
    }
}

/// When the background refresh should next run.
public enum RefreshSchedule {
    /// The system decides the real time; this only sets the earliest.
    public static let minimumInterval: TimeInterval = 12 * 3600

    public static func earliestBeginDate(after now: Date) -> Date {
        now.addingTimeInterval(minimumInterval)
    }
}
