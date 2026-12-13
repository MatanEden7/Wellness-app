import Foundation
import Testing
import WellnessServices
@testable import WellnessUI

/// Custom Home (F6): card titles and size names are looked up by a key built at run
/// time, which the source scanner can't see — so every one is checked here.
@Suite("Custom Home — copy")
struct HomeCardCopyTests {
    private func hasBothLanguages(_ key: String, in strings: [String: Any]) -> Bool {
        ["en", "he"].allSatisfy { lang in
            let texts = SourceAudit.localization(strings[key], lang).map(SourceAudit.texts(of:)) ?? []
            return !texts.isEmpty && texts.allSatisfy { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        }
    }

    @Test("every card kind has a catalog title in English and Hebrew, and an icon")
    func cardTitles() throws {
        let strings = try SourceAudit.catalogStrings()
        for kind in HomeCardKind.allCases {
            #expect(hasBothLanguages(HomeCardCopy.titleKey(kind), in: strings), "\(kind): \(HomeCardCopy.titleKey(kind))")
            #expect(!HomeCardCopy.icon(kind).isEmpty)
        }
    }

    @Test("gallery titles are distinct, so no two cards read the same")
    func distinctTitles() {
        let titles = HomeCardKind.allCases.map(HomeCardCopy.titleKey)
        #expect(Set(titles).count == titles.count)
    }

    @Test("every size has a name in both languages")
    func sizeNames() throws {
        let strings = try SourceAudit.catalogStrings()
        for size in HomeCardSize.allCases {
            #expect(hasBothLanguages(HomeCardCopy.sizeKey(size), in: strings), "\(size)")
        }
        #expect(Set(HomeCardSize.allCases.map(HomeCardCopy.sizeKey)).count == HomeCardSize.allCases.count)
    }

    @Test("the paywall lists Custom Home with its own line and icon")
    func paywallCopy() throws {
        let strings = try SourceAudit.catalogStrings()
        #expect(hasBothLanguages("proFeatureCustomHome", in: strings))
        let icons = ProFeature.allCases.map(ProFeatureCopy.icon)
        #expect(Set(icons).count == icons.count)
    }
}
