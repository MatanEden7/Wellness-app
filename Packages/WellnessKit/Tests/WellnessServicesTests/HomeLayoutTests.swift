import Foundation
import SwiftData
import Testing
import WellnessModels
import WellnessTestSupport
@testable import WellnessPersistence
@testable import WellnessServices

// Custom Home (F6, FEATURE_BRIEFS §25): the pure layout model (pages → rows → single
// widgets), its migration from format 1, row packing, storage and backup.

private let free = HomeContext(areas: .allOn, pro: ProFeatures(enabled: []), waterBuiltIn: true)
private let pro = HomeContext(areas: .allOn, pro: ProFeatures(enabled: [.customHome, .fasting]), waterBuiltIn: true)

/// The stored rows of a page, as kind ids.
private func rows(_ layout: HomeLayout, page: Int = 0) -> [[String]] {
    layout.pages[page].rows.map { $0.cards.map(\.kindId) }
}

/// The rows Home draws, as kinds.
private func shown(_ layout: HomeLayout, _ context: HomeContext = pro, page: Int = 0) -> [[HomeCardKind]] {
    layout.resolved(context)[page].rows.map { $0.cards.map(\.kind) }
}

private func layout(_ rows: [[HomeCardKind]], big: Set<HomeCardKind> = []) -> HomeLayout {
    HomeLayout(pages: [HomePage(rows: rows.map { HomeRow($0.map { HomeCard($0, big: big.contains($0)) }) })])
}

private func decode(_ json: String) -> HomeLayout { HomeLayout.decoded(json) }

/// A Home of single widgets (the editor's widgets, in today's order) for the rules
/// that are about widgets in rows.
private let widgetHome = layout([
    [.calories], [.protein, .carbs, .fat], [.todaySchedule], [.water], [.fasting],
    [.workoutsStat, .sleepStat, .weightStat], [.steps, .activeEnergy, .heartRate], [.insights],
])

private func noSleepContext() -> HomeContext {
    HomeContext(areas: AreaChoices(hidden: [.sleep]), pro: ProFeatures(enabled: [.customHome]))
}

@Suite("Custom Home — flags")
struct HomeFlagTests {
    @Test("the flags ship off and the free editor reads through LaterFeatures")
    func flagsOff() {
        #expect(!ReleaseScope.showsHomeEditor)
        #expect(!ReleaseScope.proCustomHome)
        #expect(!LaterFeatures.current.homeEditor)
        #expect(LaterFeatures.allOn.homeEditor)
        #expect(!ProFeatures.current.customHome)
        #expect(ProFeatures.allOn.customHome)
        #expect(ProFeature.customHome.isFlagOn == ReleaseScope.proCustomHome)
    }

    @Test("customHome locks and unlocks like every Pro feature")
    func proGate() {
        let locked = ProFeatures.resolved(hasPro: false, subscriptionEnabled: true, flags: [.customHome])
        #expect(!locked.customHome && locked.isLocked(.customHome))
        #expect(locked.offered == [.customHome])
        let unlocked = ProFeatures.resolved(hasPro: true, subscriptionEnabled: true, flags: [.customHome])
        #expect(unlocked.customHome && unlocked.isEnabled(.customHome))
    }
}

