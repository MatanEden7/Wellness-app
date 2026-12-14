import Foundation
import WatchConnectivity
import WellnessModels
import WellnessServices

/// Sends the Watch its glance (§25 Watch): on launch, whenever the widget snapshot is
/// written and after a background refresh. The application context always carries the
/// latest; an unreachable Watch with a complication on its face is woken with
/// `transferCurrentComplicationUserInfo` within the daily budget (`WatchDelivery`).
/// Does nothing without a paired Watch that has the app.
@MainActor
final class WatchGlanceSender: NSObject, WCSessionDelegate {
    static let shared = WatchGlanceSender()
    private let defaults = UserDefaults.standard
    private static let lastSentKey = "watch_glance_last_sent"
    private static let lastComplicationKey = "watch_glance_last_complication"
    private var pending: WatchGlance?

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// The glance from the snapshot already stored (launch, background refresh).
    func sendStored(now: Date = .now) {
        guard let snapshot = WidgetSnapshotStore.loadResolved(at: now) else { return }
        send(snapshot, now: now)
    }

    func send(_ snapshot: WidgetSnapshot, now: Date = .now) {
        let glance = WatchGlance(snapshot: snapshot, now: now)
        guard WCSession.isSupported() else { return }
        guard WCSession.default.activationState == .activated else { pending = glance; return }
        deliver(glance, now: now)
    }

    private func deliver(_ glance: WatchGlance, now: Date) {
        let session = WCSession.default
        guard session.isPaired, session.isWatchAppInstalled, let data = glance.encoded() else { return }
        let lastSent = defaults.data(forKey: Self.lastSentKey).flatMap(WatchGlance.decode)
        let plan = WatchDelivery.plan(
            glance, lastSent: lastSent, lastComplicationAt: defaults.object(forKey: Self.lastComplicationKey) as? Date,
            now: now, reachable: session.isReachable, complicationEnabled: session.isComplicationEnabled,
            remainingTransfers: session.remainingComplicationUserInfoTransfers)
        let payload = [WatchGlance.contextKey: data]
        if plan.context { try? session.updateApplicationContext(payload) }
        if plan.complication {
            session.transferCurrentComplicationUserInfo(payload)
            defaults.set(now, forKey: Self.lastComplicationKey)
        }
        if plan.context { defaults.set(data, forKey: Self.lastSentKey) }
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState,
                             error: Error?) {
        guard state == .activated else { return }
        Task { @MainActor in
            if let glance = self.pending {
                self.pending = nil
                self.deliver(glance, now: .now)
            } else {
                self.sendStored()
            }
        }
    }

    /// The Watch app was just installed or the Watch paired: it has nothing yet.
    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in
            self.defaults.removeObject(forKey: Self.lastSentKey)
            self.sendStored()
        }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) { session.activate() }
}
