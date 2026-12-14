import Foundation

/// A tap on the Watch app (§25 Watch): sent to the iPhone over the same WatchConnectivity
/// session as the glance, and written there through the widget tap queue. The id is the
/// tap's for its whole life — the Watch's queue, the iPhone's tap queue and the meal it
/// logs — so a tap delivered twice is written once.
public struct WatchAction: Codable, Hashable, Sendable, Identifiable {
    public enum Kind: Codable, Hashable, Sendable {
        case addWater
        case startFast
        case stopFast
        /// A favourite meal (template id), with its calories for the optimistic total.
        case logMeal(templateId: String, kcal: Int)
    }

    public var id: String
    public var kind: Kind
    public var at: Date

    public init(id: String = UUID().uuidString, kind: Kind, at: Date) {
        self.id = id; self.kind = kind; self.at = at
    }

    /// The WatchConnectivity message / user-info key.
    public static let messageKey = "watch_action"

    public func encoded() -> Data? {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        return try? encoder.encode(self)
    }

    public static func decode(_ data: Data) -> WatchAction? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try? decoder.decode(WatchAction.self, from: data)
    }
}

/// The Watch's own list of taps the iPhone hasn't written yet (§25 Watch). Each tap is
/// sent as soon as it's made (or queued by WatchConnectivity while the iPhone is away);
/// it stays here, drawn on top of the last glance, until a glance lists it as written
/// (`WatchGlance.applied`). Taps older than `maxAge` are given up, so a lost one can't
/// skew the numbers for good.
public struct WatchActionQueue {
    static let key = "watch_pending_actions"
    public static let maxAge: TimeInterval = 24 * 3600

    private let defaults: UserDefaults?

    public init(defaults: UserDefaults? = UserDefaults(suiteName: WatchGlance.appGroup)) {
        self.defaults = defaults
    }

    public func pending() -> [WatchAction] {
        guard let data = defaults?.data(forKey: Self.key),
              let actions = try? JSONDecoder().decode([WatchAction].self, from: data) else { return [] }
        return actions
    }

    public func append(_ action: WatchAction) {
        var all = pending()
        guard !all.contains(where: { $0.id == action.id }) else { return }
        all.append(action)
        save(all)
    }

    /// Drops what the glance says the iPhone has written, and what's too old to wait for.
    public func settle(with glance: WatchGlance, now: Date) {
        let applied = Set(glance.applied ?? [])
        let all = pending()
        let kept = all.filter { !applied.contains($0.id) && now.timeIntervalSince($0.at) < Self.maxAge }
        if kept.count != all.count { save(kept) }
    }

    private func save(_ actions: [WatchAction]) {
        if actions.isEmpty { defaults?.removeObject(forKey: Self.key); return }
        if let data = try? JSONEncoder().encode(actions) { defaults?.set(data, forKey: Self.key) }
    }
}

public extension WatchGlance {
    /// The stored glance with the Watch's unwritten taps on top: what the Watch app and
    /// its complications show.
    static func loadShown(
        at now: Date, calendar: Calendar,
        defaults: UserDefaults? = UserDefaults(suiteName: WatchGlance.appGroup)
    ) -> WatchGlance? {
        load(defaults: defaults)?.applying(WatchActionQueue(defaults: defaults).pending(), at: now, calendar: calendar)
    }

    /// The glance with the taps the iPhone hasn't written yet laid on top (optimistic):
    /// a glass, a meal's calories (both today only), the fast started or stopped.
    func applying(_ actions: [WatchAction], at now: Date, calendar: Calendar) -> WatchGlance {
        let applied = Set(self.applied ?? [])
        var g = self
        for action in actions.sorted(by: { $0.at < $1.at }) where !applied.contains(action.id) {
            let today = calendar.isDate(action.at, inSameDayAs: now)
            switch action.kind {
            case .addWater:
                if today, let water = g.water { g.water = water + 1 }
            case .logMeal(_, let kcal):
                if today { g.kcal += kcal }
            case .startFast:
                if g.fastStartedAt == nil, let minutes = g.fastNextTargetMinutes {
                    g.fastStartedAt = action.at; g.fastTargetMinutes = minutes
                }
            case .stopFast:
                g.fastStartedAt = nil; g.fastTargetMinutes = nil
            }
        }
        return g
    }
}

/// How the Watch sends a tap (§25 Watch), from the session's state at that moment.
public enum WatchSendRoute: Equatable, Sendable {
    /// No iPhone app to write it: the tap isn't made (nothing would ever confirm it).
    case refuse
    /// Kept on the Watch; sent once the session is up (`WatchLink.resendPending`).
    case keep
    /// A message (wakes the iPhone app); if it fails — the iPhone went out of reach
    /// mid-send — the same tap goes as user info, and the iPhone writes its id once.
    case message
    /// Queued user info, delivered when the iPhone is back.
    case userInfo

    public static func route(activated: Bool, companionInstalled: Bool, reachable: Bool) -> WatchSendRoute {
        guard activated else { return .keep }
        guard companionInstalled else { return .refuse }
        return reachable ? .message : .userInfo
    }
}

public extension WatchGlance {
    /// Whether a glance just received replaces `current`: only one built at the same time
    /// or later. A complication wake-up queued earlier can arrive after a newer
    /// application context; it mustn't put older numbers back.
    func replaces(_ current: WatchGlance?) -> Bool {
        guard let current else { return true }
        return self != current && updatedAt >= current.updatedAt
    }
}
