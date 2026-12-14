import Foundation
import WatchConnectivity
import WellnessModels
import WellnessServices

/// Sends the Watch its glance (§25 Watch) whenever the widget snapshot is written: the
/// latest one replaces the last (application context), so the Watch gets it when it
/// next wakes. Does nothing without a paired Watch that has the app.
@MainActor
final class WatchGlanceSender: NSObject, WCSessionDelegate {
    static let shared = WatchGlanceSender()
    private var pending: WatchGlance?

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func send(_ snapshot: WidgetSnapshot, now: Date = .now) {
        let glance = WatchGlance(snapshot: snapshot, now: now)
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated else { pending = glance; return }
        deliver(glance)
    }

    private func deliver(_ glance: WatchGlance) {
        let session = WCSession.default
        guard session.isPaired, session.isWatchAppInstalled, let data = glance.encoded() else { return }
        try? session.updateApplicationContext([WatchGlance.contextKey: data])
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState,
                             error: Error?) {
        guard state == .activated else { return }
        Task { @MainActor in
            guard let glance = self.pending else { return }
            self.pending = nil
            self.deliver(glance)
        }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) { session.activate() }
}
