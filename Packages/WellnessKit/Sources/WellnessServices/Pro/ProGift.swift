import Foundation

/// The early-user gift: anyone who first downloaded the app in a build below
/// `ReleaseScope.firstPaidAppVersion` gets Pro free for `days` days, counted from
/// the first launch after Pro is switched on. The start date is stored once, so
/// the gift neither restarts nor moves.
public enum ProGift {
    public static let days = 30
    public static let startKey = "pro_gift_start"

    /// Whether a user first downloaded in `originalVersion` is an early user.
    public static func isEarlyUser(
        originalVersion: String,
        firstPaidVersion: String = ReleaseScope.firstPaidAppVersion
    ) -> Bool {
        compareVersions(originalVersion, firstPaidVersion) == .orderedAscending
    }

    /// Numeric, part-by-part comparison: "99" < "100", "1.9" < "1.10", "2" == "2.0".
    /// Non-numeric parts count as 0.
    public static func compareVersions(_ a: String, _ b: String) -> ComparisonResult {
        let lhs = a.split(separator: ".").map { Int($0) ?? 0 }
        let rhs = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(lhs.count, rhs.count) {
            let l = i < lhs.count ? lhs[i] : 0
            let r = i < rhs.count ? rhs[i] : 0
            if l != r { return l < r ? .orderedAscending : .orderedDescending }
        }
        return .orderedSame
    }

    /// The gift's end, or `nil` when there is none (not an early user, unknown yet,
    /// or over). Starts the gift — stores `now` — the first time an early user is seen.
    public static func activeUntil(
        originalVersion: String?,
        now: Date,
        defaults: UserDefaults,
        firstPaidVersion: String = ReleaseScope.firstPaidAppVersion
    ) -> Date? {
        let start: Date
        if let stored = defaults.object(forKey: startKey) as? Date {
            start = stored
        } else {
            guard let originalVersion,
                  isEarlyUser(originalVersion: originalVersion, firstPaidVersion: firstPaidVersion)
            else { return nil }
            start = now
            defaults.set(now, forKey: startKey)
        }
        let end = start.addingTimeInterval(TimeInterval(days) * 86_400)
        return end > now ? end : nil
    }
}
