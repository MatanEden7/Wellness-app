import Foundation
import SwiftData
import Testing
import WellnessModels
import WellnessTestSupport
@testable import WellnessPersistence
@testable import WellnessServices

// Custom Home (F6, FEATURE_BRIEFS §25): the pure layout model, its storage and backup.

private let free = HomeContext(areas: .allOn, pro: ProFeatures(enabled: []), waterBuiltIn: true)
private let pro = HomeContext(areas: .allOn, pro: ProFeatures(enabled: [.customHome, .fasting]), waterBuiltIn: true)

private func kinds(_ page: ResolvedHomePage) -> [HomeCardKind] { page.cards.map(\.kind) }
private func kinds(_ layout: HomeLayout, page: Int = 0) -> [String] { layout.pages[page].cards.map(\.kindId) }

@Suite("Custom Home — flags")
struct HomeFlagTests {
    @Test("both flags ship off and the free editor reads through LaterFeatures")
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
    @Test("the standard layout is today's Home in today's order, all medium, one page")
    func standardIsToday() {
        #expect(HomeLayout.standard.pages.count == 1)
        #expect(kinds(HomeLayout.standard) == ["nutrition", "schedule", "water", "fasting", "quickStats", "health", "insights"])
        #expect(HomeLayout.standard.pages[0].cards.allSatisfy { $0.size == .medium })
        #expect(HomeLayout.standard.isStandard)
    }

    @Test("kind ids are stable strings")
    func stableIds() {
        #expect(HomeCardKind.workoutsStat.rawValue == "stat.workouts")
        #expect(HomeCardKind.allCases.count == Set(HomeCardKind.allCases.map(\.rawValue)).count)
        for kind in HomeCardKind.allCases { #expect(kind.supportedSizes.contains(kind.naturalSize)) }
    }

    @Test("round-trips through its stored text")
    func codingRoundTrip() {
        let layout = HomeLayout.standard.adding(.streak).resizing(.streak, to: .small)
            .addingPage(named: "אימונים").adding(.weightTrend, toPage: 1).resizing(.weightTrend, to: .large)
        let text = layout.encoded()
        #expect(text.contains("\"version\":1"))
        #expect(HomeLayout.decoded(text) == layout)
    }

    @Test("missing or damaged text reads as the standard layout")
    func damagedText() {
        #expect(HomeLayout.decoded(nil) == .standard)
        #expect(HomeLayout.decoded("") == .standard)
        #expect(HomeLayout.decoded("{not json") == .standard)
        #expect(HomeLayout.decoded("[1,2]") == .standard)
    }

    @Test("unknown ids are skipped but kept; an unknown size reads as medium")
    func unknownIds() {
        let text = #"{"version":2,"pages":[{"cards":[{"kind":"hologram","size":"small"},{"kind":"streak","size":"giant"},{"kind":"steps","size":"small"}]}]}"#
        let layout = HomeLayout.decoded(text)
        #expect(kinds(layout) == ["hologram", "streak", "steps"])
        #expect(layout.pages[0].cards[1].size == .medium)
        #expect(kinds(layout.resolved(pro)[0]) == [.streak, .steps])
        // Still stored after a save: a newer app gets its card back.
        #expect(HomeLayout.decoded(layout.encoded()).pages[0].cards[0].kindId == "hologram")
    }

    @Test("a damaged layout is repaired: duplicates, too many pages, no page, long names")
    func sanitize() {
        let long = String(repeating: "א", count: 60)
        let layout = HomeLayout(pages: [
            HomePage(name: "  ", cards: [HomeCard(.steps), HomeCard(.steps, size: .small)]),
            HomePage(name: long, cards: [HomeCard(.steps), HomeCard(.streak)]),
            HomePage(cards: []), HomePage(cards: [HomeCard(.quickLog)]),
        ])
        #expect(layout.pages.count == HomeLayout.maxPages)
        #expect(kinds(layout, page: 0) == ["steps"])
        #expect(layout.pages[0].cards[0].size == .small || layout.pages[0].cards[0].size == HomeCardKind.steps.naturalSize)
        #expect(kinds(layout, page: 1) == ["streak"])
        #expect(layout.pages[0].name == nil)
        #expect(layout.pages[1].name?.count == HomeLayout.maxPageNameLength)
        #expect(!layout.contains(.quickLog))
        #expect(HomeLayout(pages: []).pages.count == 1)
    }
}

@Suite("Custom Home — what shows")
struct HomeVisibilityTests {
    @Test("a hidden area's cards leave Home and the gallery, and come back in place")
    func areasHideAndRestore() {
        let noMeals = HomeContext(areas: AreaChoices(hidden: [.meals, .schedule]), pro: ProFeatures(enabled: []), waterBuiltIn: true)
        let layout = HomeLayout.standard.adding(.macroRings)
        #expect(kinds(layout.resolved(noMeals)[0]) == [.water, .quickStats, .health, .insights])
        #expect(!layout.gallery(noMeals).contains(.macroRings))
        #expect(!layout.gallery(noMeals).contains(.nutrition))
        // The layout itself still has them, in their places.
        #expect(kinds(layout).prefix(2) == ["nutrition", "schedule"])
        #expect(kinds(layout.resolved(free)[0]).first == .nutrition)
    }

