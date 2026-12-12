import Foundation
import WellnessModels
import WellnessDomain

/// Keeps `InsightDismissals` on the device (UserDefaults); nothing leaves it (I-5).
public struct InsightDismissalStore: @unchecked Sendable {
    static let key = "insight_dismissals"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> InsightDismissals {
        guard let data = defaults.data(forKey: Self.key),
              let decoded = try? JSONDecoder().decode(InsightDismissals.self, from: data)
        else { return InsightDismissals() }
        return decoded
    }

    /// Records "not relevant" for `insight` at `now` and forgets expired ones.
    @discardableResult
    public func dismiss(_ insight: Insight, now: Date) -> InsightDismissals {
        var current = load()
        current.dismiss(insight, now: now)
        current.prune(now: now)
        if let data = try? JSONEncoder().encode(current) {
            defaults.set(data, forKey: Self.key)
        }
        return current
    }
}
