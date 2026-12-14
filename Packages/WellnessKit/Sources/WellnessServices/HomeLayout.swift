import Foundation

// Custom Home (F6, `docs/FEATURE_BRIEFS.md` §25): the user's own arrangement of
// Home widgets. Pure values: every "what shows where" question the Dashboard asks is
// answered here, so it is unit-tested in one place. Stored as JSON in preferences
// (`Preferences.homeLayout`), never in SwiftData (the schema stays V5).
//
// Format 2 (this one): pages → rows → widgets. A row holds 1–3 widgets that share
// its width (1 = full, 2 = halves, 3 = thirds); a big widget sits alone in its row at
// double height. Format 1 (pages → cards with small/medium/large) is read and moved
// to format 2 on the fly (`HomeLayout.migrated(v1:)`).

/// A card size of format 1. Read only to migrate old layouts (nothing draws sizes).
enum HomeCardSize: String, Codable, CaseIterable, Sendable, Hashable {
    case small, medium, large
}

/// Every widget Home can show. The raw value is the stable id written to the stored
/// layout: never rename one. A newer app may add cases; an older app reading that
/// layout skips ids it doesn't know (`HomeLayout.resolved`) and keeps them stored.
public enum HomeCardKind: String, CaseIterable, Sendable, Hashable, Codable {
    // One metric each (format 2).
    case calories, protein, carbs, fat
    case water
    /// Today's plan: done of planned.
    case todaySchedule
    case nextWorkout
    /// The fast timer (Pro F5).
    case fasting
    /// Sessions in the shown range.
    case workoutsStat = "stat.workouts"
    case streak
    /// Last night's hours (day) or the week's average (week).
    case sleepStat = "stat.sleep"
    /// Last night: hours, bedtime and wake-up.
    case lastNightSleep
    case weightStat = "stat.weight"
    case weightTrend
    case steps, activeEnergy, heartRate
    case insights
    /// One-tap logging buttons.
    case quickLog

    // Cards: today's Home cards, each bundling several metrics. Chosen in the gallery
    // like widgets, always full width (alone in their row).
    /// Calories and the protein / carbs / fat bars, with the target suggestion — the
    /// default top of Home.
    case nutrition
    /// Today's schedule: done and planned counts.
    case schedule
    /// Sessions, sleep and body weight in one row.
    case quickStats
    /// Apple Health activity, or the offer to connect.
    case health
    /// Four macro rings.
    case macroRings
    /// Today's water card (glasses with + / −), as Home has always drawn it.
    case waterCard = "card.water"
    /// Today's intermittent-fasting card (Pro F5), as Home has always drawn it.
    case fastingCard = "card.fasting"
    /// Today's insights section, as Home has always drawn it.
    case insightsCard = "card.insights"

    /// A card that bundles several metrics (today's Home cards): full width, alone in
    /// its row, drawn with its classic view.
    public var isCombined: Bool {
        switch self {
        case .nutrition, .schedule, .quickStats, .health, .macroRings, .waterCard, .fastingCard, .insightsCard: true
        default: false
        }
    }

    /// The single widgets that show the same numbers as a card, in rows (the gallery's
    /// "instead of the card" choices; the format 2 → 3 step folds them back). Single
    /// widgets split into themselves.
    public var splitRows: [[HomeCardKind]] {
        switch self {
        case .nutrition, .macroRings: [[.calories], [.protein, .carbs, .fat]]
        case .schedule: [[.todaySchedule]]
        case .waterCard: [[.water]]
        case .fastingCard: [[.fasting]]
        case .insightsCard: [[.insights]]
        case .quickStats: [[.workoutsStat, .sleepStat, .weightStat]]
        case .health: [[.steps, .activeEnergy, .heartRate]]
        default: [[self]]
        }
    }

    /// The "What to show" areas (§22) this widget is about; hidden when any is off.
    /// Widgets about no single area (Health, quick log) have none.
    public var areas: Set<AppArea> {
        switch self {
        case .nutrition, .macroRings, .calories, .protein, .carbs, .fat: [.meals]
        case .schedule, .todaySchedule: [.schedule]
        case .workoutsStat, .streak, .nextWorkout: [.workouts]
        case .sleepStat, .lastNightSleep: [.sleep]
        case .weightStat, .weightTrend: [.bodyWeight]
        case .insights, .insightsCard: [.insights]
        case .water, .fasting, .waterCard, .fastingCard, .quickStats, .health, .steps, .activeEnergy, .heartRate, .quickLog: []
        }
    }