    @Test("each card hides with exactly its own area")
    func areaPerKind() {
        let expected: [HomeCardKind: AppArea] = [
            .nutrition: .meals, .macroRings: .meals, .schedule: .schedule, .insights: .insights,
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
        #expect(kinds(HomeLayout.standard.resolved(off)[0]) == [.nutrition, .schedule, .quickStats, .health, .insights])
        #expect(!HomeLayout.standard.gallery(off).contains(.water))
        #expect(HomeLayout.standard.contains(.water) && HomeLayout.standard.contains(.fasting))
        let on = HomeContext(areas: .allOn, pro: ProFeatures(enabled: [.fasting]), waterBuiltIn: true,
                             waterShown: true, fastingShown: true)
        #expect(kinds(HomeLayout.standard.resolved(on)[0]).prefix(4) == [.nutrition, .schedule, .water, .fasting])
        // Locked fasting still shows its Pro badge entry: the switch is only read once it is on.
        let locked = HomeContext(pro: ProFeatures(enabled: [], locked: [.fasting]), fastingShown: false)
        #expect(locked.availability(.fasting) == .locked(.fasting))
    }

    @Test("the stat row hides only when all three of its areas are off")
    func quickStats() {
        let ctx = HomeContext(areas: AreaChoices(hidden: [.workouts, .bodyWeight]), pro: .init(enabled: []))
        #expect(ctx.availability(.quickStats) == .available)
        let none = HomeContext(areas: AreaChoices(hidden: [.workouts, .sleep, .bodyWeight]), pro: .init(enabled: []))
        #expect(none.availability(.quickStats) == .hidden)
    }

    @Test("water shows only once built in; fasting with Pro, locked with its badge, else hidden")
    func featureCards() {
        #expect(HomeContext(waterBuiltIn: false).availability(.water) == .hidden)
        #expect(HomeContext(waterBuiltIn: true).availability(.water) == .available)
        #expect(HomeContext(pro: ProFeatures(enabled: [])).availability(.fasting) == .hidden)
        #expect(HomeContext(pro: ProFeatures(enabled: [.fasting])).availability(.fasting) == .available)
        let locked = HomeContext(pro: ProFeatures(enabled: [], locked: [.fasting]))
        #expect(locked.availability(.fasting) == .locked(.fasting))
        let card = HomeLayout.standard.resolved(locked)[0].cards.first { $0.kind == .fasting }
        #expect(card?.locked == .fasting)
        #expect(HomeLayout.standard.removing(.fasting).gallery(locked).contains(.fasting))
    }

    @Test("without Pro every card is medium and only the first page shows; with Pro all is back")
    func proLockedFallback() {
        let layout = HomeLayout.standard.adding(.streak).resizing(.streak, to: .small)
            .addingPage(named: "אוכל").adding(.macroRings, toPage: 1).resizing(.macroRings, to: .large)
        let lockedPages = layout.resolved(free)
        #expect(lockedPages.count == 1)
        #expect(lockedPages[0].cards.allSatisfy { $0.size == .medium })
        // Nothing was lost.
        #expect(layout.pages.count == 2)
        let proPages = layout.resolved(pro)
        #expect(proPages.count == 2)
        #expect(proPages[0].cards.last == ResolvedHomeCard(kind: .streak, size: .small))
        #expect(proPages[1].cards == [ResolvedHomeCard(kind: .macroRings, size: .large)])
        #expect(proPages[1].name == "אוכל")
    }

    @Test("a card on a hidden page is offered again and adding it moves it")
    func hiddenPageCardMoves() {
        let layout = HomeLayout.standard.addingPage().adding(.streak, toPage: 1)
        #expect(layout.gallery(free).contains(.streak))
        #expect(!layout.gallery(pro).contains(.streak))
        let moved = layout.adding(.streak)
        #expect(kinds(moved).last == "streak")
        #expect(moved.pages[1].cards.isEmpty)
    }

    @Test("the gallery offers every free kind not on Home, in a stable order")
    func gallery() {
        let gallery = HomeLayout.standard.gallery(pro)
        #expect(gallery == [.workoutsStat, .sleepStat, .weightStat, .macroRings, .nextWorkout, .streak,
                            .lastNightSleep, .weightTrend, .steps, .quickLog])
        #expect(HomeLayout(pages: [HomePage(cards: [])]).gallery(free).count == HomeCardKind.allCases.count - 1) // no fasting
    }

