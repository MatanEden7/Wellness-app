import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessTrainer

@Suite("Invites")
struct InviteCodeTests {
    @Test("generated codes are always valid")
    func generatedCodesValid() {
        for _ in 0..<200 {
            #expect(InviteCode.isValid(InviteCode.generate()))
        }
    }

    @Test("the alphabet excludes the characters people misread")
    func alphabetExcludesConfusables() {
        let a = String(InviteCode.alphabet)
        for c in ["I", "L", "O", "U"] {
            #expect(!a.contains(c), "\(c) is in the alphabet")
        }
        #expect(InviteCode.alphabet.count == 32)
    }

    @Test("codes typed with confusable characters still resolve")
    func normalizeFoldsConfusables() {
        // Someone reading "0" off a poster and typing "O" should still get in.
        #expect(InviteCode.normalize("olib23") == "011B23")
        #expect(InviteCode.normalize("abc-123") == "ABC123")
        #expect(InviteCode.normalize(" abc 123 ") == "ABC123")
    }

    @Test("wrong-length and out-of-alphabet codes are rejected")
    func invalidCodesRejected() {
        #expect(!InviteCode.isValid("ABC12"))
        #expect(!InviteCode.isValid("ABC1234"))
        #expect(!InviteCode.isValid(""))
    }

    @Test("display form groups the code for reading aloud")
    func formattedGroups() {
        #expect(InviteCode.formatted("ABC123") == "ABC-123")
    }

    @Test("the code space is large enough that guessing is pointless")
    func codeSpaceIsLarge() {
        #expect(InviteCode.space > 1_000_000_000)
    }

    @Test("five wrong attempts locks redemption, and success clears it")
    func rateLimitLocksAndClears() {
        var limit = InviteRateLimit()
        let now = lateNight
        for _ in 0..<4 { limit.recordWrongAttempt(now: now) }
        #expect(!limit.isLocked(now: now))

        limit.recordWrongAttempt(now: now)
        #expect(limit.isLocked(now: now))
        #expect(!limit.isLocked(now: now.addingTimeInterval(InviteRateLimit.lockoutSeconds + 1)))

        limit.recordSuccess()
        #expect(!limit.isLocked(now: now))
    }

    @Test("a wrong attempt after the lockout has expired starts a fresh count (TR-9)")
    func lockoutExpiryResetsAttempts() {
        var limit = InviteRateLimit()
        for _ in 0..<5 { limit.recordWrongAttempt(now: morning) }
        #expect(limit.isLocked(now: morning))
        let after = morning.addingTimeInterval(InviteRateLimit.lockoutSeconds + 1)
        #expect(!limit.isLocked(now: after))
        limit.recordWrongAttempt(now: after)
        #expect(!limit.isLocked(now: after), "one typo must not re-lock for another 15 minutes")
        #expect(limit.wrongAttempts == 1)
    }

    @Test("an invite expires in 7 days and is single-use by default (§5)")
    func inviteDefaults() {
        let inv = Invite(code: "ABC123", preset: .coach, createdAt: morning)
        #expect(inv.expiresAt == morning.addingTimeInterval(7 * 24 * 3600))
        #expect(inv.maxUses == 1)
        #expect(inv.isRedeemable(now: morning))
        #expect(inv.isRedeemable(now: morning.addingTimeInterval(7 * 24 * 3600 - 1)))
        #expect(!inv.isRedeemable(now: morning.addingTimeInterval(7 * 24 * 3600)))
    }

    @Test("max_uses is settable and a used-up or revoked invite is not redeemable")
    func inviteUseLimits() {
        var poster = Invite(code: "ABC123", preset: .viewer, createdAt: morning, maxUses: 50)
        poster.usedCount = 49
        #expect(poster.isRedeemable(now: morning))
        poster.usedCount = 50
        #expect(!poster.isRedeemable(now: morning))
        var revoked = Invite(code: "ABC123", preset: .viewer, createdAt: morning)
        revoked.revokedAt = morning
        #expect(!revoked.isRedeemable(now: morning))
    }

    @Test("reopening the invite screen reuses the live invite instead of minting another")
    func revisitDoesNotMint() {
        let store = InviteStore(defaults: TestDefaults.make())
        var draws = 0
        let source = { () -> Int in draws += 1; return draws % 32 }
        let first = store.current(for: .coach, now: morning, randomSource: source)
        let drawsAfterFirst = draws
        for hour in 1...5 {
            let again = store.current(for: .coach, now: morning.addingTimeInterval(Double(hour) * 3600),
                                      randomSource: source)
            #expect(again.code == first.code)
        }
        #expect(draws == drawsAfterFirst, "revisits must not generate codes")
    }

    @Test("a new invite is minted once the old one expired, on regenerate, and per preset")
    func inviteMintsOnlyWhenNeeded() {
        let store = InviteStore(defaults: TestDefaults.make())
        var n = 0
        let source = { () -> Int in n += 1; return n % 32 }
        let first = store.current(for: .coach, now: morning, randomSource: source)
        #expect(store.regenerate(for: .coach, now: morning, randomSource: source).code != first.code)
        let second = store.current(for: .coach, now: morning, randomSource: source)
        let later = morning.addingTimeInterval(8 * 24 * 3600)
        #expect(store.current(for: .coach, now: later, randomSource: source).code != second.code)
        #expect(store.current(for: .viewer, now: morning, randomSource: source).preset == .viewer)
    }
}