    /// The tint family of its icon and accent.
    public var category: HomeWidgetCategory {
        switch self {
        case .calories, .nutrition, .macroRings: .calories
        case .protein: .protein
        case .carbs: .carbs
        case .fat: .fat
        case .water, .waterCard: .water
        case .todaySchedule, .schedule: .schedule
        case .nextWorkout, .workoutsStat, .streak, .quickStats: .workouts
        case .fasting, .fastingCard: .fasting
        case .sleepStat, .lastNightSleep: .sleep
        case .weightStat, .weightTrend: .weight
        case .steps, .activeEnergy, .health: .activity
        case .heartRate: .heart
        case .insights, .insightsCard: .insights
        case .quickLog: .general
        }
    }

    /// Goal widgets: "show what's left" is a setting (Pro).
    public var supportsRemaining: Bool {
        switch self {
        case .calories, .protein, .carbs, .fat, .water: true
        default: false
        }
    }

    /// Widgets that draw a small trend line: "hide the trend" is a setting (Pro).
    public var supportsTrend: Bool {
        switch self {
        case .calories, .protein, .carbs, .fat, .water, .workoutsStat, .sleepStat, .weightStat: true
        default: false
        }
    }

    /// Whether "Big" is offered: every single widget, and the nutrition card (big adds
    /// the macro rings under it). The other cards are already full-size.
    public var canBeBig: Bool { !isCombined || self == .nutrition }

    /// Whether the widget has settings at all (Pro).
    public var hasSettings: Bool { supportsRemaining || supportsTrend }

    /// Widgets that leave Home (outside edit mode) while they have nothing to show,
    /// as today's Health and insights cards do. Edit mode still shows them, with their
    /// message, so they can be moved or removed.
    public var hidesWhenEmpty: Bool {
        switch self {
        case .steps, .activeEnergy, .heartRate, .insights: true
        default: false
        }
    }
}

/// One widget placed on a page. A kind appears at most once in a whole layout, so the
/// kind is the widget's identity.
public struct HomeCard: Codable, Hashable, Sendable, Identifiable {
    /// The `HomeCardKind` raw value, kept as text so ids from a newer app survive.
    public var kindId: String
    /// Alone in its row at double height (free).
    public var big: Bool
    /// The widget's settings (Pro); kept while Pro is locked, used again once back.
    public var options: HomeWidgetOptions

    public var id: String { kindId }
    public var kind: HomeCardKind? { HomeCardKind(rawValue: kindId) }

    public init(_ kind: HomeCardKind, big: Bool = false, options: HomeWidgetOptions = .standard) {
        self.init(kindId: kind.rawValue, big: big, options: options)
    }

    public init(kindId: String, big: Bool = false, options: HomeWidgetOptions = .standard) {
        self.kindId = kindId
        self.big = big
        self.options = options
    }

    private enum CodingKeys: String, CodingKey { case kind, big, options }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kindId = try c.decode(String.self, forKey: .kind)
        big = (try? c.decode(Bool.self, forKey: .big)) ?? false
        options = (try? c.decode(HomeWidgetOptions.self, forKey: .options)) ?? .standard
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(kindId, forKey: .kind)
        if big { try c.encode(true, forKey: .big) }
        if options != .standard { try c.encode(options, forKey: .options) }
    }
}

/// One stored row: 1–3 widgets that show (hidden ones keep their place and don't
/// count), or one big widget.
public struct HomeRow: Codable, Hashable, Sendable {
    public var cards: [HomeCard]
    public init(_ cards: [HomeCard]) { self.cards = cards }
    public init(kinds: [HomeCardKind]) { self.cards = kinds.map { HomeCard($0) } }

    private enum CodingKeys: String, CodingKey { case cards }
}

/// One Home page. The first is "Today"; pages 2–3 are Pro (H4).
public struct HomePage: Codable, Hashable, Sendable {
    /// The user's name for the page; nil = the default ("Today", "Page 2", …).
    public var name: String?
    public var rows: [HomeRow]

    public init(name: String? = nil, rows: [HomeRow]) {
        self.name = name
        self.rows = rows
    }

    public var cards: [HomeCard] { rows.flatMap(\.cards) }

    /// A stored name trimmed to the length the UI allows; blank = nil.
    public static func cleanName(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : String(trimmed.prefix(HomeLayout.maxPageNameLength))
    }
}

