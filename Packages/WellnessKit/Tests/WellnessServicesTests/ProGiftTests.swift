import Testing
import Foundation
import WellnessTestSupport
@testable import WellnessServices

@Suite("Pro — early-user gift")
struct ProGiftTests {
    private let day: TimeInterval = 86_400
    private let launch = Date(timeIntervalSince1970: 1_800_000_000)

    @Test("build numbers compare numerically, part by part")
    func versionOrder() {
        #expect(ProGift.compareVersions("99", "100") == .orderedAscending)
        #expect(ProGift.compareVersions("1.9", "1.10") == .orderedAscending)
        #expect(ProGift.compareVersions("2", "2.0") == .orderedSame)
        #expect(ProGift.compareVersions("100", "100") == .orderedSame)
        #expect(ProGift.compareVersions("101", "100") == .orderedDescending)
    }

    @Test("only a download below the first paid build is early")
    func earlyUser() {
        #expect(ProGift.isEarlyUser(originalVersion: "1", firstPaidVersion: "100"))
        #expect(!ProGift.isEarlyUser(originalVersion: "100", firstPaidVersion: "100"))
        #expect(!ProGift.isEarlyUser(originalVersion: "120", firstPaidVersion: "100"))
    }

    @Test("an early user gets 30 days from the first check, which is stored once")
    func giftRunsThirtyDays() {
        let defaults = TestDefaults.make()
        let end = ProGift.activeUntil(originalVersion: "3", now: launch, defaults: defaults, firstPaidVersion: "100")
        #expect(end == launch.addingTimeInterval(30 * day))
        // Ten days later the end has not moved, even without the version.
        let later = ProGift.activeUntil(originalVersion: nil, now: launch.addingTimeInterval(10 * day),
                                        defaults: defaults, firstPaidVersion: "100")
        #expect(later == end)
        // After 30 days it is over and does not restart.
        #expect(ProGift.activeUntil(originalVersion: "3", now: launch.addingTimeInterval(30 * day),
                                    defaults: defaults, firstPaidVersion: "100") == nil)
    }

    @Test("a new user, or an unknown version, gets no gift and nothing is stored")
    func noGift() {
        let defaults = TestDefaults.make()
        #expect(ProGift.activeUntil(originalVersion: "100", now: launch, defaults: defaults, firstPaidVersion: "100") == nil)
        #expect(ProGift.activeUntil(originalVersion: nil, now: launch, defaults: defaults, firstPaidVersion: "100") == nil)
        #expect(defaults.object(forKey: ProGift.startKey) == nil)
    }
}
