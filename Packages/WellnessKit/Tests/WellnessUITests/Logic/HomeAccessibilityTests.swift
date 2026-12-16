import Foundation
import SwiftUI
import Testing
import WellnessServices
@testable import WellnessUI
@testable import WellnessWidgetsUI

/// Home in edit mode without sight or motion (F6 §25): every widget offers its moves as
/// VoiceOver actions (drag alone is not accessible), and Reduce Motion turns every
/// edit-mode animation into a short fade with no jiggle.
@Suite("Custom Home — accessibility")
struct HomeAccessibilityTests {
    private let allFlags = HomeEditFlags(canMoveUp: true, canMoveDown: true, canJoinAbove: true,
                                         canOwnRow: true, canBeBig: true)
    private let noFlags = HomeEditFlags(canMoveUp: false, canMoveDown: false, canJoinAbove: false,
                                        canOwnRow: false, canBeBig: false)

    @Test("every action, in VoiceOver's order; Big becomes Regular on a big widget")
    func fullList() {
        let pages = [(index: 1, title: "Work")]
        #expect(HomeEditAction.available(allFlags, big: false, hasSettings: true, pageTargets: pages) == [
            .moveUp, .moveDown, .joinRowAbove, .ownRow, .remove, .makeBig, .settings,
            .moveToPage(index: 1, title: "Work"),
        ])
        #expect(HomeEditAction.available(allFlags, big: true, hasSettings: false, pageTargets: []).contains(.makeRegular))
        #expect(!HomeEditAction.available(allFlags, big: true, hasSettings: false, pageTargets: []).contains(.makeBig))
    }

    @Test("Remove is always offered, even when nothing else is")
    func removeAlways() {
        #expect(HomeEditAction.available(noFlags, big: false, hasSettings: false, pageTargets: []) == [.remove])
    }

    @Test("every action has a title")
    func titles() {
        let all: [HomeEditAction] = [.moveUp, .moveDown, .joinRowAbove, .ownRow, .remove, .makeBig,
                                     .makeRegular, .settings, .moveToPage(index: 2, title: "Weekend")]
        for action in all { #expect(!action.title.trimmingCharacters(in: .whitespaces).isEmpty, "\(action)") }
        #expect(Set(all.map(\.title)).count == all.count, "titles are distinct")
        #expect(HomeEditAction.moveToPage(index: 2, title: "Weekend").title.contains("Weekend"))
    }

    @Test("on the default Home every widget can be moved by VoiceOver; the ends stop at the ends")
    func defaultHomeFlags() throws {
        let context = HomeContext(areas: .allOn, pro: .allOn, waterBuiltIn: true)
        let layout = HomeLayout.standard
        let cards = try #require(layout.resolved(context).first).rows.flatMap(\.cards)
        #expect(cards.count > 2)
        for (offset, card) in cards.enumerated() {
            let flags = HomeEditFlags(card, in: layout, context)
            #expect(flags.canMoveUp == (offset > 0), "\(card.kind)")
            #expect(flags.canMoveDown == (offset < cards.count - 1), "\(card.kind)")
            #expect(flags.canBeBig == card.kind.canBeBig, "\(card.kind)")
            let actions = HomeEditAction.available(flags, big: card.big, hasSettings: false, pageTargets: [])
            #expect(actions.contains(.remove))
            #expect(actions.contains(.moveUp) || actions.contains(.moveDown), "\(card.kind) can't be moved")
        }
    }

    @Test("a locked Pro widget can be moved and removed but not made big")
    func lockedWidget() {
        let context = HomeContext(areas: .allOn, pro: .allOn, waterBuiltIn: true)
        let card = ResolvedHomeCard(kind: .calories, locked: .customHome)
        #expect(HomeEditFlags(card, in: .standard, context).canBeBig == false)
    }

    @Test("Reduce Motion: a short fade for layout changes, no jiggle at any height")
    func reduceMotion() {
        #expect(HomeMotion.layout(reduceMotion: true) == .easeInOut(duration: 0.2))
        #expect(HomeMotion.layout(reduceMotion: false) != .easeInOut(duration: 0.2))
        for height: CGFloat in [44, 112, 236, 600] {
            #expect(HomeMotion.jiggleDegrees(height: height, reduceMotion: true) == 0)
            #expect(HomeMotion.jiggleDegrees(height: height, reduceMotion: false) > 0)
        }
    }
}

/// The classic cards on a first day (§25): a dash and the widgets' own prompt, never a
/// zero count that reads like an error.
@Suite("Home — classic cards on a first day")
struct HomeClassicFirstDayTests {
    @Test("nothing yet: each classic figure becomes a prompt that opens its action")
    func prompts() {
        #expect(HomeClassicEmpty.nutrition(meals: 0) == .nothingEaten)
        #expect(HomeClassicEmpty.workouts(finished: 0) == .noWorkouts)
        #expect(HomeClassicEmpty.sleep(value: nil) == .noData)
        #expect(HomeClassicEmpty.schedule(done: 0, planned: 0) == .nothingPlanned)
        for (kind, empty) in [(HomeCardKind.calories, HomeWidgetEmpty.nothingEaten), (.workoutsStat, .noWorkouts),
                              (.sleepStat, .noData), (.todaySchedule, .nothingPlanned)] {
            #expect(HomeWidgetReading.emptyLink(kind, empty) != nil, "\(kind)")
            #expect(HomeWidgetCopy.emptyKey(empty, kind: kind) != HomeWidgetCopy.emptyKey(.noData), "\(kind) says only 'nothing yet'")
        }
        #expect(HomeClassicEmpty.dash != "0")
    }

    @Test("something logged: the figures come back")
    func figures() {
        #expect(HomeClassicEmpty.nutrition(meals: 1) == nil)
        #expect(HomeClassicEmpty.workouts(finished: 2) == nil)
        #expect(HomeClassicEmpty.sleep(value: "7.5") == nil)
        #expect(HomeClassicEmpty.schedule(done: 0, planned: 1) == nil)
    }
}