/// What decides whether a widget can show right now: the "What to show" areas, the
/// Pro features, and the free features built ahead.
public struct HomeContext: Equatable, Sendable {
    public var areas: AreaChoices
    public var pro: ProFeatures
    /// Water tracking is built in (`LaterFeatures.waterTracking`).
    public var waterBuiltIn: Bool
    /// The user's water switch under "What to show" (`Preferences.waterTrackingEnabled`).
    public var waterShown: Bool
    /// The user's fasting switch under "What to show" (`Preferences.fastingShown`); read
    /// only while fasting is available.
    public var fastingShown: Bool
    public init(
        areas: AreaChoices = .allOn, pro: ProFeatures = .current, waterBuiltIn: Bool = false,
        waterShown: Bool = true, fastingShown: Bool = true
    ) {
        self.areas = areas
        self.pro = pro
        self.waterBuiltIn = waterBuiltIn
        self.waterShown = waterShown
        self.fastingShown = fastingShown
    }

    /// Whether a widget of `kind` may appear on Home and in the gallery.
    public func availability(_ kind: HomeCardKind) -> HomeCardAvailability {
        guard kind.areas.allSatisfy(areas.shows) else { return .hidden }
        switch kind {
        case .quickStats:
            return areas.workouts || areas.sleep || areas.bodyWeight ? .available : .hidden
        case .water, .waterCard:
            // Off under "What to show": the widget leaves Home (kept in the layout), so
            // it never draws as an empty slot.
            return waterBuiltIn && waterShown ? .available : .hidden
        case .fasting, .fastingCard:
            if pro.fasting { return fastingShown ? .available : .hidden }
            return pro.isLocked(.fasting) ? .locked(.fasting) : .hidden
        default:
            return .available
        }
    }

    /// Extra pages and per-widget settings (Pro, H4). Rows, widths and big are free.
    public var customHome: Bool { pro.customHome }
}

public enum HomeCardAvailability: Equatable, Sendable {
    case available
    /// Its Pro feature is on but the user has no Pro: the widget shows its Pro badge.
    case locked(ProFeature)
    /// Its area or feature is off: not on Home, not in the gallery; kept in the layout.
    case hidden
}

/// The width a widget gets from how many share its row.
public enum HomeWidgetWidth: Int, Sendable, Hashable, CaseIterable {
    case full = 1, half = 2, third = 3
}

/// A widget ready to draw.
public struct ResolvedHomeCard: Hashable, Sendable, Identifiable {
    public var kind: HomeCardKind
    public var big: Bool
    public var locked: ProFeature?
    /// The settings in force (standard while Pro is off).
    public var options: HomeWidgetOptions
    public var id: String { kind.rawValue }

    public init(kind: HomeCardKind, big: Bool = false, locked: ProFeature? = nil,
                options: HomeWidgetOptions = .standard) {
        self.kind = kind
        self.big = big
        self.locked = locked
        self.options = options
    }
}

/// A row as Home draws it.
public struct ResolvedHomeRow: Hashable, Sendable, Identifiable {
    /// The stored row it comes from (drop targets point there).
    public var storedIndex: Int
    public var cards: [ResolvedHomeCard]

    public init(storedIndex: Int, cards: [ResolvedHomeCard]) {
        self.storedIndex = storedIndex
        self.cards = cards
    }

    public var id: String { cards.map(\.id).joined(separator: "+") }
    public var big: Bool { cards.count == 1 && cards[0].big }
    public var width: HomeWidgetWidth { HomeWidgetWidth(rawValue: min(max(cards.count, 1), 3)) ?? .full }
}

/// A page as Home draws it.
public struct ResolvedHomePage: Hashable, Sendable {
    /// The page's index in the stored layout.
    public var index: Int
    public var name: String?
    public var rows: [ResolvedHomeRow]

    public init(index: Int, name: String?, rows: [ResolvedHomeRow]) {
        self.index = index
        self.name = name
        self.rows = rows
    }

    public var cards: [ResolvedHomeCard] { rows.flatMap(\.cards) }
    public var isEmpty: Bool { rows.isEmpty }

    /// The rows Home draws: `hiding` left out (the rest of their row grows to fill
    /// it), and at most `maxPerRow` side by side (the largest Dynamic Type sizes draw
    /// one per row).
    public func rows(hiding: Set<HomeCardKind> = [], maxPerRow: Int = 3) -> [ResolvedHomeRow] {
        let perRow = max(1, min(maxPerRow, 3))
        return rows.flatMap { row -> [ResolvedHomeRow] in
            let kept = row.cards.filter { !hiding.contains($0.kind) }
            return stride(from: 0, to: kept.count, by: perRow).map {
                ResolvedHomeRow(storedIndex: row.storedIndex, cards: Array(kept[$0..<min($0 + perRow, kept.count)]))
            }
        }
    }
}

