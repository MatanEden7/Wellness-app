import Foundation
import SwiftUI
import Testing
import WellnessServices
@testable import WellnessUI

/// The "+" gallery's search and order: what the user sees after typing.
@Suite("Custom Home — gallery search")
struct HomeGallerySearchTests {
    private let kinds: [HomeCardKind] = [.calories, .water, .protein, .steps, .lastNightSleep]

    @Test("blank or spaces-only search lists every kind, addable first, each group in order")
    func blankListsAll() {
        let placed: Set<HomeCardKind> = [.water, .steps]
        let expected: [HomeCardKind] = [.calories, .protein, .lastNightSleep, .water, .steps]
        #expect(HomeGallerySheet<EmptyView>.shown(kinds, placed: placed, query: "") == expected)
        #expect(HomeGallerySheet<EmptyView>.shown(kinds, placed: placed, query: "   ") == expected)
    }

    @Test("a kind is found by its title, whole or in part, any case; a placed match comes last")
    func findsByTitle() throws {
        for kind in kinds {
            let title = HomeCardCopy.title(kind)
            #expect(HomeGallerySheet<EmptyView>.shown(kinds, placed: [], query: title).contains(kind), "\(title)")
            #expect(HomeGallerySheet<EmptyView>.shown(kinds, placed: [], query: " \(title.uppercased()) ").contains(kind))
            let part = String(title.prefix(max(title.count / 2, 1)))
            #expect(HomeGallerySheet<EmptyView>.shown(kinds, placed: [], query: part).contains(kind), "\(part)")
        }
        let water = HomeCardCopy.title(.water)
        let found = HomeGallerySheet<EmptyView>.shown([.water, .calories], placed: [.water], query: water)
        #expect(found.last == .water)
    }

    @Test("a search nothing matches lists nothing (the sheet then shows its empty line)")
    func noMatch() {
        #expect(HomeGallerySheet<EmptyView>.shown(kinds, placed: [], query: "zzqx-nothing").isEmpty)
    }
}
