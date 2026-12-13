import Foundation

// Custom Home (F6, `docs/FEATURE_BRIEFS.md` §25): the user's own arrangement of
// Home cards. Pure values: every "what shows where" question the Dashboard asks is
// answered here, so it is unit-tested in one place. Stored as JSON in preferences
// (`Preferences.homeLayout`), never in SwiftData (the schema stays V5).

/// A card's width on Home. Small = half width, two to a row; medium = full width;
/// large = full width with more detail. Sizes other than a card's natural one are
/// Pro (`ProFeatures.customHome`); without it every card shows medium.
public enum HomeCardSize: String, Codable, CaseIterable, Sendable, Hashable {
    case small, medium, large
}

/// Every card Home can show. The raw value is the stable id written to the stored
/// layout: never rename one. A newer app may add cases; an older app reading that
/// layout skips ids it doesn't know (`HomeLayout.resolved`) and keeps them stored.
public enum HomeCardKind: String, CaseIterable, Sendable, Hashable, Codable {
    // Today's Home, in today's order (`HomeLayout.standard`).
    /// Today's (or this week's) calories and macros, with the target suggestion.
    case nutrition
    /// Today's schedule: done and planned counts.
    case schedule
    /// Water glasses (W3).
    case water
    /// Intermittent fasting timer (Pro F5).
    case fasting
    /// The row of three stats: sessions, sleep, body weight.
    case quickStats
    /// Apple Health activity, or the offer to connect.
    case health
    /// The insights card.
    case insights

    // Gallery cards (H2).
    case workoutsStat = "stat.workouts"
    case sleepStat = "stat.sleep"
    case weightStat = "stat.weight"
    case macroRings
    case nextWorkout
    case streak
    case lastNightSleep
    case weightTrend
    case steps
    case quickLog

    /// The sizes this card can take. The first is its natural size, used when a card
    /// is added from the gallery.
    public var supportedSizes: [HomeCardSize] {
        switch self {
        case .nutrition, .schedule, .water, .fasting, .quickStats, .health, .insights, .quickLog:
            [.medium]
        case .workoutsStat, .sleepStat, .weightStat, .streak, .steps, .lastNightSleep, .nextWorkout:
            [.small, .medium]
        case .macroRings, .weightTrend:
            [.medium, .small, .large]
        }
    }

    public var naturalSize: HomeCardSize { supportedSizes[0] }

    /// The "What to show" areas (§22) this card is about; hidden when any is off.
    /// Cards about no single area (Health, quick log) have none.
    public var areas: Set<AppArea> {
        switch self {
        case .nutrition, .macroRings: [.meals]
        case .schedule: [.schedule]
        case .workoutsStat, .streak, .nextWorkout: [.workouts]
        case .sleepStat, .lastNightSleep: [.sleep]
        case .weightStat, .weightTrend: [.bodyWeight]
        case .insights: [.insights]
        case .water, .fasting, .quickStats, .health, .steps, .quickLog: []
        }
    }
}

/// One card placed on a page. A kind appears at most once in a whole layout, so the
/// kind is the card's identity.
public struct HomeCard: Codable, Hashable, Sendable, Identifiable {
    /// The `HomeCardKind` raw value, kept as text so ids from a newer app survive.
    public var kindId: String
    /// The stored size: kept even while Pro is locked, used again once it is back.
    public var size: HomeCardSize

    public var id: String { kindId }
    public var kind: HomeCardKind? { HomeCardKind(rawValue: kindId) }

    public init(_ kind: HomeCardKind, size: HomeCardSize? = nil) {
        self.kindId = kind.rawValue
        self.size = size ?? kind.naturalSize
    }

    public init(kindId: String, size: HomeCardSize) {
        self.kindId = kindId
        self.size = size
    }

    private enum CodingKeys: String, CodingKey { case kind, size }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kindId = try c.decode(String.self, forKey: .kind)
        // A size this app doesn't know reads as medium rather than losing the card.
        size = (try? c.decode(String.self, forKey: .size)).flatMap(HomeCardSize.init(rawValue:)) ?? .medium
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(kindId, forKey: .kind)
        try c.encode(size.rawValue, forKey: .size)
    }
}

/// One Home page. The first is "Today"; pages 2–3 are Pro (H4).
public struct HomePage: Codable, Hashable, Sendable {
    /// The user's name for the page; nil = the default ("Today", "Page 2", …).
    public var name: String?
    public var cards: [HomeCard]

