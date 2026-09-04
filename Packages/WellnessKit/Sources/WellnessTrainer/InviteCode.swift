import Foundation

/// Invite codes. §5.
///
/// Crockford base32: no I, L, O or U. The first three are excluded because they
/// are indistinguishable from 1 and 0 when read off a screen or a gym poster;
/// U is excluded so the alphabet cannot spell anything unfortunate.
public enum InviteCode {
    public static let alphabet = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")
    public static let length = 6

    /// 32^6 ≈ 1.07 × 10⁹. Redemption requires an authenticated session and is
    /// rate-limited (§5), so there is no unauthenticated attack surface.
    public static var space: Int { Int(pow(32.0, Double(length))) }

    public static func generate(
        using randomSource: () -> Int = { Int.random(in: 0..<32) }
    ) -> String {
        String((0..<length).map { _ in alphabet[randomSource() % 32] })
    }

    /// Folds the confusable characters a human is likely to type, so a code read
    /// aloud or off a poster still works.
    public static func normalize(_ raw: String) -> String {
        raw.uppercased()
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "I", with: "1")
            .replacingOccurrences(of: "L", with: "1")
            .replacingOccurrences(of: "O", with: "0")
            .replacingOccurrences(of: "U", with: "V")
    }

    public static func isValid(_ raw: String) -> Bool {
        let n = normalize(raw)
        return n.count == length && n.allSatisfy { alphabet.contains($0) }
    }

    /// Display form: `ABC-123`, which is easier to read back over the phone.
    public static func formatted(_ raw: String) -> String {
        let n = normalize(raw)
        guard n.count == length else { return n }
        let mid = n.index(n.startIndex, offsetBy: 3)
        return "\(n[n.startIndex..<mid])-\(n[mid...])"
    }
}

/// Rate limits, with their scope stated. §5/D24.
public struct InviteRateLimit: Sendable {
    public static let creationsPerHourPerTrainer = 10
    public static let wrongAttemptsBeforeLockout = 5
    public static let lockoutSeconds: TimeInterval = 15 * 60

    public private(set) var wrongAttempts: Int = 0
    public private(set) var lockedUntil: Date?

    public init() {}

    public mutating func recordWrongAttempt(now: Date = .now) {
        wrongAttempts += 1
        if wrongAttempts >= Self.wrongAttemptsBeforeLockout {
            lockedUntil = now.addingTimeInterval(Self.lockoutSeconds)
        }
    }

    public mutating func recordSuccess() {
        wrongAttempts = 0
        lockedUntil = nil
    }

    public func isLocked(now: Date = .now) -> Bool {
        guard let until = lockedUntil else { return false }
        return now < until
    }
}
