import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessServices

@Suite("Release scope — Hebrew-only release")
struct ReleaseScopeTests {
    @Test("this release is Hebrew only, with the calorie hero parked")
    func currentScope() {
        #expect(ReleaseScope.fixedLanguage == .hebrew)
        #expect(!ReleaseScope.showsCalorieHero)
    }

    @Test("an English device gets the Hebrew interface")
    func pinsInterfaceLanguage() {
        let d = TestDefaults.make()
        d.set(["en"], forKey: "AppleLanguages")
        ReleaseScope.enforceLanguage(d)
        #expect(d.array(forKey: "AppleLanguages") as? [String] == ["he"])
    }

    @Test("content generated in English is flagged for switching; Hebrew or unset is not")
    func flagsEnglishContent() {
        let english = TestDefaults.make()
        english.set("en", forKey: SetupFlags.contentLanguageKey)
        #expect(ReleaseScope.enforceLanguage(english))

        let hebrew = TestDefaults.make()
        hebrew.set("he", forKey: SetupFlags.contentLanguageKey)
        #expect(!ReleaseScope.enforceLanguage(hebrew))

        #expect(!ReleaseScope.enforceLanguage(TestDefaults.make()))
    }
}