    public init(name: String? = nil, cards: [HomeCard]) {
        self.name = name
        self.cards = cards
    }

    /// A stored name trimmed to the length the UI allows; blank = nil.
    public static func cleanName(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : String(trimmed.prefix(HomeLayout.maxPageNameLength))
    }
}

/// What decides whether a card can show right now: the "What to show" areas, the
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

    /// Whether a card of `kind` may appear on Home and in the gallery.
    public func availability(_ kind: HomeCardKind) -> HomeCardAvailability {
        guard kind.areas.allSatisfy(areas.shows) else { return .hidden }
        switch kind {
        case .quickStats:
            return areas.workouts || areas.sleep || areas.bodyWeight ? .available : .hidden
        case .water:
            // Off under "What to show": the card leaves Home (kept in the layout), so it
            // never draws as an empty slot.
            return waterBuiltIn && waterShown ? .available : .hidden
        case .fasting:
            if pro.fasting { return fastingShown ? .available : .hidden }
            return pro.isLocked(.fasting) ? .locked(.fasting) : .hidden
        default:
            return .available
        }
    }

    /// Sizes and pages (H3/H4) are on.
    public var customHome: Bool { pro.customHome }
}

public enum HomeCardAvailability: Equatable, Sendable {
    case available
    /// Its Pro feature is on but the user has no Pro: the card shows its Pro badge entry.
    case locked(ProFeature)
    /// Its area or feature is off: not on Home, not in the gallery; kept in the layout.
    case hidden
}

/// A card ready to draw: its kind, the size to draw it at, and whether it is locked.
public struct ResolvedHomeCard: Hashable, Sendable, Identifiable {
    public var kind: HomeCardKind
    public var size: HomeCardSize
    public var locked: ProFeature?
    public var id: String { kind.rawValue }

    public init(kind: HomeCardKind, size: HomeCardSize, locked: ProFeature? = nil) {
        self.kind = kind
        self.size = size
        self.locked = locked
    }
}

/// One row of the Home grid: a full-width card, or one or two small cards side by side.
/// The views lay a pair out in reading order, so it fills right to left in Hebrew.
public enum HomeRow: Hashable, Sendable, Identifiable {
    case full(ResolvedHomeCard)
    case pair(ResolvedHomeCard, ResolvedHomeCard?)

    public var id: String {
        switch self {
        case .full(let c): c.id
        case .pair(let a, let b): a.id + "+" + (b?.id ?? "")
        }
    }

    public var cards: [ResolvedHomeCard] {
        switch self {
        case .full(let c): [c]
        case .pair(let a, let b): [a] + (b.map { [$0] } ?? [])
        }
    }
}

/// A page as Home draws it.
public struct ResolvedHomePage: Hashable, Sendable {
    /// The page's index in the stored layout.
    public var index: Int
    public var name: String?
    public var cards: [ResolvedHomeCard]

    public var isEmpty: Bool { cards.isEmpty }

    /// The grid rows: small cards pair up in order, everything else takes a full row.
    /// `collapseSmall` (the largest Dynamic Type sizes) draws small cards full width.
    public func rows(collapseSmall: Bool = false) -> [HomeRow] {
        var rows: [HomeRow] = []
        var pending: ResolvedHomeCard?
        for card in cards {
            if card.size == .small && !collapseSmall {
                if let first = pending {
                    rows.append(.pair(first, card))
                    pending = nil
                } else {
                    pending = card
                }
            } else {
                if let first = pending { rows.append(.pair(first, nil)); pending = nil }
                rows.append(.full(card))
            }
        }
        if let first = pending { rows.append(.pair(first, nil)) }
        return rows
    }
}

/// The user's Home: pages of cards. `standard` is today's fixed Home.
public struct HomeLayout: Codable, Equatable, Sendable {
    public static let maxPages = 3
    public static let maxPageNameLength = 24
    /// The stored format; bump with a migration if the shape ever changes.
    public static let formatVersion = 1

    public private(set) var pages: [HomePage]

    public init(pages: [HomePage]) {
        self.pages = pages
        sanitize()
    }

