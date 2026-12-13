import Foundation
import WellnessDomain

/// Keeps `RatingPrompt.History` on the device (UserDefaults) and answers "ask now?"
/// for a moment (L9). The clock and the app version are injected for tests.
public struct RatingPromptStore: @unchecked Sendable {
    static let key = "rating_prompt_history"
    private let defaults: UserDefaults
    private let now: @Sendable () -> Date
    private let version: String

    public init(
        defaults: UserDefaults = .standard,
        now: @escaping @Sendable () -> Date = { Date() },
        version: String = RatingPromptStore.bundleVersion
    ) {
        self.defaults = defaults
        self.now = now
        self.version = version
    }

    /// The app's marketing version ("1.0"), or "0" when the bundle has none.
    public static var bundleVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    public func load() -> RatingPrompt.History {
        guard let data = defaults.data(forKey: Self.key),
              let decoded = try? JSONDecoder().decode(RatingPrompt.History.self, from: data)
        else { return RatingPrompt.History() }
        return decoded
    }

    /// Starts the quiet period on the first launch that sees this feature.
    public func noteLaunch() {
        var history = load()
        guard history.firstSeenAt == nil else { return }
        history.firstSeenAt = now()
        save(history)
    }

    /// Whether `moment` may lead to a request now; does not record anything.
    public func shouldRequest(_ moment: RatingPrompt.Moment, isOnboarding: Bool, isInWorkout: Bool) -> Bool {
        RatingPrompt.shouldRequest(moment, history: load(), version: version, now: now(),
                                   isOnboarding: isOnboarding, isInWorkout: isInWorkout)
    }

    /// Asks the policy and, when it says yes, records the request before returning
    /// true; the caller then calls `requestReview`.
    public func claim(_ moment: RatingPrompt.Moment, isOnboarding: Bool, isInWorkout: Bool) -> Bool {
        guard shouldRequest(moment, isOnboarding: isOnboarding, isInWorkout: isInWorkout) else { return false }
        save(RatingPrompt.recording(moment, in: load(), version: version, now: now()))
        return true
    }

    private func save(_ history: RatingPrompt.History) {
        if let data = try? JSONEncoder().encode(history) {
            defaults.set(data, forKey: Self.key)
        }
    }
}
