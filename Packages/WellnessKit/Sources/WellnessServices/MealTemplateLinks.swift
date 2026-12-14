import Foundation

/// Which meal template each logged meal came from (§25 favourite meals), without a
/// schema change: `Meal` has no metadata field (its `note` is the user's own text), so a
/// small meal id → template id map lives in the App Group. The favourite-meals widget
/// counts "most logged" by it, so a meal renamed after logging still counts for its
/// template. Entries older than `keepDays` are dropped on each write.
public struct MealTemplateLinks {
    public struct Link: Codable, Hashable, Sendable {
        public var templateId: String
        /// The meal's day (yyyyMMdd), for pruning.
        public var day: Int
    }

    static let key = "meal_template_links"
    /// The widget ranks by this week's meals; a little more is kept.
    public static let keepDays = 14

    private let defaults: UserDefaults?

    public init(defaults: UserDefaults? = nil) { self.defaults = defaults }

    private var store: UserDefaults? { WidgetSnapshotStore.shared(defaults) }

    /// Every link kept: meal id → link.
    public func all() -> [String: Link] {
        guard let data = store?.data(forKey: Self.key),
              let links = try? JSONDecoder().decode([String: Link].self, from: data) else { return [:] }
        return links
    }

    /// Meal id → template id, for the widget's ranking.
    public func templateIds() -> [String: String] { all().mapValues(\.templateId) }

    /// Records that `mealId` (logged on `day`) came from `templateId`; drops links older
    /// than `keepDays` before `today`.
    public func record(mealId: String, templateId: String, day: Int, today: Int) {
        guard let store else { return }
        var links = all().filter { Self.daysBetween($0.value.day, today) <= Self.keepDays }
        links[mealId] = Link(templateId: templateId, day: day)
        if let data = try? JSONEncoder().encode(links) { store.set(data, forKey: Self.key) }
    }

    /// Whole days from `a` to `b` (both yyyyMMdd); 0 when either can't be read.
    static func daysBetween(_ a: Int, _ b: Int) -> Int {
        let cal = Calendar.wellnessGregorian
        func date(_ v: Int) -> Date? {
            cal.date(from: DateComponents(year: v / 10000, month: v / 100 % 100, day: v % 100, hour: 12))
        }
        guard let from = date(a), let to = date(b) else { return 0 }
        return cal.dateComponents([.day], from: from, to: to).day ?? 0
    }
}