@Suite("Custom Home — layout")
struct HomeLayoutTests {
    @Test("the default Home is the original Home, card for card, in its order")
    func standardIsToday() {
        #expect(HomeLayout.standard.pages.count == 1)
        #expect(rows(HomeLayout.standard) == [["nutrition"], ["schedule"], ["card.water"], ["card.fasting"],
                                              ["quickStats"], ["health"], ["card.insights"]])
        #expect(HomeLayout.standard.pages[0].cards.allSatisfy { !$0.big && $0.options == .standard })
        #expect(HomeLayout.standard.pages[0].cards.allSatisfy { $0.kind?.isCombined == true })
        #expect(HomeLayout.standard.isStandard)
        #expect(HomeLayout.classic == HomeLayout.standard)
    }

    @Test("kind ids are stable strings; combined cards split into single widgets only")
    func stableIds() {
        #expect(HomeCardKind.workoutsStat.rawValue == "stat.workouts")
        #expect(HomeCardKind.allCases.count == Set(HomeCardKind.allCases.map(\.rawValue)).count)
        let combined = HomeCardKind.allCases.filter(\.isCombined)
        #expect(Set(combined) == [.nutrition, .schedule, .quickStats, .health, .macroRings,
                                  .waterCard, .fastingCard, .insightsCard])
        for kind in combined {
            let parts = kind.splitRows.flatMap { $0 }
            #expect(!parts.isEmpty && parts.allSatisfy { !$0.isCombined }, "\(kind)")
            #expect(kind.splitRows.allSatisfy { (1...HomeLayout.maxPerRow).contains($0.count) })
        }
        for kind in HomeCardKind.allCases where !kind.isCombined { #expect(kind.splitRows == [[kind]]) }
    }

    @Test("every widget and card is in the default Home or the gallery")
    func everySingleWidgetReachable() {
        let all = Set(HomeCardKind.allCases)
        let reachable = Set(HomeLayout.standard.resolved(pro)[0].cards.map(\.kind))
            .union(HomeLayout.standard.gallery(pro))
        #expect(all == reachable)
    }

    @Test("round-trips through its stored text, with big widgets, settings and pages; writes format 4")
    func codingRoundTrip() {
        let layout = HomeLayout.standard.adding(.streak).settingBig(.streak, true).adding(.calories)
            .settingOptions(.calories, HomeWidgetOptions(showsRemaining: true))
            .addingPage(named: "אימונים").adding(.weightTrend, toPage: 1)
        let text = layout.encoded()
        #expect(text.contains("\"version\":4"))
        #expect(HomeLayout.decoded(text) == layout)
        #expect(HomeLayout.decoded(text).card(.streak)?.big == true)
        #expect(HomeLayout.decoded(text).card(.calories)?.options.showsRemaining == true)
    }

    @Test("the layout cache decodes a stored text once, and again only when it changes")
    func cache() {
        let cache = HomeLayoutCache()
        let text = widgetHome.encoded()
        for _ in 0..<50 { #expect(cache.layout(for: text) == widgetHome) }
        #expect(cache.decodeCount == 1)
        #expect(cache.layout(for: "") == .standard)
        #expect(cache.layout(for: text) == widgetHome)
        #expect(cache.decodeCount == 3)
    }

    @Test("a layout chosen in this format that happens to match an earlier default is kept")
    func chosenSplitKept() {
        #expect(HomeLayout.decoded(widgetHome.encoded()) == widgetHome)
    }

    @Test("missing or damaged text reads as the default Home")
    func damagedText() {
        #expect(HomeLayout.decoded(nil) == .standard)
        #expect(HomeLayout.decoded("") == .standard)
        #expect(HomeLayout.decoded("{not json") == .standard)
        #expect(HomeLayout.decoded(#"{"version":2,"pages":"x"}"#) == .standard)
    }

    @Test("unknown ids are skipped but kept; unknown settings read as the defaults")
    func unknownIds() {
        let layout = decode(#"{"version":2,"pages":[{"rows":[{"cards":[{"kind":"futureCard"},{"kind":"steps","options":{"x":1}}]}]}]}"#)
        #expect(rows(layout) == [["futureCard", "steps"]])
        #expect(shown(layout) == [[.steps]])
        #expect(layout.card(.steps)?.options == .standard)
        #expect(HomeLayout.decoded(layout.encoded()) == layout)
    }

    @Test("a damaged layout is repaired: duplicates, a big widget sharing a row, empty rows, pages, names")
    func sanitize() {
        let long = String(repeating: "א", count: 40)
        let layout = HomeLayout(pages: [
            HomePage(name: "  " + long + " ", rows: [
                HomeRow([HomeCard(.steps), HomeCard(.water, big: true), HomeCard(.fat)]),
                HomeRow([]),
                HomeRow(kinds: [.steps, .protein]),
            ]),
            HomePage(name: "   ", rows: [HomeRow(kinds: [.water])]),
            HomePage(rows: []), HomePage(rows: []),
        ])
        #expect(layout.pages.count == HomeLayout.maxPages)
        #expect(rows(layout) == [["steps"], ["water"], ["fat"], ["protein"]])
        #expect(layout.pages[0].name == String(repeating: "א", count: HomeLayout.maxPageNameLength))
        #expect(layout.pages[1].name == nil)
        #expect(layout.pages[1].rows.isEmpty)
        #expect(HomeLayout(pages: []).pages.count == 1)
    }
}

@Suite("Custom Home — format 1 migration")
struct HomeMigrationTests {
    @Test("format 1's default Home becomes exactly the new default Home")
    func standardMigrates() {
        let v1 = #"{"version":1,"pages":[{"cards":[{"kind":"nutrition","size":"medium"},{"kind":"schedule","size":"medium"},{"kind":"water","size":"medium"},{"kind":"fasting","size":"medium"},{"kind":"quickStats","size":"medium"},{"kind":"health","size":"medium"},{"kind":"insights","size":"medium"}]}]}"#
        #expect(decode(v1) == .standard)
    }

    @Test("small cards pair into rows of two, large becomes big, medium keeps a row; names and pages stay")
    func sizes() {
        let v1 = #"{"version":1,"pages":[{"name":"בית","cards":[{"kind":"steps","size":"small"},{"kind":"streak","size":"small"},{"kind":"stat.sleep","size":"small"},{"kind":"weightTrend","size":"large"},{"kind":"nextWorkout","size":"medium"},{"kind":"stat.weight","size":"small"}]},{"name":"עוד","cards":[{"kind":"quickLog","size":"medium"}]}]}"#
        let layout = decode(v1)
        #expect(rows(layout) == [["steps", "streak"], ["stat.sleep"], ["weightTrend"], ["nextWorkout"], ["stat.weight"]])
        #expect(layout.card(.weightTrend)?.big == true)
        #expect(layout.card(.steps)?.big == false)
        #expect(layout.pages.map(\.name) == ["בית", "עוד"])
        #expect(rows(layout, page: 1) == [["quickLog"]])
    }

    @Test("cards stay cards, each in its own row; only nutrition keeps big")
    func cardsStay() {
        let v1 = #"{"version":1,"pages":[{"cards":[{"kind":"macroRings","size":"large"},{"kind":"nutrition","size":"large"},{"kind":"health","size":"small"},{"kind":"steps","size":"small"}]}]}"#
        let layout = decode(v1)
        #expect(rows(layout) == [["macroRings"], ["nutrition"], ["health"], ["steps"]])
        #expect(layout.card(.nutrition)?.big == true)
        #expect(layout.card(.macroRings)?.big == false)
    }

    @Test("a format 1 layout without a version, an unknown id, and an unknown size still read")
    func lenient() {
        let layout = decode(#"{"pages":[{"cards":[{"kind":"futureCard","size":"huge"},{"kind":"steps","size":"huge"}]}]}"#)
        #expect(rows(layout) == [["futureCard"], ["steps"]])
    }

    @Test("preferences holding format 1 read as format 3, and saving writes format 4")
    func preferencesMigrate() {
        let defaults = TestDefaults.make()
        defaults.set(#"{"version":1,"pages":[{"cards":[{"kind":"streak","size":"large"}]}]}"#, forKey: Preferences.homeLayoutKey)
        let prefs = Preferences(defaults: defaults)
        #expect(rows(prefs.homeLayout) == [["streak"]])
        #expect(prefs.homeLayout.card(.streak)?.big == true)
        prefs.homeLayout = prefs.homeLayout
        #expect(defaults.string(forKey: Preferences.homeLayoutKey)?.contains("\"version\":4") == true)
    }
}

@Suite("Custom Home — nutrition card back (format 2 → 3)")
struct HomeNutritionFoldTests {
    private func v2(_ rows: String, page2: String? = nil) -> HomeLayout {
        let pages = page2.map { #"[{"rows":\#(rows)},{"rows":\#($0)}]"# } ?? #"[{"rows":\#(rows)}]"#
        return decode(#"{"version":2,"pages":\#(pages)}"#)
    }

    @Test("the default is the nutrition card on top, not the split widgets")
    func standardHasCard() {
        let first = HomeLayout.standard.pages[0].rows.map { $0.cards.map(\.kindId) }
        #expect(first.first == ["nutrition"])
        #expect(!first.flatMap { $0 }.contains("calories"))
        #expect(first.flatMap { $0 } == HomeLayout.standard.pages[0].cards.map(\.kindId))
    }

    @Test("format 2's untouched split rows fold back into the card, in place")
    func folds() {
        let layout = v2(#"[{"cards":[{"kind":"water"}]},{"cards":[{"kind":"calories"}]},{"cards":[{"kind":"protein"},{"kind":"carbs"},{"kind":"fat"}]},{"cards":[{"kind":"insights"}]}]"#)
        #expect(rows(layout) == [["water"], ["nutrition"], ["insights"]])
    }

    @Test("format 2's old default reads as the new default")
    func oldDefault() {
        let old = #"[{"cards":[{"kind":"calories"}]},{"cards":[{"kind":"protein"},{"kind":"carbs"},{"kind":"fat"}]},{"cards":[{"kind":"todaySchedule"}]},{"cards":[{"kind":"water"}]},{"cards":[{"kind":"fasting"}]},{"cards":[{"kind":"stat.workouts"},{"kind":"stat.sleep"},{"kind":"stat.weight"}]},{"cards":[{"kind":"steps"},{"kind":"activeEnergy"},{"kind":"heartRate"}]},{"cards":[{"kind":"insights"}]}]"#
        #expect(v2(old) == .standard)
    }

    @Test("every untouched earlier default reads as the original Home; reset brings it back")
    func earlierDefaults() {
        let nutritionDefault = #"[{"cards":[{"kind":"nutrition"}]},{"cards":[{"kind":"todaySchedule"}]},{"cards":[{"kind":"water"}]},{"cards":[{"kind":"fasting"}]},{"cards":[{"kind":"stat.workouts"},{"kind":"stat.sleep"},{"kind":"stat.weight"}]},{"cards":[{"kind":"steps"},{"kind":"activeEnergy"},{"kind":"heartRate"}]},{"cards":[{"kind":"insights"}]}]"#
        #expect(v2(nutritionDefault) == .standard)
        #expect(decode(#"{"version":3,"pages":[{"rows":\#(nutritionDefault)}]}"#) == .standard)
        // A second page means the user built something: kept.
        #expect(v2(nutritionDefault, page2: #"[{"cards":[{"kind":"streak"}]}]"#) != .standard)
        #expect(HomeLayout.decoded(nil) == .standard && HomeLayout.decoded("") == .standard)
    }

    @Test("format 1's water, fasting and insights were today's cards, and stay cards")
    func v1Cards() {
        let layout = decode(#"{"version":1,"pages":[{"cards":[{"kind":"insights","size":"medium"},{"kind":"water","size":"medium"},{"kind":"steps","size":"small"}]}]}"#)
        #expect(rows(layout) == [["card.insights"], ["card.water"], ["steps"]])
    }

    @Test("a layout the user changed stays as it is")
    func customisedStays() {
        let reordered = v2(#"[{"cards":[{"kind":"calories"}]},{"cards":[{"kind":"carbs"},{"kind":"protein"},{"kind":"fat"}]}]"#)
        #expect(rows(reordered) == [["calories"], ["carbs", "protein", "fat"]])
        let big = v2(#"[{"cards":[{"kind":"calories","big":true}]},{"cards":[{"kind":"protein"},{"kind":"carbs"},{"kind":"fat"}]}]"#)
        #expect(rows(big) == [["calories"], ["protein", "carbs", "fat"]])
        let settings = v2(#"[{"cards":[{"kind":"calories","options":{"showsRemaining":true}}]},{"cards":[{"kind":"protein"},{"kind":"carbs"},{"kind":"fat"}]}]"#)
        #expect(rows(settings).first == ["calories"])
        let apart = v2(#"[{"cards":[{"kind":"calories"}]},{"cards":[{"kind":"water"}]},{"cards":[{"kind":"protein"},{"kind":"carbs"},{"kind":"fat"}]}]"#)
        #expect(rows(apart) == [["calories"], ["water"], ["protein", "carbs", "fat"]])
        let onPage2 = v2(#"[{"cards":[{"kind":"water"}]}]"#, page2: #"[{"cards":[{"kind":"calories"}]},{"cards":[{"kind":"protein"},{"kind":"carbs"},{"kind":"fat"}]}]"#)
        #expect(rows(onPage2, page: 1) == [["calories"], ["protein", "carbs", "fat"]])
    }

    @Test("format 3 never folds again: a user who chose the split widgets keeps them")
    func noRefold() {
        let split = layout([[.calories], [.protein, .carbs, .fat]])
        #expect(HomeLayout.decoded(split.encoded()) == split)
    }

    @Test("the single widgets can sit next to the card or replace it")
    func alongside() {
        let both = HomeLayout.standard.adding(.protein)
        #expect(rows(both).first == ["nutrition"] && rows(both).last == ["protein"])
        let instead = HomeLayout.standard.removing(.nutrition).adding(.calories)
        #expect(!instead.contains(.nutrition) && instead.contains(.calories))
    }
}

@Suite("Custom Home — what shows")
struct HomeVisibilityTests {
    @Test("a hidden area's widgets leave Home and the gallery; the rest of the row grows; they come back in place")
    func areaHidden() {
        let context = noSleepContext()
        let home = widgetHome
        #expect(shown(home, context).contains([.workoutsStat, .weightStat]))
        #expect(!home.gallery(context).contains(.lastNightSleep))
        #expect(shown(home, pro).contains([.workoutsStat, .sleepStat, .weightStat]))
    }

    @Test("a page whose widgets are all hidden by What to show is told apart from an empty one")
    func allHidden() {
        let sleepOnly = layout([[.sleepStat, .lastNightSleep]]).addingPage()
        #expect(sleepOnly.hidesEverything(onPage: 0, noSleepContext()))
        #expect(sleepOnly.resolved(noSleepContext())[0].isEmpty)
        #expect(!sleepOnly.hidesEverything(onPage: 0, pro))
        #expect(!sleepOnly.hidesEverything(onPage: 1, noSleepContext()))   // truly empty
        #expect(!sleepOnly.hidesEverything(onPage: 5, pro))
    }

    @Test("each widget hides with exactly its own area")
    func areaPerKind() {
        let expected: [HomeCardKind: AppArea] = [
            .nutrition: .meals, .macroRings: .meals, .calories: .meals, .protein: .meals, .carbs: .meals, .fat: .meals,
            .schedule: .schedule, .todaySchedule: .schedule, .insights: .insights, .insightsCard: .insights,
            .workoutsStat: .workouts, .streak: .workouts, .nextWorkout: .workouts,
            .sleepStat: .sleep, .lastNightSleep: .sleep, .weightStat: .bodyWeight, .weightTrend: .bodyWeight,
        ]
        for kind in HomeCardKind.allCases {
            for area in AppArea.allCases {
                let ctx = HomeContext(areas: AreaChoices(hidden: [area]), pro: .allOn, waterBuiltIn: true)
                let hidden = ctx.availability(kind) == .hidden
                #expect(hidden == (expected[kind] == area), "\(kind) with \(area) off")
            }
        }
    }

    @Test("water and fasting follow the user's own switches: hidden, kept, back in place")
    func userSwitches() {
        let off = HomeContext(areas: .allOn, pro: ProFeatures(enabled: [.fasting]), waterBuiltIn: true,
                              waterShown: false, fastingShown: false)
        #expect(off.availability(.water) == .hidden)
        #expect(off.availability(.fasting) == .hidden)
        let home = widgetHome
        #expect(!shown(home, off).flatMap { $0 }.contains(.water))
        #expect(!home.gallery(off).contains(.water))
        #expect(home.contains(.water) && home.contains(.fasting))
        #expect(shown(home, free)[3] == [.water])
    }

    @Test("cards are offered in the gallery next to the single widgets, and always draw alone in their row")
    func cardsSelectable() {
        let home = layout([[.steps, .macroRings, .streak]])
        #expect(shown(home, pro) == [[.steps], [.macroRings], [.streak]])
        let gallery = home.gallery(pro)
        #expect(gallery.contains(.schedule) && gallery.contains(.quickStats) && gallery.contains(.health))
        #expect(gallery.contains(.calories) && gallery.contains(.protein))
        #expect(!HomeLayout.standard.gallery(pro).contains(.nutrition))
        #expect(HomeLayout.standard.gallery(pro).contains(.calories))
    }

    @Test("water shows only once built in; fasting with Pro, locked with its badge, else hidden")
    func featureGates() {
        let noWater = HomeContext(areas: .allOn, pro: ProFeatures(enabled: []), waterBuiltIn: false)
        #expect(noWater.availability(.water) == .hidden)
        #expect(free.availability(.fasting) == .hidden)
        #expect(pro.availability(.fasting) == .available)
        let locked = HomeContext(areas: .allOn, pro: ProFeatures.resolved(hasPro: false, subscriptionEnabled: true,
                                                                            flags: [.fasting]))
        #expect(locked.availability(.fasting) == .locked(.fasting))
        let row = widgetHome.resolved(locked)[0].rows.first { $0.cards.first?.kind == .fasting }
        #expect(row?.cards.first?.locked == .fasting)
    }

    @Test("free: rows, widths and big work; only the first page and no settings. Pro: everything")
    func freeVsPro() {
        let home = widgetHome.settingBig(.water, true).adding(.calories)
            .settingOptions(.calories, HomeWidgetOptions(showsRemaining: true))
            .addingPage().adding(.streak, toPage: 1)
        let freePages = home.resolved(free)
        #expect(freePages.count == 1)
        #expect(freePages[0].cards.first { $0.kind == .water }?.big == true)
        #expect(freePages[0].cards.first { $0.kind == .calories }?.options == .standard)
        let proPages = home.resolved(pro)
        #expect(proPages.count == 2)
        #expect(proPages[0].cards.first { $0.kind == .calories }?.options.showsRemaining == true)
        #expect(shown(home, pro, page: 1) == [[.streak]])
    }

    @Test("a row never shows more than three; a big widget always alone; widths follow the count")
    func rowShape() {
        let crowded = HomeLayout(pages: [HomePage(rows: [HomeRow(kinds: [.steps, .streak, .fat, .protein])])])
        let drawn = crowded.resolved(pro)[0].rows
        #expect(drawn.map { $0.cards.map(\.kind) } == [[.steps, .streak, .fat], [.protein]])
        #expect(drawn.map(\.width) == [.third, .full])
        #expect(drawn.allSatisfy { $0.storedIndex == 0 })
        let pair = layout([[.steps, .streak]]).resolved(pro)[0].rows[0]
        #expect(pair.width == .half && !pair.big)
        let big = layout([[.steps]], big: [.steps]).resolved(pro)[0].rows[0]
        #expect(big.big && big.width == .full)
    }

    @Test("Home can draw rows without some widgets (the rest grow) and one per row at the largest text sizes")
    func drawnRows() {
        let page = widgetHome.resolved(pro)[0]
        let withoutHealth = page.rows(hiding: [.steps, .activeEnergy])
        #expect(withoutHealth.contains { $0.cards.map(\.kind) == [.heartRate] && $0.width == .full })
        #expect(!page.rows(hiding: [.steps, .activeEnergy, .heartRate]).contains { $0.cards.isEmpty })
        let single = page.rows(maxPerRow: 1)
        #expect(single.allSatisfy { $0.cards.count == 1 })
        #expect(single.flatMap(\.cards) == page.cards)
    }

    @Test("a widget on a hidden page is offered again and adding it moves it")
    func hiddenPageCard() {
        let home = HomeLayout.standard.addingPage().adding(.streak, toPage: 1)
        #expect(home.gallery(free).contains(.streak))
        #expect(!home.gallery(pro).contains(.streak))
        let moved = home.adding(.streak, toPage: 0)
        #expect(moved.pages[1].rows.isEmpty)
        #expect(rows(moved).last == ["streak"])
    }

    @Test("an empty Home is detected, also when only hidden widgets are left")
    func empty() {
        #expect(!HomeLayout.standard.isEmpty(pro))
        #expect(layout([]).isEmpty(pro))
        let onlyWater = layout([[.water]])
        let noWater = HomeContext(areas: .allOn, pro: ProFeatures(enabled: []), waterBuiltIn: false)
        #expect(onlyWater.isEmpty(noWater))
        #expect(!onlyWater.isEmpty(free))
    }
}

@Suite("Custom Home — row packing")
struct HomeRowPackingTests {
    @Test("add puts a widget in a new row at the end; adding it twice keeps one copy")
    func add() {
        let home = layout([[.steps]]).adding(.streak)
        #expect(rows(home) == [["steps"], ["streak"]])
        #expect(rows(home.adding(.steps)) == [["streak"], ["steps"]])
        #expect(rows(home.adding(.water, big: true)).last == ["water"])
        #expect(home.adding(.water, big: true).card(.water)?.big == true)
    }

    @Test("remove: the rest of the row grows; an emptied row goes; removing what isn't there changes nothing")
    func remove() {
        let home = layout([[.steps, .streak, .fat], [.water]])
        let less = home.removing(.streak)
        #expect(rows(less) == [["steps", "fat"], ["water"]])
        #expect(less.resolved(pro)[0].rows[0].width == .half)
        #expect(rows(less.removing(.water)) == [["steps", "fat"]])
        #expect(home.removing(.insights) == home)
    }

    @Test("dropping onto a row of two adds the third: everyone shrinks to a third")
    func joinRow() {
        let home = layout([[.steps, .streak], [.water]])
        let joined = home.placing(.water, on: .card(.streak), pro)
        #expect(rows(joined) == [["steps", "water", "streak"]])
        #expect(joined.resolved(pro)[0].rows[0].width == .third)
    }

    @Test("dragging one out lets the rest grow to fill the row")
    func dragOut() {
        let home = layout([[.steps, .streak, .fat], [.water]])
        let moved = home.placing(.fat, on: .card(.water), pro)
        #expect(rows(moved) == [["steps", "streak"], ["fat", "water"]])
        #expect(moved.resolved(pro)[0].rows.map(\.width) == [.half, .half])
    }

    @Test("a card never shares a row: dropped onto a widget, or a widget onto it, it takes a row beside it")
    func cardsAlone() {
        let home = layout([[.nutrition], [.steps, .streak], [.water]])
        #expect(rows(home.placing(.water, on: .card(.nutrition), pro)) == [["water"], ["nutrition"], ["steps", "streak"]])
        #expect(rows(home.placing(.nutrition, on: .card(.streak), pro)) == [["steps", "streak"], ["nutrition"], ["water"]])
        #expect(home.joiningRowAbove(.steps, pro) == home)
        #expect(rows(layout([[.steps], [.health]]).joiningRowAbove(.health, pro)) == [["steps"], ["health"]])
        #expect(home.settingBig(.nutrition, true).card(.nutrition)?.big == true)
        let health = layout([[.health]])
        #expect(health.settingBig(.health, true) == health)
        #expect(!HomeCardKind.health.canBeBig && HomeCardKind.nutrition.canBeBig && HomeCardKind.steps.canBeBig)
    }

    @Test("VoiceOver join the row above: goes to its end and shrinks it; a full row or the first row can't")
    func joinRowAbove() {
        let home = layout([[.steps, .streak], [.water, .fat], [.protein, .carbs, .calories], [.insights]])
        #expect(rows(home.joiningRowAbove(.fat, pro)) == [["steps", "streak", "fat"], ["water"],
                                                          ["protein", "carbs", "calories"], ["insights"]])
        #expect(home.joiningRowAbove(.insights, pro) == home)
        #expect(home.joiningRowAbove(.steps, pro) == home)
        let big = layout([[.steps]], big: [.steps]).adding(.water)
        let joined = big.joiningRowAbove(.water, pro)
        #expect(rows(joined) == [["steps", "water"]])
        #expect(joined.card(.steps)?.big == false)
    }

    @Test("VoiceOver own row: leaves a shared row for a row just below; alone already, nothing changes")
    func ownRow() {
        let home = layout([[.steps, .streak, .fat], [.water]])
        #expect(rows(home.inOwnRow(.streak, pro)) == [["steps", "fat"], ["streak"], ["water"]])
        #expect(home.inOwnRow(.water, pro) == home)
    }

    @Test("a fourth widget can't join a full row: it gets a new row just below")
    func fullRow() {
        let home = layout([[.steps, .streak, .fat], [.water], [.protein]])
        let moved = home.placing(.protein, on: .card(.streak), pro)
        #expect(rows(moved) == [["steps", "streak", "fat"], ["protein"], ["water"]])
    }

    @Test("hidden widgets don't take room in a row")
    func hiddenDoesNotCount() {
        let noSleep = noSleepContext()
        let home = layout([[.steps, .streak, .sleepStat], [.fat]])
        let moved = home.placing(.fat, on: .card(.streak), noSleep)
        #expect(rows(moved) == [["steps", "fat", "streak", "stat.sleep"]])
        #expect(shown(moved, noSleep) == [[.steps, .fat, .streak]])
        // With sleep back, four show: the drawn rows still hold at most three.
        #expect(shown(moved, pro) == [[.steps, .fat, .streak], [.sleepStat]])
    }

    @Test("within a row a drop swaps order, both ways")
    func reorderInRow() {
        let home = layout([[.steps, .streak, .fat]])
        #expect(rows(home.placing(.steps, on: .card(.fat), pro)) == [["streak", "fat", "steps"]])
        #expect(rows(home.placing(.fat, on: .card(.steps), pro)) == [["fat", "steps", "streak"]])
        #expect(rows(home.placing(.steps, on: .card(.streak), pro)) == [["streak", "steps", "fat"]])
        #expect(home.placing(.steps, on: .card(.steps), pro) == home)
    }

    @Test("dropping between rows makes a new row there; next to its own lone row it changes nothing")
    func newRow() {
        let home = layout([[.steps, .streak], [.water], [.fat]])
        #expect(rows(home.placing(.streak, on: .newRow(page: 0, row: 0), pro)) == [["streak"], ["steps"], ["water"], ["fat"]])
        #expect(rows(home.placing(.steps, on: .newRow(page: 0, row: 3), pro)) == [["streak"], ["water"], ["fat"], ["steps"]])
        #expect(rows(home.placing(.fat, on: .newRow(page: 0, row: 1), pro)) == [["steps", "streak"], ["fat"], ["water"]])
        #expect(home.placing(.water, on: .newRow(page: 0, row: 1), pro) == home)
        #expect(home.placing(.water, on: .newRow(page: 0, row: 2), pro) == home)
        #expect(home.placing(.water, on: .newRow(page: 5, row: 0), pro) == home)
    }

    @Test("big: alone at double height, splitting its row around it; regular again keeps its own row")
    func big() {
        let home = layout([[.steps, .streak, .fat]])
        let bigStreak = home.settingBig(.streak, true)
        #expect(rows(bigStreak) == [["steps"], ["streak"], ["fat"]])
        #expect(bigStreak.resolved(pro)[0].rows[1].big)
        let first = home.settingBig(.steps, true)
        #expect(rows(first) == [["steps"], ["streak", "fat"]])
        let back = bigStreak.settingBig(.streak, false)
        #expect(rows(back) == [["steps"], ["streak"], ["fat"]])
        #expect(back.card(.streak)?.big == false)
        #expect(home.settingBig(.steps, false) == home)
    }

    @Test("dropping onto a big widget's row turns it regular; a big widget dropped next to others turns regular")
    func bigTurnsRegular() {
        let home = layout([[.steps], [.water], [.fat, .protein]], big: [.steps, .water])
        let onBig = home.placing(.fat, on: .card(.steps), pro)
        #expect(rows(onBig) == [["fat", "steps"], ["water"], ["protein"]])
        #expect(onBig.card(.steps)?.big == false && onBig.card(.fat)?.big == false)
        let bigMoved = home.placing(.water, on: .card(.protein), pro)
        #expect(rows(bigMoved) == [["steps"], ["fat", "water", "protein"]])
        #expect(bigMoved.card(.water)?.big == false)
        let bigNewRow = home.placing(.water, on: .newRow(page: 0, row: 0), pro)
        #expect(bigNewRow.card(.water)?.big == true)
    }

    @Test("settings are stored per widget")
    func settings() {
        let home = widgetHome.settingOptions(.water, HomeWidgetOptions(showsRemaining: true, hidesTrend: true))
        #expect(home.card(.water)?.options == HomeWidgetOptions(showsRemaining: true, hidesTrend: true))
        #expect(home.settingOptions(.streak, .standard) == home)
    }

    @Test("Move up / Move down (VoiceOver): swap in a row, join the next row at its near edge, else a row of its own")
    func moveSteps() {
        let home = layout([[.steps, .streak], [.water], [.fat, .protein, .carbs]])
        #expect(rows(home.moving(.streak, by: -1, pro)) == [["streak", "steps"], ["water"], ["fat", "protein", "carbs"]])
        // Going up from a row's start: joins the row above at its end.
        #expect(rows(home.moving(.water, by: -1, pro)) == [["steps", "streak", "water"], ["fat", "protein", "carbs"]])
        // Going down from a row's end: joins the row below at its start.
        #expect(rows(home.moving(.streak, by: 1, pro)) == [["steps"], ["streak", "water"], ["fat", "protein", "carbs"]])
        // The row below is full: a row of its own beyond it.
        #expect(rows(home.moving(.water, by: 1, pro)) == [["steps", "streak"], ["fat", "protein", "carbs"], ["water"]])
        // The first widget, sharing the first row, can split off upwards; alone it can't move.
        #expect(rows(home.moving(.steps, by: -1, pro)) == [["steps"], ["streak"], ["water"], ["fat", "protein", "carbs"]])
        #expect(!layout([[.steps], [.water]]).canMove(.steps, by: -1, pro))
        #expect(!layout([[.steps], [.water]]).canMove(.water, by: 1, pro))
        #expect(home.canMove(.carbs, by: 1, pro))
    }

    @Test("Move steps over hidden widgets")
    func moveOverHidden() {
        let home = layout([[.steps, .sleepStat, .streak]])
        #expect(rows(home.moving(.streak, by: -1, noSleepContext())) == [["streak", "steps", "stat.sleep"]])
    }

    @Test("pages: at most three, rename, delete (never the first), move a widget across to a new row")
    func pages() {
        var home = widgetHome.addingPage(named: "ערב").addingPage()
        #expect(!home.canAddPage)
        #expect(home.addingPage() == home)
        home = home.renamingPage(1, to: "  שבוע  ")
        #expect(home.pages[1].name == "שבוע")
        #expect(home.renamingPage(1, to: " ").pages[1].name == nil)
        let moved = home.moving(.water, toPage: 2)
        #expect(rows(moved, page: 2) == [["water"]])
        #expect(!rows(moved).flatMap { $0 }.contains("water"))
        #expect(moved.moving(.water, toPage: 2) == moved)
        #expect(home.removingPage(0) == home)
        #expect(home.removingPage(2).pages.count == 2)
        let dropped = moved.placing(.steps, on: .newRow(page: 2, row: 0), pro)
        #expect(rows(dropped, page: 2) == [["steps"], ["water"]])
    }
}

@Suite("Custom Home — widget readings")
struct HomeWidgetReadingTests {
    private let noon = Date(timeIntervalSince1970: 1_781_870_400)   // 2026-06-19 12:00 UTC

    private func input(_ build: (inout HomeWidgetInputs) -> Void = { _ in }) -> HomeWidgetInputs {
        var i = HomeWidgetInputs(now: noon, hasProfile: true, kcal: 1240, protein: 80, carbs: 150, fat: 40,
                                 kcalGoal: 2000, proteinGoal: 120, carbsGoal: 220, fatGoal: 60,
                                 dailyKcal: [1800, 2100, 1240])
        build(&i)
        return i
    }

    @Test("intake: value, goal, progress, unit, trend; the week's caption in week mode; no profile says so")
    func intake() {
        let kcal = HomeWidgetReading.make(.calories, input())
        #expect(kcal.value == 1240 && kcal.goal == 2000 && kcal.unit == .kcal && kcal.caption == .today)
        #expect(kcal.progress == 0.62)
        #expect(kcal.hasTrend)
        #expect(HomeWidgetReading.make(.protein, input()).unit == .grams)
        #expect(HomeWidgetReading.make(.calories, input { $0.isWeek = true }).caption == .thisWeek)
        #expect(HomeWidgetReading.make(.fat, input { $0.hasProfile = false }).empty == .noProfile)
        #expect(HomeWidgetReading.make(.calories, input { $0.kcal = 2600 }).progress == 1)
    }

    @Test("settings: what's left to the goal (never below zero), and no trend")
    func options() {
        let left = HomeWidgetReading.make(.calories, input(), options: HomeWidgetOptions(showsRemaining: true))
        #expect(left.value == 760 && left.caption == .remainingToday)
        let over = HomeWidgetReading.make(.calories, input { $0.kcal = 2600 }, options: HomeWidgetOptions(showsRemaining: true))
        #expect(over.value == 0)
        let week = HomeWidgetReading.make(.protein, input { $0.isWeek = true }, options: HomeWidgetOptions(showsRemaining: true))
        #expect(week.caption == .remainingThisWeek)
        let streak = HomeWidgetReading.make(.streak, input { $0.streak = 4 }, options: HomeWidgetOptions(showsRemaining: true))
        #expect(streak.value == 4 && streak.caption == .inARow)
        #expect(!HomeWidgetReading.make(.calories, input(), options: HomeWidgetOptions(hidesTrend: true)).hasTrend)
    }

    @Test("water, plan, next workout and the fast timer")
    func dayThings() {
        #expect(HomeWidgetReading.make(.water, input()).empty == .noData)
        let water = HomeWidgetReading.make(.water, input { $0.waterGlasses = 3; $0.waterGoal = 8 })
        #expect(water.value == 3 && water.goal == 8 && water.unit == .glasses)
        #expect(HomeWidgetReading.make(.todaySchedule, input()).empty == .nothingPlanned)
        let plan = HomeWidgetReading.make(.todaySchedule, input { $0.todayDone = 2; $0.todayPlanned = 1 })
        #expect(plan.value == 2 && plan.goal == 3 && plan.caption == .doneToday)
        #expect(HomeWidgetReading.make(.nextWorkout, input()).empty == .nothingPlanned)
        let event = WidgetEvent(id: "e|2026-06-19", title: "רגליים", type: "workout", scheduledAt: noon.addingTimeInterval(3600))
        let next = HomeWidgetReading.make(.nextWorkout, input { $0.nextWorkout = event })
        #expect(next.text == "רגליים" && next.date == event.scheduledAt)
        #expect(HomeWidgetReading.make(.fasting, input()).empty == .notFasting)
        let fast = HomeWidgetReading.make(.fasting, input {
            $0.fastStartedAt = noon.addingTimeInterval(-(13 * 3600 + 42 * 60 + 30)); $0.fastTargetMinutes = 16 * 60
        })
        #expect(fast.value == 13 * 60 + 42 && fast.goal == 960 && fast.unit == .duration)
    }

    @Test("sleep: last night against the goal, or the week's average without one; last night's times")
    func sleep() {
        #expect(HomeWidgetReading.make(.sleepStat, input()).empty == .noData)
        let night = HomeWidgetReading.make(.sleepStat, input { $0.sleepHours = 7.46; $0.sleepGoalHours = 8 })
        #expect(night.value == 7.5 && night.goal == 8 && night.caption == .lastNight)
        let week = HomeWidgetReading.make(.sleepStat, input { $0.sleepHours = 6.9; $0.isWeek = true })
        #expect(week.goal == nil && week.caption == .weekAverage)
        let bed = noon.addingTimeInterval(-14 * 3600), wake = noon.addingTimeInterval(-6.5 * 3600)
        let last = HomeWidgetReading.make(.lastNightSleep, input { $0.lastNightStart = bed; $0.lastNightEnd = wake })
        #expect(last.value == 7.5 && last.date == bed && last.endDate == wake)
        #expect(HomeWidgetReading.make(.lastNightSleep, input { $0.lastNightStart = wake; $0.lastNightEnd = bed }).empty == .noData)
    }

    @Test("weight and its trend; Health widgets ask to connect, then show today's numbers")
    func weightAndHealth() {
        #expect(HomeWidgetReading.make(.weightStat, input()).empty == .noData)
        #expect(HomeWidgetReading.make(.weightTrend, input { $0.weightSeries = [80] }).empty == .noWeighIns)
        let trend = HomeWidgetReading.make(.weightTrend, input { $0.weightSeries = [80.2, 79.5, 79.1] })
        #expect(trend.value == 79.1 && trend.change == -1.1 && trend.caption == .change30Days)
        #expect(HomeWidgetReading.make(.steps, input { $0.steps = 4000 }).empty == .connectHealth)
        #expect(HomeWidgetReading.make(.steps, input { $0.healthConnected = true }).empty == .noData)
        let steps = HomeWidgetReading.make(.steps, input { $0.healthConnected = true; $0.steps = 6123 })
        #expect(steps.value == 6123 && steps.unit == .steps)
        #expect(HomeWidgetReading.make(.heartRate, input { $0.healthConnected = true; $0.heartRate = 61.6 }).value == 62)
        #expect(HomeWidgetReading.make(.insights, input()).empty == .noData)
        #expect(HomeWidgetReading.make(.insights, input { $0.insight = "ישנתם יותר" }).text == "ישנתם יותר")
    }

    @Test("no widget is ever an empty box: with no data at all each one has a value, a text or a message")
    func neverBlank() {
        let nothing = HomeWidgetInputs(now: noon)
        for kind in HomeCardKind.allCases where !kind.isCombined && kind != .quickLog {
            let r = HomeWidgetReading.make(kind, nothing)
            #expect(r.empty != nil || r.value != nil || r.text != nil, "\(kind)")
        }
    }

    @Test("the iOS widgets fill the same inputs from their snapshot")
    func fromSnapshot() {
        let snap = WidgetSnapshot(todayKcal: 900, kcalGoal: 2000, todayProtein: 50, proteinGoal: 120,
                                  workoutStreak: 3, updatedAt: noon, waterGlasses: 2, waterGoal: 8)
        let i = HomeWidgetInputs(snapshot: snap, now: noon)
        #expect(i.hasProfile && i.kcal == 900 && i.kcalGoal == 2000 && i.streak == 3 && i.waterGlasses == 2)
        #expect(HomeWidgetReading.make(.calories, i).progress == 0.45)
        #expect(HomeWidgetInputs(snapshot: WidgetSnapshot(updatedAt: noon), now: noon).waterGlasses == nil)
    }

    @Test("trend series: one value a day, oldest first, today last")
    func series() {
        let cal = Calendar.wellnessGregorian
        let today = LocalDate(noon, calendar: cal)
        let yesterday = today.adding(days: -1, calendar: cal)
        let meals = [
            Meal(id: "m1", date: today.intValue, name: "א", items: [MealItem(id: "i1", mealId: "m1", foodId: "f", amount: 1, kcal: 500, protein: 30, carbs: 40, fat: 10)]),
            Meal(id: "m2", date: yesterday.intValue, name: "ב", items: [MealItem(id: "i2", mealId: "m2", foodId: "f", amount: 1, kcal: 700, protein: 20, carbs: 90, fat: 25)]),
        ]
        let macros = HomeWidgetSeries.dailyMacros(meals, today: today, calendar: cal)
        #expect(macros.count == 7)
        #expect(macros.last?.kcal == 500 && macros[5].kcal == 700 && macros[0].kcal == 0)
        let sessions = [
            WorkoutSession(id: "s1", startedAt: noon, endedAt: noon.addingTimeInterval(3600)),
            WorkoutSession(id: "s2", startedAt: noon),
        ]
        #expect(HomeWidgetSeries.dailySessions(sessions, today: today, calendar: cal).last == 1)
        let night = SleepEntry(id: "n", startedAt: noon.addingTimeInterval(-14 * 3600), endedAt: noon.addingTimeInterval(-6 * 3600))
        let old = SleepEntry(id: "o", startedAt: noon.addingTimeInterval(-62 * 3600), endedAt: noon.addingTimeInterval(-54 * 3600))
        #expect(HomeWidgetSeries.dailySleep([night, old], today: today, calendar: cal).last == 8)
        #expect(HomeWidgetSeries.lastNight([old, night], now: noon)?.id == "n")
        #expect(HomeWidgetSeries.lastNight([old], now: noon) == nil)
    }
}

@Suite("Custom Home — storage and backup")
struct HomeStorageTests {
    @Test("preferences keep the layout; the default layout stores nothing")
    func preferences() {
        let defaults = TestDefaults.make()
        let prefs = Preferences(defaults: defaults)
        #expect(prefs.homeLayout == .standard)
        let custom = HomeLayout.standard.removing(.todaySchedule).adding(.streak)
        prefs.homeLayout = custom
        #expect(Preferences(defaults: defaults).homeLayout == custom)
        prefs.homeLayout = .standard
        #expect(defaults.object(forKey: Preferences.homeLayoutKey) == nil)
        defaults.set("garbage", forKey: Preferences.homeLayoutKey)
        #expect(prefs.homeLayout == .standard)
    }

    private func service(_ store: SwiftDataStore, _ prefs: Preferences) -> BackupService {
        BackupService(food: store, meal: store, mealTemplate: store, exercise: store,
                      workoutTemplate: store, workoutSession: store, sleep: store,
                      bodyWeight: store, event: store, profile: store, prefs: prefs)
    }

    @Test("the layout travels in the backup (format 1.12.0) and is removed by Delete Everything")
    func backup() async throws {
        #expect(BackupService.currentVersion == "1.12.0")
        let store = SwiftDataStore(modelContainer: try WellnessContainer.create(inMemory: true))
        let srcPrefs = Preferences(defaults: TestDefaults.make())
        let custom = HomeLayout.standard.settingBig(.water, true).addingPage(named: "אימונים").adding(.nextWorkout, toPage: 1)
        srcPrefs.homeLayout = custom
        let data = try await service(store, srcPrefs).exportToJSON()
        let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(root["version"] as? String == "1.12.0")

        let dstPrefs = Preferences(defaults: TestDefaults.make())
        try await service(store, dstPrefs).importFromJSON(data)
        #expect(dstPrefs.homeLayout == custom)

        dstPrefs.removeAll()
        #expect(dstPrefs.homeLayout == .standard)
    }

    @Test("a 1.11.0 backup with a format 1 layout restores it moved to rows")
    func formatOneBackup() async throws {
        let store = SwiftDataStore(modelContainer: try WellnessContainer.create(inMemory: true))
        let prefs = Preferences(defaults: TestDefaults.make())
        let v1 = #"{"version":1,"pages":[{"cards":[{"kind":"steps","size":"small"},{"kind":"streak","size":"small"}]}]}"#
        let old = try JSONSerialization.data(withJSONObject: [
            "version": "1.11.0", "data": ["preferences": [Preferences.homeLayoutKey: ["t": "s", "v": v1]]],
        ])
        try await service(store, prefs).importFromJSON(old)
        #expect(rows(prefs.homeLayout) == [["steps", "streak"]])
    }

    @Test("a working-branch backup (1.10.0, no layout) restores here and Home is the original Home")
    func workingBranchBackup() async throws {
        let store = SwiftDataStore(modelContainer: try WellnessContainer.create(inMemory: true))
        let prefs = Preferences(defaults: TestDefaults.make())
        let old = try JSONSerialization.data(withJSONObject: [
            "version": "1.10.0",
            "data": ["preferences": [
                "water_tracking_enabled": ["t": "b", "v": true],
                "fasting_shown": ["t": "b", "v": true],
            ]],
        ])
        try await service(store, prefs).importFromJSON(old)
        #expect(prefs.homeLayout == .standard)
        #expect(prefs.homeLayout == .classic)
    }

    @Test("a newer file restores: an unknown key, section and layout format are passed over, never fatal")
    func newerBackup() async throws {
        let store = SwiftDataStore(modelContainer: try WellnessContainer.create(inMemory: true))
        let prefs = Preferences(defaults: TestDefaults.make())
        let future = #"{"version":99,"pages":[{"rows":[{"cards":[{"kind":"steps"},{"kind":"someFutureWidget"}]}]}],"theme":"x"}"#
        let file = try JSONSerialization.data(withJSONObject: [
            "version": "1.99.0",
            "data": [
                "preferences": [
                    Preferences.homeLayoutKey: ["t": "s", "v": future],
                    "some_future_key": ["t": "s", "v": "x"],
                ],
                "someFutureSection": [["id": "a"]],
            ],
        ])
        try await service(store, prefs).importFromJSON(file)
        #expect(prefs.defaults.object(forKey: "some_future_key") == nil)
        // What this build knows of the newer layout is kept; the rest can't show.
        let drawn = prefs.homeLayout.resolved(pro).flatMap(\.cards).map(\.kind)
        #expect(drawn == [.steps])
    }

    @Test("a layout this build saves is plain JSON text under one preference key: an older reader skips it")
    func layoutIsOneKey() async throws {
        let store = SwiftDataStore(modelContainer: try WellnessContainer.create(inMemory: true))
        let prefs = Preferences(defaults: TestDefaults.make())
        prefs.homeLayout = widgetHome.addingPage(named: "שני")
        let data = try await service(store, prefs).exportToJSON()
        let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let body = try #require(root["data"] as? [String: Any])
        let saved = try #require(body["preferences"] as? [String: Any])
        let entry = try #require(saved[Preferences.homeLayoutKey] as? [String: Any])
        #expect(entry["t"] as? String == "s")
        #expect((entry["v"] as? String)?.contains("\"version\":4") == true)
        // Nothing else F6 adds to the file: the sections an older app reads are unchanged.
        #expect(root["version"] as? String == "1.12.0")
    }

    @Test("a 1.10.0 backup without a layout leaves Home as it is")
    func olderBackup() async throws {
        let store = SwiftDataStore(modelContainer: try WellnessContainer.create(inMemory: true))
        let prefs = Preferences(defaults: TestDefaults.make())
        let custom = HomeLayout.standard.removing(.insights)
        prefs.homeLayout = custom
        let old = try JSONSerialization.data(withJSONObject: ["version": "1.10.0", "data": ["preferences": [String: Any]()]])
        try await service(store, prefs).importFromJSON(old)
        #expect(prefs.homeLayout == custom)
    }
}
