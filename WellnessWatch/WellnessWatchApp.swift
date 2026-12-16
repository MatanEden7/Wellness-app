import SwiftUI
import WatchConnectivity
import WatchKit
import WidgetKit
import WellnessModels
import WellnessWatchUI

// The Watch app (§25 Watch). It receives the iPhone's glance (WatchConnectivity
// application context), keeps it in the Watch's App Group for its complications and
// shows it as pages the Digital Crown scrolls through: calories (with the favourite
// meals), water, the fast, the next workout. Its buttons send taps to the iPhone over
// the same session (`WatchAction`) and show at once (`WatchActionQueue`).

@main
struct WellnessWatchApp: App {
    @WKApplicationDelegateAdaptor private var delegate: WatchAppDelegate
    @State private var link = WatchLink.shared

    var body: some Scene {
        WindowGroup {
            GlanceScreen(link: link)
                .environment(\.locale, link.locale)
                .environment(\.layoutDirection, link.layoutDirection)
        }
    }
}

/// Activates the session at launch — also a background launch for a complication
/// wake-up — and finishes WatchConnectivity background tasks once the data is in.
final class WatchAppDelegate: NSObject, WKApplicationDelegate {
    func applicationDidFinishLaunching() {
        MainActor.assumeIsolated { WatchLink.shared.activate() }
    }

    func handle(_ backgroundTasks: Set<WKRefreshBackgroundTask>) {
        for task in backgroundTasks {
            if let connectivity = task as? WKWatchConnectivityRefreshBackgroundTask {
                MainActor.assumeIsolated { WatchLink.shared.finishWhenDelivered(connectivity) }
            } else {
                task.setTaskCompletedWithSnapshot(false)
            }
        }
    }
}

/// The Watch end of the session: the glance in, taps out.
@MainActor @Observable
final class WatchLink: NSObject, WCSessionDelegate {
    static let shared = WatchLink()
    /// The last glance from the iPhone, as stored (no taps on top).
    private(set) var received: WatchGlance? = WatchGlance.load()
    /// Bumped when a tap is queued, so the screen redraws with it on top.
    private(set) var tapCount = 0
    private let queue = WatchActionQueue()
    private var waiting: [WKWatchConnectivityRefreshBackgroundTask] = []

    /// What the screen shows at `now`: the glance, today's numbers, the unwritten taps.
    func shown(at now: Date) -> WatchGlance? {
        _ = tapCount
        return received?.resolved(at: now, calendar: .current)
            .applying(queue.pending(), at: now, calendar: .current)
    }

    /// The iPhone app's pinned language (first release: Hebrew), else the Watch's.
    var locale: Locale { received?.language.map(Locale.init(identifier:)) ?? .current }
    var layoutDirection: LayoutDirection {
        Locale.Language(identifier: locale.identifier).characterDirection == .rightToLeft ? .rightToLeft : .leftToRight
    }

    // MARK: Taps

    /// False when there's no iPhone app to write taps (buttons are dimmed).
    var canSend: Bool {
        WCSession.isSupported()
            && (WCSession.default.activationState != .activated || WCSession.default.isCompanionAppInstalled)
    }

    func send(_ kind: WatchAction.Kind) {
        activate()
        let session = WCSession.default
        let route = WatchSendRoute.route(
            activated: session.activationState == .activated,
            companionInstalled: session.isCompanionAppInstalled, reachable: session.isReachable)
        guard route != .refuse else {
            WKInterfaceDevice.current().play(.failure)
            return
        }
        let action = WatchAction(kind: kind, at: .now)
        queue.append(action)
        tapCount += 1
        WidgetCenter.shared.reloadTimelines(ofKind: WatchGlanceTopic(after: kind).widgetKind)
        WKInterfaceDevice.current().play(.click)
        guard let data = action.encoded() else { return }
        let payload = [WatchAction.messageKey: data]
        switch route {
        case .message:
            session.sendMessage(payload, replyHandler: { _ in }, errorHandler: { _ in
                WCSession.default.transferUserInfo(payload)
            })
        case .userInfo:
            session.transferUserInfo(payload)
        case .keep, .refuse:
            break                                    // sent on activation
        }
    }