    /// Today's Home in today's order: nothing changes for anyone who never edits.
    public static let standard = HomeLayout(pages: [HomePage(cards: [
        HomeCard(.nutrition), HomeCard(.schedule), HomeCard(.water), HomeCard(.fasting),
        HomeCard(.quickStats), HomeCard(.health), HomeCard(.insights),
    ])])

    public var isStandard: Bool { self == .standard }

    // MARK: Coding

    private enum CodingKeys: String, CodingKey { case version, pages }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        pages = try c.decode([HomePage].self, forKey: .pages)
        sanitize()
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(Self.formatVersion, forKey: .version)
        try c.encode(pages, forKey: .pages)
    }

    /// The layout as stored text.
    public func encoded() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(self) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    /// The stored text read back; missing, empty or damaged text = `standard`.
    public static func decoded(_ text: String?) -> HomeLayout {
        guard let text, !text.isEmpty, let data = text.data(using: .utf8),
              let layout = try? JSONDecoder().decode(HomeLayout.self, from: data)
        else { return .standard }
        return layout
    }

    /// At least one page, at most `maxPages`, each kind once (the first one wins),
    /// names trimmed. A hand-edited or damaged layout can't break Home.
    private mutating func sanitize() {
        var seen = Set<String>()
        pages = Array(pages.prefix(Self.maxPages)).map { page in
            HomePage(name: HomePage.cleanName(page.name),
                     cards: page.cards.filter { seen.insert($0.kindId).inserted })
        }
        if pages.isEmpty { pages = [HomePage(cards: [])] }
    }

    // MARK: What shows

    /// The pages Home shows: only the first without Pro (the others are kept, hidden).
    /// Each page has the cards that can show, at the size they show at.
    public func resolved(_ context: HomeContext) -> [ResolvedHomePage] {
        let count = context.customHome ? pages.count : 1
        return (0..<count).map { index in
            ResolvedHomePage(index: index, name: pages[index].name,
                             cards: pages[index].cards.compactMap { resolve($0, context) })
        }
    }

    private func resolve(_ card: HomeCard, _ context: HomeContext) -> ResolvedHomeCard? {
        guard let kind = card.kind else { return nil }       // unknown id: skipped, kept stored
        switch context.availability(kind) {
        case .hidden: return nil
        case .locked(let feature): return ResolvedHomeCard(kind: kind, size: .medium, locked: feature)
        case .available:
            let size = context.customHome && kind.supportedSizes.contains(card.size) ? card.size : .medium
            return ResolvedHomeCard(kind: kind, size: size)
        }
    }

    /// Whether Home would show no card at all on any visible page.
    public func isEmpty(_ context: HomeContext) -> Bool {
        resolved(context).allSatisfy(\.isEmpty)
    }

    /// The cards that can be added: available or locked, and not already on a page
    /// Home shows. A kind sitting on a hidden page (Pro off) can be added; adding
    /// moves it.
    public func gallery(_ context: HomeContext) -> [HomeCardKind] {
        let visibleCount = context.customHome ? pages.count : 1
        let placed = Set(pages.prefix(visibleCount).flatMap { $0.cards.map(\.kindId) })
        return HomeCardKind.allCases.filter {
            !placed.contains($0.rawValue) && context.availability($0) != .hidden
        }
    }

    public func contains(_ kind: HomeCardKind) -> Bool {
        pages.contains { $0.cards.contains { $0.kindId == kind.rawValue } }
    }

    // MARK: Editing

    /// Adds `kind` at the end of `page` at its natural size. Already elsewhere: moved.
    public func adding(_ kind: HomeCardKind, toPage page: Int = 0) -> HomeLayout {
        guard pages.indices.contains(page) else { return self }
        var copy = removing(kind)
        copy.pages[page].cards.append(HomeCard(kind))
        return copy
    }

    /// Takes `kind` off Home (it goes back to the gallery).
    public func removing(_ kind: HomeCardKind) -> HomeLayout {
        var copy = self
        for i in copy.pages.indices {
            copy.pages[i].cards.removeAll { $0.kindId == kind.rawValue }
        }
        return copy
    }

    /// Sets `kind`'s stored size if the card supports it.
    public func resizing(_ kind: HomeCardKind, to size: HomeCardSize) -> HomeLayout {
        guard kind.supportedSizes.contains(size) else { return self }
        var copy = self
        for p in copy.pages.indices {
            if let c = copy.pages[p].cards.firstIndex(where: { $0.kindId == kind.rawValue }) {
                copy.pages[p].cards[c].size = size
            }
        }
        return copy
    }

    /// Moves `kind` to position `index` among the cards that show on its page, the
    /// way drag-and-drop sees them. Hidden cards keep their slots, so they come back
    /// in place when their area is on again.
    public func moving(_ kind: HomeCardKind, toVisibleIndex index: Int, _ context: HomeContext) -> HomeLayout {
        guard let page = pageIndex(of: kind) else { return self }
        let slots = visibleSlots(page: page, context)
        guard let from = slots.firstIndex(where: { pages[page].cards[$0].kindId == kind.rawValue }) else { return self }
        var order = slots.map { pages[page].cards[$0] }
        let card = order.remove(at: from)
        order.insert(card, at: min(max(index, 0), order.count))
        var copy = self
        for (slot, card) in zip(slots, order) { copy.pages[page].cards[slot] = card }
        return copy
    }

    /// One step up (-1) or down (+1) among the cards that show: VoiceOver's Move up /
    /// Move down, and the fallback for drag.
    public func moving(_ kind: HomeCardKind, by offset: Int, _ context: HomeContext) -> HomeLayout {
        guard let page = pageIndex(of: kind),
              let at = visibleKinds(page: page, context).firstIndex(of: kind) else { return self }
        return moving(kind, toVisibleIndex: at + offset, context)
    }

    /// Whether `kind` can move one step by `offset` among the cards that show.
    public func canMove(_ kind: HomeCardKind, by offset: Int, _ context: HomeContext) -> Bool {
        guard let page = pageIndex(of: kind) else { return false }
        let kinds = visibleKinds(page: page, context)
        guard let at = kinds.firstIndex(of: kind) else { return false }
        return kinds.indices.contains(at + offset)
    }

    /// Moves `kind` to the end of `page` (Pro pages).
    public func moving(_ kind: HomeCardKind, toPage page: Int) -> HomeLayout {
        guard pages.indices.contains(page), let card = card(kind) else { return self }
        var copy = removing(kind)
        copy.pages[page].cards.append(card)
        return copy
    }

    // MARK: Pages (Pro, H4)

    public var canAddPage: Bool { pages.count < Self.maxPages }

    public func addingPage(named name: String? = nil) -> HomeLayout {
        guard canAddPage else { return self }
        var copy = self
        copy.pages.append(HomePage(name: HomePage.cleanName(name), cards: []))
        return copy
    }

    /// Renames `page`; a blank name goes back to the default.
    public func renamingPage(_ page: Int, to name: String?) -> HomeLayout {
        guard pages.indices.contains(page) else { return self }
        var copy = self
        copy.pages[page].name = HomePage.cleanName(name)
        return copy
    }

    /// Deletes `page` (never the first); its cards go back to the gallery.
    public func removingPage(_ page: Int) -> HomeLayout {
        guard page > 0, pages.indices.contains(page) else { return self }
        var copy = self
        copy.pages.remove(at: page)
        return copy
    }

    // MARK: Helpers

    private func pageIndex(of kind: HomeCardKind) -> Int? {
        pages.firstIndex { $0.cards.contains { $0.kindId == kind.rawValue } }
    }

    private func card(_ kind: HomeCardKind) -> HomeCard? {
        pages.lazy.flatMap(\.cards).first { $0.kindId == kind.rawValue }
    }

    /// Indexes into `page`'s cards of the cards that show.
    private func visibleSlots(page: Int, _ context: HomeContext) -> [Int] {
        pages[page].cards.indices.filter { resolve(pages[page].cards[$0], context) != nil }
    }

    private func visibleKinds(page: Int, _ context: HomeContext) -> [HomeCardKind] {
        visibleSlots(page: page, context).compactMap { pages[page].cards[$0].kind }
    }
}

// MARK: - Storage

public extension Preferences {
    /// The stored Home layout (JSON text); missing = today's Home.
    static let homeLayoutKey = "home_layout"

    var homeLayout: HomeLayout {
        get { HomeLayout.decoded(defaults.string(forKey: Self.homeLayoutKey)) }
        set {
            if newValue.isStandard { defaults.removeObject(forKey: Self.homeLayoutKey) }
            else { defaults.set(newValue.encoded(), forKey: Self.homeLayoutKey) }
        }
    }
}