/// Where a dragged widget lands.
public enum HomeDropTarget: Hashable, Sendable {
    /// On another widget: it joins that widget's row there (the row's widths shrink);
    /// a full row sends it to a new row below; a big widget turns regular.
    case card(HomeCardKind)
    /// Between rows: a new row of its own before stored row `row` of `page`
    /// (`row` = the page's row count: after the last).
    case newRow(page: Int, row: Int)
}

/// The user's Home: pages of rows of widgets. `standard` is the default Home.
public struct HomeLayout: Codable, Equatable, Sendable {
    public static let maxPages = 3
    public static let maxPageNameLength = 24
    /// Widgets side by side in one row.
    public static let maxPerRow = 3
    /// The stored format. 1 = cards with sizes (migrated on read); 2 = rows.
    /// 3: format 2's untouched split nutrition rows fold back into the card.
    /// 4: earlier builds' untouched defaults read as the original Home (only for
    /// formats 2–3, so a layout chosen since is never mistaken for one).
    public static let formatVersion = 4

    public private(set) var pages: [HomePage]

    public init(pages: [HomePage]) {
        self.pages = pages
        sanitize()
    }

    /// The default Home: the original Home, card for card (what Home was before
    /// Custom Home, and what "Reset" brings back). The single widgets are gallery
    /// choices.
    public static let standard = HomeLayout(pages: [HomePage(rows: [
        HomeRow(kinds: [.nutrition]), HomeRow(kinds: [.schedule]), HomeRow(kinds: [.waterCard]),
        HomeRow(kinds: [.fastingCard]), HomeRow(kinds: [.quickStats]), HomeRow(kinds: [.health]),
        HomeRow(kinds: [.insightsCard]),
    ])])

    /// The original Home, drawn while the editor is off (the same as `standard`).
    public static let classic = standard

    /// Defaults earlier builds stored (format 2's split widgets, then the nutrition
    /// card with split widgets): read as the original Home, since the user never
    /// chose them.
    static let earlierDefaults: [[[String]]] = [
        [["calories"], ["protein", "carbs", "fat"], ["todaySchedule"], ["water"], ["fasting"],
         ["stat.workouts", "stat.sleep", "stat.weight"], ["steps", "activeEnergy", "heartRate"], ["insights"]],
        [["nutrition"], ["todaySchedule"], ["water"], ["fasting"],
         ["stat.workouts", "stat.sleep", "stat.weight"], ["steps", "activeEnergy", "heartRate"], ["insights"]],
    ]

    /// Format 1's ids for today's cards (water, fasting and insights drew the old
    /// cards then).
    private static let v1CardIds: [String: HomeCardKind] = [
        "water": .waterCard, "fasting": .fastingCard, "insights": .insightsCard,
    ]

    public var isStandard: Bool { self == .standard }

    // MARK: Coding

    private enum CodingKeys: String, CodingKey { case version, pages }

    private struct V1Card: Decodable {
        var kind: String
        var size: String?
    }

    private struct V1Page: Decodable {
        var name: String?
        var cards: [V1Card]
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let version = (try? c.decode(Int.self, forKey: .version)) ?? 1
        if version >= 2 {
            pages = try c.decode([HomePage].self, forKey: .pages)
            let ids = pages.map { $0.rows.map { $0.cards.map(\.kindId) } }
            let untouched = pages.allSatisfy { $0.name == nil } && pages.flatMap(\.cards).allSatisfy { !$0.big && $0.options == .standard }
            if version < 4, untouched, ids.count == 1, Self.earlierDefaults.contains(ids[0]) {
                pages = Self.standard.pages
            } else if version == 2 {
                pages = Self.foldingNutrition(pages)
            }
        } else {
            let v1 = try c.decode([V1Page].self, forKey: .pages)
            let todaysHome = ["nutrition", "schedule", "water", "fasting", "quickStats", "health", "insights"]
            pages = v1.count == 1 && v1[0].cards.map(\.kind) == todaysHome
                ? Self.standard.pages : Self.migrated(v1: v1)
        }
        sanitize()
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(Self.formatVersion, forKey: .version)
        try c.encode(pages, forKey: .pages)
    }

    /// Format 2 → 3: format 2 split the nutrition card into a calories row and a
    /// protein · carbs · fat row. Where the first page still has those two rows exactly
    /// as they were made (adjacent, in that order, regular, default settings), they
    /// fold back into the card. Anything the user rearranged stays as it is.
    static func foldingNutrition(_ pages: [HomePage]) -> [HomePage] {
        guard var first = pages.first,
              !pages.contains(where: { $0.cards.contains { $0.kindId == HomeCardKind.nutrition.rawValue } })
        else { return pages }
        func untouched(_ row: HomeRow, _ kinds: [HomeCardKind]) -> Bool {
            row.cards.map(\.kindId) == kinds.map(\.rawValue)
                && row.cards.allSatisfy { !$0.big && $0.options == .standard }
        }
        for r in first.rows.indices.dropLast()
        where untouched(first.rows[r], [.calories]) && untouched(first.rows[r + 1], [.protein, .carbs, .fat]) {
            first.rows.replaceSubrange(r...(r + 1), with: [HomeRow(kinds: [.nutrition])])
            return [first] + pages.dropFirst()
        }
        return pages
    }

