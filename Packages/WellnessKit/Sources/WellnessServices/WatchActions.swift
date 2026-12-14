import Foundation
import WellnessModels

/// The ids of taps the app has written (§25 Watch): every id `WidgetActionQueue.remove`
/// drops. A Watch tap delivered again after it was written (a message, then the same
/// tap as queued user info; a Watch that never heard back) is recognised here and not
/// written twice. The newest ids ride in the Watch glance (`WatchGlance.applied`).
public struct WidgetActionLedger {
    static let key = "widget_action_ledger"
    /// Ids kept, newest last.
    public static let capacity = 200
    /// Ids the glance carries.
    public static let sentToWatch = 50

    private let defaults: UserDefaults?

    public init(defaults: UserDefaults? = nil) { self.defaults = defaults }

    public func ids() -> [String] {
        WidgetSnapshotStore.shared(defaults)?.stringArray(forKey: Self.key) ?? []
    }

    public func contains(_ id: String) -> Bool { ids().contains(id) }

    public func record(_ written: some Collection<String>) {
        guard !written.isEmpty, let d = WidgetSnapshotStore.shared(defaults) else { return }
        var all = ids().filter { !written.contains($0) }
        all.append(contentsOf: written.sorted())
        d.set(Array(all.suffix(Self.capacity)), forKey: Self.key)
    }

    /// The newest ids, for the glance.
    public func recent() -> [String] { Array(ids().suffix(Self.sentToWatch)) }
}

/// A tap from the Watch app, on the iPhone (§25 Watch): it joins the widget tap queue
/// under its own id, so it's written by `WidgetActionInbox` like a widget button — once,
/// however many times it arrives. Refused (false): the Watch app is off, the tap was
/// already written, or what it asks for is off here (water tracking, fasting, meals).
public enum WatchActionReceiver {
    @discardableResult
    public static func enqueue(
        _ action: WatchAction, defaults: UserDefaults? = nil,
        enabled: Bool = ReleaseScope.showsWatchApp, calendar: Calendar = .wellnessGregorian
    ) -> Bool {
        guard enabled, !WidgetActionLedger(defaults: defaults).contains(action.id),
              let s = WidgetSnapshotStore.loadResolved(at: action.at, defaults: defaults) else { return false }
        let kind: WidgetAction.Kind
        switch action.kind {
        case .addWater:
            guard s.showsWater else { return false }
            kind = .addWater
        case .startFast:
            guard let fasting = s.fasting else { return false }
            kind = .startFast(targetMinutes: fasting.nextTargetMinutes)
        case .stopFast:
            guard s.fasting != nil else { return false }
            kind = .stopFast
        case .logMeal(let templateId, let kcal):
            guard s.shows(.meals) else { return false }
            let meal = s.favoriteMeals?.first { $0.id == templateId }
            kind = .logMeal(templateId: templateId, kcal: meal?.kcal ?? Double(kcal),
                            protein: meal?.protein ?? 0, carbs: meal?.carbs ?? 0, fat: meal?.fat ?? 0)
        }
        WidgetActionQueue(defaults: defaults).append(
            WidgetAction(id: action.id, kind: kind, day: LocalDate(action.at, calendar: calendar), at: action.at))
        return true
    }
}