    @Test("an empty Home is detected, also when only hidden cards are left")
    func emptyHome() {
        #expect(HomeLayout(pages: [HomePage(cards: [])]).isEmpty(free))
        let onlyMeals = HomeLayout(pages: [HomePage(cards: [HomeCard(.nutrition)])])
        #expect(!onlyMeals.isEmpty(free))
        let noMeals = HomeContext(areas: AreaChoices(hidden: [.meals]), pro: .init(enabled: []))
        #expect(onlyMeals.isEmpty(noMeals))
        #expect(!HomeLayout.standard.isEmpty(free))
    }
}

@Suite("Custom Home — editing")
struct HomeEditingTests {
    @Test("add puts a card at the end at its natural size; remove sends it back")
    func addRemove() {
        let added = HomeLayout.standard.adding(.weightTrend)
        #expect(added.pages[0].cards.last == HomeCard(.weightTrend, size: .medium))
        #expect(!added.gallery(free).contains(.weightTrend))
        let removed = added.removing(.weightTrend).removing(.schedule)
        #expect(!removed.contains(.weightTrend) && !removed.contains(.schedule))
        #expect(removed.gallery(free).contains(.schedule))
        #expect(HomeLayout.standard.adding(.steps, toPage: 5) == .standard)
    }

    @Test("adding a card twice keeps one copy")
    func noDuplicates() {
        let twice = HomeLayout.standard.adding(.steps).adding(.steps)
        #expect(kinds(twice).filter { $0 == "steps" }.count == 1)
    }

    @Test("sizes a card doesn't support are refused")
    func resize() {
        #expect(HomeLayout.standard.resizing(.nutrition, to: .small) == .standard)
        let small = HomeLayout.standard.adding(.steps).resizing(.steps, to: .small)
        #expect(small.pages[0].cards.last?.size == .small)
        #expect(small.resizing(.steps, to: .large) == small)
    }

    @Test("drag moves among the cards that show; hidden cards keep their slots")
    func moveKeepsHiddenSlots() {
        let noSchedule = HomeContext(areas: AreaChoices(hidden: [.schedule]), pro: .init(enabled: []), waterBuiltIn: true)
        // Shown: nutrition, water, quickStats, health, insights (fasting hidden: no Pro).
        let moved = HomeLayout.standard.moving(.insights, toVisibleIndex: 0, noSchedule)
        #expect(kinds(moved.resolved(noSchedule)[0]) == [.insights, .nutrition, .water, .quickStats, .health])
        // schedule (hidden) and fasting (hidden) are still at slots 1 and 3.
        #expect(kinds(moved)[1] == "schedule")
        #expect(kinds(moved)[3] == "fasting")
        // Out-of-range targets clamp.
        let last = HomeLayout.standard.moving(.nutrition, toVisibleIndex: 99, free)
        #expect(kinds(last.resolved(free)[0]).last == .nutrition)
        #expect(HomeLayout.standard.moving(.steps, toVisibleIndex: 0, free) == .standard)
    }

    @Test("Move up / Move down step over hidden cards and stop at the ends")
    func stepMoves() {
        let ctx = HomeContext(areas: AreaChoices(hidden: [.schedule]), pro: .init(enabled: []), waterBuiltIn: true)
        let down = HomeLayout.standard.moving(.nutrition, by: 1, ctx)
        #expect(kinds(down.resolved(ctx)[0]).prefix(2) == [.water, .nutrition])
        #expect(!HomeLayout.standard.canMove(.nutrition, by: -1, ctx))
        #expect(HomeLayout.standard.canMove(.nutrition, by: 1, ctx))
        #expect(!HomeLayout.standard.canMove(.insights, by: 1, ctx))
        #expect(!HomeLayout.standard.canMove(.schedule, by: 1, ctx)) // hidden: no actions
        #expect(HomeLayout.standard.moving(.nutrition, by: -1, ctx) == .standard)
    }

    @Test("pages: at most three, rename, delete (never the first), move a card across")
    func pages() {
        var layout = HomeLayout.standard
        layout = layout.addingPage(named: " אימונים ").addingPage().addingPage()
        #expect(layout.pages.count == 3 && !layout.canAddPage)
        #expect(layout.pages[1].name == "אימונים")
        layout = layout.renamingPage(1, to: "אוכל").renamingPage(2, to: "   ")
        #expect(layout.pages[1].name == "אוכל" && layout.pages[2].name == nil)
        layout = layout.moving(.insights, toPage: 2)
        #expect(kinds(layout, page: 2) == ["insights"])
        #expect(!kinds(layout).contains("insights"))
        #expect(layout.removingPage(0) == layout)
        let fewer = layout.removingPage(2)
        #expect(fewer.pages.count == 2 && !fewer.contains(.insights))
        #expect(fewer.gallery(pro).contains(.insights))
    }
}