    /// Format 1 → 2: today's default Home becomes the default; otherwise cards stay
    /// cards (each in its own row); consecutive
    /// small cards share a row (as they did); a large card becomes big; everything
    /// else gets its own row. Unknown ids keep a row of their own.
    private static func migrated(v1 pages: [V1Page]) -> [HomePage] {
        pages.map { page in
            var rows: [HomeRow] = []
            var pending: [HomeCard] = []
            func flush() {
                if !pending.isEmpty { rows.append(HomeRow(pending)); pending = [] }
            }
            for card in page.cards {
                let size = card.size.flatMap(HomeCardSize.init(rawValue:)) ?? .medium
                guard let kind = Self.v1CardIds[card.kind] ?? HomeCardKind(rawValue: card.kind) else {
                    flush()
                    rows.append(HomeRow([HomeCard(kindId: card.kind)]))
                    continue
                }
                if kind.isCombined {
                    flush()
                    rows.append(HomeRow([HomeCard(kind, big: size == .large && kind.canBeBig)]))
                } else if size == .small {
                    pending.append(HomeCard(kind))
                    if pending.count == 2 { flush() }
                } else {
                    flush()
                    rows.append(HomeRow([HomeCard(kind, big: size == .large)]))
                }
            }
            flush()
            return HomePage(name: page.name, rows: rows)
        }
    }

    /// The layout as stored text.
    public func encoded() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(self) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    /// The stored text read back (format 1 moved to 2); missing, empty or damaged
    /// text = `standard`.
    public static func decoded(_ text: String?) -> HomeLayout {
        guard let text, !text.isEmpty, let data = text.data(using: .utf8),
              let layout = try? JSONDecoder().decode(HomeLayout.self, from: data)
        else { return .standard }
        return layout
    }

    /// At least one page, at most `maxPages`, each kind once (the first one wins), no
    /// empty rows, a big widget alone in its row, names trimmed. A hand-edited or
    /// damaged layout can't break Home.
    private mutating func sanitize() {
        var seen = Set<String>()
        pages = Array(pages.prefix(Self.maxPages)).map { page in
            var rows: [HomeRow] = []
            for row in page.rows {
                var pending: [HomeCard] = []
                for var card in row.cards where seen.insert(card.kindId).inserted {
                    if card.big, card.kind?.canBeBig == false { card.big = false }
                    if card.big || card.kind?.isCombined == true {
                        if !pending.isEmpty { rows.append(HomeRow(pending)); pending = [] }
                        rows.append(HomeRow([card]))
                    } else {
                        pending.append(card)
                    }
                }
                if !pending.isEmpty { rows.append(HomeRow(pending)) }
            }
            return HomePage(name: HomePage.cleanName(page.name), rows: rows)
        }
        if pages.isEmpty { pages = [HomePage(rows: [])] }
    }

    // MARK: What shows

    /// The pages Home shows: only the first without Pro (the others are kept, hidden).
    /// Each row has the widgets that can show (at most three; a big one alone).
    public func resolved(_ context: HomeContext) -> [ResolvedHomePage] {
        let count = context.customHome ? pages.count : 1
        return (0..<count).map { index in
            var rows: [ResolvedHomeRow] = []
            for (r, row) in pages[index].rows.enumerated() {
                var pending: [ResolvedHomeCard] = []
                func flush() {
                    if !pending.isEmpty { rows.append(ResolvedHomeRow(storedIndex: r, cards: pending)); pending = [] }
                }
                for card in row.cards {
                    guard let resolved = resolve(card, context) else { continue }
                    if resolved.big || resolved.kind.isCombined {
                        flush()
                        rows.append(ResolvedHomeRow(storedIndex: r, cards: [resolved]))
                    } else {
                        pending.append(resolved)
                        if pending.count == Self.maxPerRow { flush() }
                    }
                }
                flush()
            }
            return ResolvedHomePage(index: index, name: pages[index].name, rows: rows)
        }
    }

