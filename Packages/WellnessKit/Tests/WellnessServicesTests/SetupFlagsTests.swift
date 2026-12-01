import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessServices

// SET-1, SET-3

@Suite("Setup flags")
struct SetupFlagsTests {

    @Test("SET-1: setup counts as done only once the flag is written")
    func flagLifecycle() {
        let d = TestDefaults.make()
        #expect(!SetupFlags.isSetupComplete(d))
        SetupFlags.markSetupComplete(d)
        #expect(SetupFlags.isSetupComplete(d))
        SetupFlags.resetSetup(d)
        #expect(!SetupFlags.isSetupComplete(d))
    }

    @Test("SET-2: schedule generation defaults on, and an explicit no is honored")
    func scheduleToggle() {
        let d = TestDefaults.make()
        #expect(SetupFlags.wantsSchedule(d))
        d.set(false, forKey: SetupFlags.wantsScheduleKey)
        #expect(!SetupFlags.wantsSchedule(d))
    }

    @Test("SET-3: an explicit English choice on a Hebrew device stays English")
    func explicitEnglishWins() {
        let d = TestDefaults.make()
        #expect(SetupFlags.resolvedContentLanguage(d, preferredLanguages: ["he-IL"]) == .hebrew)
        SetupFlags.applyLanguage(.english, defaults: d)
        #expect(SetupFlags.resolvedContentLanguage(d, preferredLanguages: ["he-IL"]) == .english)
        #expect(d.stringArray(forKey: "AppleLanguages") == ["en"])   // SET-9: UI follows the same choice
    }

    @Test func unsetFollowsDevice() {
        #expect(SetupFlags.resolvedContentLanguage(TestDefaults.make(), preferredLanguages: ["en-US"]) == .english)
    }
}