@Suite("Custom Home — grid")
struct HomeGridTests {
    private func page(_ cards: [(HomeCardKind, HomeCardSize)]) -> ResolvedHomePage {
        ResolvedHomePage(index: 0, name: nil, cards: cards.map { ResolvedHomeCard(kind: $0.0, size: $0.1) })
    }

    @Test("small cards pair up in order; a full card breaks the pair")
    func pairs() {
        let p = page([(.streak, .small), (.steps, .small), (.sleepStat, .small), (.nutrition, .medium),
                      (.weightTrend, .large), (.workoutsStat, .small)])
        let rows = p.rows()
        #expect(rows.count == 5)
        #expect(rows[0].cards.map(\.kind) == [.streak, .steps])
        #expect(rows[1].cards.map(\.kind) == [.sleepStat])
        #expect(rows[2] == .full(ResolvedHomeCard(kind: .nutrition, size: .medium)))
        #expect(rows[3].cards.map(\.kind) == [.weightTrend])
        #expect(rows[4] == .pair(ResolvedHomeCard(kind: .workoutsStat, size: .small), nil))
        #expect(Set(rows.map(\.id)).count == rows.count)
    }

    @Test("the largest text sizes draw small cards full width")
    func collapse() {
        let p = page([(.streak, .small), (.steps, .small)])
        #expect(p.rows(collapseSmall: true).count == 2)
        #expect(p.rows(collapseSmall: true).allSatisfy { if case .full = $0 { true } else { false } })
    }
}

@Suite("Custom Home — storage and backup")
struct HomeStorageTests {
    @Test("preferences keep the layout; the standard layout stores nothing")
    func preferences() {
        let defaults = TestDefaults.make()
        let prefs = Preferences(defaults: defaults)
        #expect(prefs.homeLayout == .standard)
        let custom = HomeLayout.standard.removing(.schedule).adding(.streak)
        prefs.homeLayout = custom
        #expect(Preferences(defaults: defaults).homeLayout == custom)
        prefs.homeLayout = .standard
        #expect(defaults.object(forKey: Preferences.homeLayoutKey) == nil)
        defaults.set("garbage", forKey: Preferences.homeLayoutKey)
        #expect(prefs.homeLayout == .standard)
    }

    @Test("the layout travels in the backup (format 1.11.0) and is removed by Delete Everything")
    func backup() async throws {
        #expect(BackupService.currentVersion == "1.11.0")
        let store = SwiftDataStore(modelContainer: try WellnessContainer.create(inMemory: true))
        let srcPrefs = Preferences(defaults: TestDefaults.make())
        let custom = HomeLayout.standard.addingPage(named: "אימונים").adding(.nextWorkout, toPage: 1)
        srcPrefs.homeLayout = custom
        func service(_ prefs: Preferences) -> BackupService {
            BackupService(food: store, meal: store, mealTemplate: store, exercise: store,
                          workoutTemplate: store, workoutSession: store, sleep: store,
                          bodyWeight: store, event: store, profile: store, prefs: prefs)
        }
        let data = try await service(srcPrefs).exportToJSON()
        let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(root["version"] as? String == "1.11.0")

        let dstPrefs = Preferences(defaults: TestDefaults.make())
        try await service(dstPrefs).importFromJSON(data)
        #expect(dstPrefs.homeLayout == custom)

        dstPrefs.removeAll()
        #expect(dstPrefs.homeLayout == .standard)
    }

    @Test("a 1.10.0 backup without a layout leaves Home as it is")
    func olderBackup() async throws {
        let store = SwiftDataStore(modelContainer: try WellnessContainer.create(inMemory: true))
        let prefs = Preferences(defaults: TestDefaults.make())
        let custom = HomeLayout.standard.removing(.insights)
        prefs.homeLayout = custom
        let service = BackupService(food: store, meal: store, mealTemplate: store, exercise: store,
                                    workoutTemplate: store, workoutSession: store, sleep: store,
                                    bodyWeight: store, event: store, profile: store, prefs: prefs)
        let old = try JSONSerialization.data(withJSONObject: ["version": "1.10.0", "data": ["preferences": [String: Any]()]])
        try await service.importFromJSON(old)
        #expect(prefs.homeLayout == custom)
    }
}