    private func resolve(_ card: HomeCard, _ context: HomeContext) -> ResolvedHomeCard? {
        guard let kind = card.kind else { return nil }       // unknown id: skipped, kept stored
        switch context.availability(kind) {
        case .hidden: return nil
        case .locked(let feature): return ResolvedHomeCard(kind: kind, big: false, locked: feature)
        case .available:
            return ResolvedHomeCard(kind: kind, big: card.big,
                                    options: context.customHome ? card.options : .standard)
        }
    }

    private func shows(_ card: HomeCard, _ context: HomeContext) -> Bool { resolve(card, context) != nil }

    /// The page has widgets, but "What to show" (or a switched-off feature) hides every
    /// one: Home says so rather than calling the page empty.
    public func hidesEverything(onPage page: Int, _ context: HomeContext) -> Bool {
        guard pages.indices.contains(page) else { return false }
        let cards = pages[page].cards
        return !cards.isEmpty && !cards.contains { shows($0, context) }
    }

    /// Whether Home would show no widget at all on any visible page.
    public func isEmpty(_ context: HomeContext) -> Bool {
        resolved(context).allSatisfy(\.isEmpty)
    }

    /// The widgets that can be added: available or locked, and not already on a page
    /// Home shows. A kind sitting on a hidden page (Pro off) can be added; adding
    /// moves it.
    public func gallery(_ context: HomeContext) -> [HomeCardKind] {
        let visibleCount = context.customHome ? pages.count : 1
        let placed = Set(pages.prefix(visibleCount).flatMap { $0.cards.map(\.kindId) })
        return HomeCardKind.allCases.filter {
            !placed.contains($0.rawValue) && context.availability($0) != .hidden
        }
    }

    public func contains(_ kind: HomeCardKind) -> Bool { locate(kind) != nil }

    public func card(_ kind: HomeCardKind) -> HomeCard? {
        locate(kind).map { pages[$0.page].rows[$0.row].cards[$0.index] }
    }

    // MARK: Editing

    /// Adds `kind` in a new row at the end of `page`. Already elsewhere: moved there.
    public func adding(_ kind: HomeCardKind, toPage page: Int = 0, big: Bool = false) -> HomeLayout {
        guard pages.indices.contains(page) else { return self }
        var copy = removing(kind)
        copy.pages[page].rows.append(HomeRow([HomeCard(kind, big: big)]))
        return copy
    }

    /// Takes `kind` off Home (it goes back to the gallery); the rest of its row grows.
    public func removing(_ kind: HomeCardKind) -> HomeLayout {
        guard let at = locate(kind) else { return self }
        var copy = self
        copy.remove(at)
        return copy
    }

    /// Big: alone in its own row at double height. The widgets before it stay in a
    /// row above, the ones after it go to a row below. Regular: back to a normal
    /// one-widget row (it doesn't rejoin others).
    public func settingBig(_ kind: HomeCardKind, _ big: Bool) -> HomeLayout {
        guard kind.canBeBig || !big, let at = locate(kind) else { return self }
        var copy = self
        var card = copy.pages[at.page].rows[at.row].cards[at.index]
        guard card.big != big else { return self }
        card.big = big
        let row = copy.pages[at.page].rows[at.row].cards
        let before = Array(row[..<at.index]), after = Array(row[(at.index + 1)...])
        let replacement = [before, [card], after].filter { !$0.isEmpty }.map(HomeRow.init)
        copy.pages[at.page].rows.replaceSubrange(at.row...at.row, with: replacement)
        return copy
    }

    /// Stores `kind`'s settings (Pro).
    public func settingOptions(_ kind: HomeCardKind, _ options: HomeWidgetOptions) -> HomeLayout {
        guard let at = locate(kind) else { return self }
        var copy = self
        copy.pages[at.page].rows[at.row].cards[at.index].options = options
        return copy
    }

