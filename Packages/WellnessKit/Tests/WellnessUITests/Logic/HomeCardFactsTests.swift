import Testing
import WellnessServices
@testable import WellnessUI

/// Custom Home (F6): a card whose content legitimately draws nothing must never be an
/// empty dashed box in edit mode — it gets a placeholder line instead.
@Suite("Custom Home — empty card content")
struct HomeCardFactsTests {
    @Test("cards with nothing to draw are known, the rest always draw")
    func emptyContent() {
        let nothing = HomeCardFacts(hasProfile: false, healthHasData: false, healthConnectOffered: false,
                                    insightsShown: false)
        #expect(nothing.drawsNothing(.nutrition))
        #expect(nothing.drawsNothing(.macroRings))
        #expect(nothing.drawsNothing(.health))
        #expect(nothing.drawsNothing(.insightsCard))
        for kind in HomeCardKind.allCases where ![.nutrition, .macroRings, .health, .insightsCard].contains(kind) {
            #expect(!nothing.drawsNothing(kind), "\(kind)")
        }
        let all = HomeCardFacts(hasProfile: true, healthHasData: true, healthConnectOffered: false, insightsShown: true)
        #expect(HomeCardKind.allCases.allSatisfy { !all.drawsNothing($0) })
        let offer = HomeCardFacts(hasProfile: true, healthHasData: false, healthConnectOffered: true, insightsShown: true)
        #expect(!offer.drawsNothing(.health))
    }
}
