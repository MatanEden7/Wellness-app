import Foundation
import WellnessDomain

/// W-7: where smart progression keeps its state (`SmartProgression.State`) — miss
/// counts, the deload cycle, the last values it wrote and the change history — as
/// JSON in UserDefaults. No SwiftData schema change; losing it only restarts the
/// counting, the templates themselves hold the current plan.
public struct SmartProgressionStore: @unchecked Sendable {
    static let key = "smart_progression_state"

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> SmartProgression.State {
        guard let data = defaults.data(forKey: Self.key),
              let state = try? JSONDecoder().decode(SmartProgression.State.self, from: data) else { return .init() }
        return state
    }

    public func save(_ state: SmartProgression.State) {
        if let data = try? JSONEncoder().encode(state) {
            defaults.set(data, forKey: Self.key)
        }
    }

    /// Forgets everything (a data reset).
    public func reset() {
        defaults.removeObject(forKey: Self.key)
    }
}
