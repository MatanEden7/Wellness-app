import Foundation
import WellnessModels

/// Insights the user marked "not relevant" (I-5). The same insight — same kind and
/// same subject, e.g. the same exercise — stays hidden for `cooldown` after the
/// dismissal; a different exercise's plateau still shows.
public struct InsightDismissals: Codable, Equatable, Sendable {
    public static let cooldown: TimeInterval = 7 * 24 * 3600

    /// When each insight key was last dismissed.
    public private(set) var dismissedAt: [String: Date]

    public init(dismissedAt: [String: Date] = [:]) {
        self.dismissedAt = dismissedAt
    }

    /// Kind plus subject: what makes two insights "the same one".
    public static func key(_ insight: Insight) -> String {
        "\(insight.kind.rawValue)|\(insight.subjectId ?? "")"
    }

    public mutating func dismiss(_ insight: Insight, now: Date) {
        dismissedAt[Self.key(insight)] = now
    }

    /// True while `insight` is inside its cooldown at `now`.
    public func isHidden(_ insight: Insight, now: Date) -> Bool {
        guard let at = dismissedAt[Self.key(insight)] else { return false }
        return now < at.addingTimeInterval(Self.cooldown)
    }

    /// Drops dismissals whose cooldown is over, so storage doesn't grow forever.
    public mutating func prune(now: Date) {
        dismissedAt = dismissedAt.filter { now < $0.value.addingTimeInterval(Self.cooldown) }
    }
}