    /// Drag and drop: `kind` lands on `target`.
    /// - on a widget in its own row: takes that widget's place (the two swap order);
    /// - on a widget in another row with room (fewer than three showing): joins it
    ///   there, and the row's widths shrink; a big widget there turns regular;
    /// - on a full row: a new row of its own just below;
    /// - between rows: a new row of its own there.
    /// Dropped next to others, a big widget turns regular.
    public func placing(_ kind: HomeCardKind, on target: HomeDropTarget, _ context: HomeContext) -> HomeLayout {
        guard let from = locate(kind) else { return self }
        switch target {
        case .newRow(let page, let row):
            return inNewRow(kind, from: from, page: page, row: row)
        case .card(let other):
            guard other != kind, let to = locate(other) else { return self }
            if to.page == from.page && to.row == from.row {
                var copy = self
                var cards = copy.pages[to.page].rows[to.row].cards
                let card = cards.remove(at: from.index)
                cards.insert(card, at: to.index)
                copy.pages[to.page].rows[to.row].cards = cards
                return copy
            }
            // A card never shares a row: dragged onto a widget, or a widget onto a
            // card, it takes a row of its own beside it (above when coming from below).
            if kind.isCombined || other.isCombined {
                let below = from.page != to.page || from.row < to.row
                return inNewRow(kind, from: from, page: to.page, row: below ? to.row + 1 : to.row)
            }
            let showing = pages[to.page].rows[to.row].cards.filter { shows($0, context) }.count
            guard showing < Self.maxPerRow else {
                return inNewRow(kind, from: from, page: to.page, row: to.row + 1)
            }
            var copy = self
            var card = pages[from.page].rows[from.row].cards[from.index]
            card.big = false
            for i in copy.pages[to.page].rows[to.row].cards.indices {
                copy.pages[to.page].rows[to.row].cards[i].big = false
            }
            copy.pages[to.page].rows[to.row].cards.insert(card, at: to.index)
            copy.remove(from)     // another row: `from` is unchanged by the insert
            return copy
        }
    }

    /// One step earlier (-1) or later (+1) among the widgets that show, in reading
    /// order: VoiceOver's Move up / Move down, the accessible stand-in for drag. Within
    /// a row it swaps with its neighbour; at a row's edge it joins the next row over
    /// if there is room, or gets a row of its own beyond it.
    public func moving(_ kind: HomeCardKind, by offset: Int, _ context: HomeContext) -> HomeLayout {
        guard offset != 0, let page = locate(kind)?.page,
              let visible = resolved(context).first(where: { $0.index == page }) else { return self }
        let rows = visible.rows
        guard let r = rows.firstIndex(where: { $0.cards.contains { $0.kind == kind } }),
              let p = rows[r].cards.firstIndex(where: { $0.kind == kind }) else { return self }
        let row = rows[r]
        let neighbour = p + (offset < 0 ? -1 : 1)
        if row.cards.indices.contains(neighbour) {
            return placing(kind, on: .card(row.cards[neighbour].kind), context)
        }
        let next = r + (offset < 0 ? -1 : 1)
        guard rows.indices.contains(next) else {
            // First / last row: only a shared row can split it off.
            guard row.cards.count > 1 else { return self }
            return placing(kind, on: .newRow(page: page, row: row.storedIndex + (offset < 0 ? 0 : 1)), context)
        }
        let other = rows[next]
        let isBig = card(kind)?.big ?? false
        if other.cards.count < Self.maxPerRow, !other.big, !isBig, !kind.isCombined,
           !other.cards.contains(where: { $0.kind.isCombined }), let edge = offset < 0 ? other.cards.last : other.cards.first {
            // Join at the near edge: after the last widget going up, before the first going down.
            var moved = placing(kind, on: .card(edge.kind), context)
            if offset < 0, let at = moved.locate(kind) {
                var cards = moved.pages[at.page].rows[at.row].cards
                let card = cards.remove(at: at.index)
                let edgeIndex = cards.firstIndex { $0.kindId == edge.kind.rawValue } ?? cards.count - 1
                cards.insert(card, at: edgeIndex + 1)
                moved.pages[at.page].rows[at.row].cards = cards
            }
            return moved
        }
        let stored = offset < 0 ? other.storedIndex : other.storedIndex + 1
        return placing(kind, on: .newRow(page: page, row: stored), context)
    }

    /// Whether `moving(kind, by: offset)` would change anything.
    public func canMove(_ kind: HomeCardKind, by offset: Int, _ context: HomeContext) -> Bool {
        moving(kind, by: offset, context) != self
    }

    /// VoiceOver's "Join the row above": `kind` goes to the end of the row above its
    /// own (in reading order), which shrinks to make room; a big widget turns regular.
    /// Unchanged when it is in the first row or the row above is full.
    public func joiningRowAbove(_ kind: HomeCardKind, _ context: HomeContext) -> HomeLayout {
        guard let page = locate(kind)?.page,
              let rows = resolved(context).first(where: { $0.index == page })?.rows,
              let r = rows.firstIndex(where: { $0.cards.contains { $0.kind == kind } }), r > 0,
              rows[r - 1].cards.count < Self.maxPerRow, !kind.isCombined,
              !rows[r - 1].cards.contains(where: { $0.kind.isCombined }),
              let last = rows[r - 1].cards.last else { return self }
        var moved = placing(kind, on: .card(last.kind), context)
        guard let at = moved.locate(kind) else { return self }
        var cards = moved.pages[at.page].rows[at.row].cards
        let card = cards.remove(at: at.index)
        cards.append(card)
        moved.pages[at.page].rows[at.row].cards = cards
        return moved
    }

