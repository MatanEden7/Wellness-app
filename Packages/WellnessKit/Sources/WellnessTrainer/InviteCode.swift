import Foundation
import os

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
        // A lockout that has run its course starts the count over. Without this
        // the counter stayed at 5 forever, so one typo after the 15 minutes
        // re-locked the account for another 15 (TR-9).
        if let until = lockedUntil, now >= until {
            wrongAttempts = 0
            lockedUntil = nil
        }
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

/// An invite as the `invites` table holds it (§5): a code bound to a preset,
/// with an expiry and a use limit. Modelled here so the client enforces the same
/// rules the server will.
public struct Invite: Sendable, Hashable, Codable {
    /// §5: codes expire in 7 days unless told otherwise.
    public static let defaultLifetime: TimeInterval = 7 * 24 * 3600

    public let code: String
    public let preset: LinkPreset
    public let createdAt: Date
    public let expiresAt: Date
    /// 1 for a personal invite; higher for a QR poster on a gym wall.
    public let maxUses: Int
    public var usedCount: Int
    public var revokedAt: Date?

    public init(
        code: String, preset: LinkPreset, createdAt: Date,
        expiresAt: Date? = nil, maxUses: Int = 1,
        usedCount: Int = 0, revokedAt: Date? = nil
    ) {
        self.code = code; self.preset = preset; self.createdAt = createdAt
        self.expiresAt = expiresAt ?? createdAt.addingTimeInterval(Self.defaultLifetime)
        self.maxUses = max(1, maxUses)
        self.usedCount = usedCount; self.revokedAt = revokedAt
    }

    public func isRedeemable(now: Date) -> Bool {
        revokedAt == nil && now < expiresAt && usedCount < maxUses
    }
}

/// The trainer's one outstanding invite per preset.
///
/// `InviteScreen` used to mint a code in its `@State` initialiser, so merely
/// reopening the screen created a new invite and counted toward the 10/hour
/// creation limit (§5). A live invite is reused; a new one is minted only when
/// none exists, it has expired or been used up, or the trainer asks for one.
public struct InviteStore: Sendable {
    private let defaults: UserDefaultsBox
    private static let keyPrefix = "wellness.trainer.invite."
    private static let log = Logger(subsystem: "com.matan.wellness.trainer", category: "invite")

    public init(defaults: UserDefaults = .standard) {
        self.defaults = UserDefaultsBox(defaults)
    }

    /// The invite to show for a preset, minting one only if needed. `now` is
    /// injected so tests never touch the wall clock.
    public func current(
        for preset: LinkPreset, now: Date,
        randomSource: () -> Int = { Int.random(in: 0..<32) }
    ) -> Invite {
        if let saved = load(preset), saved.isRedeemable(now: now) { return saved }
        return mint(for: preset, now: now, randomSource: randomSource)
    }

    /// Always mints (the trainer pressed Regenerate) and replaces the stored one.
    @discardableResult
    public func regenerate(
        for preset: LinkPreset, now: Date,
        randomSource: () -> Int = { Int.random(in: 0..<32) }
    ) -> Invite {
        mint(for: preset, now: now, randomSource: randomSource)
    }

    private func mint(
        for preset: LinkPreset, now: Date, randomSource: () -> Int
    ) -> Invite {
        let invite = Invite(
            code: InviteCode.generate(using: randomSource), preset: preset, createdAt: now
        )
        do {
            defaults.value.set(try JSONEncoder().encode(invite), forKey: Self.keyPrefix + preset.rawValue)
        } catch {
            // The invite is still valid this session; it just will not be
            // reused after a relaunch. Logged, not swallowed (ARC-7).
            Self.log.error("Could not persist invite: \(error.localizedDescription, privacy: .public)")
        }
        return invite
    }

    private func load(_ preset: LinkPreset) -> Invite? {
        guard let data = defaults.value.data(forKey: Self.keyPrefix + preset.rawValue) else {
            return nil
        }
        do {
            return try JSONDecoder().decode(Invite.self, from: data)
        } catch {
            // Treated as absent and replaced by the next mint, but not silently.
            Self.log.error("Stored invite unreadable: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }
}

/// `UserDefaults` is documented thread-safe but not `Sendable`.
private struct UserDefaultsBox: @unchecked Sendable {
    let value: UserDefaults
    init(_ value: UserDefaults) { self.value = value }
}