    /// Taps made before the session was up, or that the iPhone hasn't confirmed: sent
    /// again (the iPhone writes each id once).
    private func resendPending() {
        let session = WCSession.default
        guard session.activationState == .activated else { return }
        guard session.isCompanionAppInstalled else { return }
        let queued = Set(session.outstandingUserInfoTransfers.compactMap {
            ($0.userInfo[WatchAction.messageKey] as? Data).flatMap(WatchAction.decode)?.id
        })
        for action in queue.pending() where !queued.contains(action.id) {
            if let data = action.encoded() { session.transferUserInfo([WatchAction.messageKey: data]) }
        }
    }

    // MARK: Glance

    /// Keeps a background task until the pending glance has arrived (or none is left).
    func finishWhenDelivered(_ task: WKWatchConnectivityRefreshBackgroundTask) {
        activate()
        waiting.append(task)
        finishIfDelivered()
    }

    private func finishIfDelivered() {
        guard !WCSession.default.hasContentPending else { return }
        waiting.forEach { $0.setTaskCompletedWithSnapshot(false) }
        waiting = []
    }

    func activate() {
        guard WCSession.isSupported(), WCSession.default.activationState != .activated || WCSession.default.delegate == nil
        else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState,
                             error: Error?) {
        let data = session.receivedApplicationContext[WatchGlance.contextKey] as? Data
        Task { @MainActor in
            self.receive(data)
            self.resendPending()
        }
    }

    /// A complication wake-up (`transferCurrentComplicationUserInfo`) carries the same glance.
    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
        let data = userInfo[WatchGlance.contextKey] as? Data
        Task { @MainActor in self.receive(data) }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        let data = context[WatchGlance.contextKey] as? Data
        Task { @MainActor in self.receive(data) }
    }

    private func receive(_ data: Data?) {
        defer { finishIfDelivered() }
        guard let data, let glance = WatchGlance.decode(data), glance.replaces(received) else { return }
        let shownBefore = WatchGlance.loadShown(at: .now, calendar: .current)
        glance.save()
        received = glance
        queue.settle(with: glance, now: .now)
        if let language = glance.language,
           (UserDefaults.standard.array(forKey: "AppleLanguages") as? [String])?.first != language {
            UserDefaults.standard.set([language], forKey: "AppleLanguages")   // strings follow on next launch
        }
        // Only the complications whose face changed (the daily budget is small on the Watch).
        let shown = WatchGlance.loadShown(at: .now, calendar: .current)
        for topic in WatchGlance.changedTopics(old: shownBefore, new: shown) {
            WidgetCenter.shared.reloadTimelines(ofKind: topic.widgetKind)
        }
    }
}

// MARK: - Screen

struct GlanceScreen: View {
    let link: WatchLink

    var body: some View {
        TimelineView(.everyMinute) { context in
            if let g = link.shown(at: context.date) {
                // Vertical pages: the Digital Crown moves between the sections.
                TabView {
                    CaloriesPage(glance: g, now: context.date, link: link)
                        .disabled(!link.canSend)
                    if g.water != nil { WaterPage(glance: g, send: link.send).disabled(!link.canSend) }
                    if g.fastNextTargetMinutes != nil || g.fastStartedAt != nil {
                        FastPage(glance: g, send: link.send).disabled(!link.canSend)
                    }
                    if g.nextWorkoutTitle != nil { WorkoutPage(glance: g) }
                }
                .tabViewStyle(.verticalPage)
            } else {
                ContentUnavailableView("Open the app on your iPhone", systemImage: "iphone")
            }
        }
    }
}

// The pages' layouts (`UpdatedLine`, `CaloriesPageContent`, `WaterPage`, `FastPage`,
// `WorkoutPage`) live in WellnessWatchUI, where the tests draw them.

struct CaloriesPage: View {
    let glance: WatchGlance
    let now: Date
    let link: WatchLink

    var body: some View {
        ScrollView {
            CaloriesPageContent(glance: glance, now: now, send: link.send)
        }
        .navigationTitle(Text("Calories"))
    }
}