    /// VoiceOver's "Own row": `kind` leaves a shared row for a row of its own just
    /// below. Unchanged when it is already alone.
    public func inOwnRow(_ kind: HomeCardKind, _ context: HomeContext) -> HomeLayout {
        guard let page = locate(kind)?.page,
              let row = resolved(context).first(where: { $0.index == page })?
                .rows.first(where: { $0.cards.contains { $0.kind == kind } }),
              row.cards.count > 1 else { return self }
        return placing(kind, on: .newRow(page: page, row: row.storedIndex + 1), context)
    }

    /// Moves `kind` to a new row at the end of `page` (Pro pages).
    public func moving(_ kind: HomeCardKind, toPage page: Int) -> HomeLayout {
        guard pages.indices.contains(page), let from = locate(kind), from.page != page else { return self }
        return inNewRow(kind, from: from, page: page, row: pages[page].rows.count)
    }

    // MARK: Pages (Pro, H4)

    public var canAddPage: Bool { pages.count < Self.maxPages }

    public func addingPage(named name: String? = nil) -> HomeLayout {
        guard canAddPage else { return self }
        var copy = self
        copy.pages.append(HomePage(name: HomePage.cleanName(name), rows: []))
        return copy
    }

    /// Renames `page`; a blank name goes back to the default.
    public func renamingPage(_ page: Int, to name: String?) -> HomeLayout {
        guard pages.indices.contains(page) else { return self }
        var copy = self
        copy.pages[page].name = HomePage.cleanName(name)
        return copy
    }

    /// Deletes `page` (never the first); its widgets go back to the gallery.
    public func removingPage(_ page: Int) -> HomeLayout {
        guard page > 0, pages.indices.contains(page) else { return self }
        var copy = self
        copy.pages.remove(at: page)
        return copy
    }

    // MARK: Helpers

    private struct Location: Equatable { var page: Int; var row: Int; var index: Int }

    private func locate(_ kind: HomeCardKind) -> Location? {
        for (p, page) in pages.enumerated() {
            for (r, row) in page.rows.enumerated() {
                if let i = row.cards.firstIndex(where: { $0.kindId == kind.rawValue }) {
                    return Location(page: p, row: r, index: i)
                }
            }
        }
        return nil
    }

    /// Removes the widget at `at`, and its row if that leaves it empty.
    private mutating func remove(_ at: Location) {
        pages[at.page].rows[at.row].cards.remove(at: at.index)
        if pages[at.page].rows[at.row].cards.isEmpty { pages[at.page].rows.remove(at: at.row) }
    }

    /// `from`'s widget in a row of its own before stored row `row` of `page`.
    private func inNewRow(_ kind: HomeCardKind, from: Location, page: Int, row: Int) -> HomeLayout {
        guard pages.indices.contains(page) else { return self }
        let target = min(max(row, 0), pages[page].rows.count)
        // Already alone right there: nothing to do (keeps hovering over a gap calm).
        if from.page == page, pages[page].rows[from.row].cards.count == 1,
           from.row == target || from.row == target - 1 { return self }
        var copy = self
        let card = pages[from.page].rows[from.row].cards[from.index]
        copy.pages[page].rows.insert(HomeRow([card]), at: target)
        var old = from
        if old.page == page && old.row >= target { old.row += 1 }
        copy.remove(old)
        return copy
    }
}

/// The stored text decoded once: Home reads its layout many times per redraw (every
/// widget's move / join checks, and again on every drag hover), so decoding the JSON
/// each time would make dragging stutter. Not observed (a plain cache).
public final class HomeLayoutCache: @unchecked Sendable {
    private var text: String?
    private var layout: HomeLayout = .standard
    public private(set) var decodeCount = 0

    public init() {}

    public func layout(for text: String) -> HomeLayout {
        if text != self.text {
            self.text = text
            layout = HomeLayout.decoded(text)
            decodeCount += 1
        }
        return layout
    }
}

// MARK: - Storage

public extension Preferences {
    /// The stored Home layout (JSON text); missing = the default Home.
    static let homeLayoutKey = "home_layout"

    var homeLayout: HomeLayout {
        get { HomeLayout.decoded(defaults.string(forKey: Self.homeLayoutKey)) }
        set {
            if newValue.isStandard { defaults.removeObject(forKey: Self.homeLayoutKey) }
            else { defaults.set(newValue.encoded(), forKey: Self.homeLayoutKey) }
        }
    }
}
