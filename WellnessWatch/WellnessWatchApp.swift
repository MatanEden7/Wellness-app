import SwiftUI
import WatchConnectivity
import WatchKit
import WidgetKit
import WellnessModels

// The Watch app (§25 Watch, P3 groundwork): it exists so the complications can live on
// the Watch. It receives the iPhone's glance (WatchConnectivity application context),
// keeps it in the Watch's App Group for its widgets and shows it.

@main
struct WellnessWatchApp: App {
    @WKApplicationDelegateAdaptor private var delegate: WatchAppDelegate
    @State private var receiver = GlanceReceiver.shared

    var body: some Scene {
        WindowGroup {
            GlanceScreen(glance: receiver.glance?.resolved(at: .now, calendar: .current))
        }
    }
}

/// Activates the session at launch — also a background launch for a complication
/// wake-up — and finishes WatchConnectivity background tasks once the data is in.
final class WatchAppDelegate: NSObject, WKApplicationDelegate {
    func applicationDidFinishLaunching() {
        MainActor.assumeIsolated { GlanceReceiver.shared.activate() }
    }

    func handle(_ backgroundTasks: Set<WKRefreshBackgroundTask>) {
        for task in backgroundTasks {
            if let connectivity = task as? WKWatchConnectivityRefreshBackgroundTask {
                MainActor.assumeIsolated { GlanceReceiver.shared.finishWhenDelivered(connectivity) }
            } else {
                task.setTaskCompletedWithSnapshot(false)
            }
        }
    }
}

@MainActor @Observable
final class GlanceReceiver: NSObject, WCSessionDelegate {
    static let shared = GlanceReceiver()
    private(set) var glance: WatchGlance? = WatchGlance.load()
    private var waiting: [WKWatchConnectivityRefreshBackgroundTask] = []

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
        Task { @MainActor in self.receive(data) }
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
        guard let data, let glance = WatchGlance.decode(data), glance != self.glance else { return }
        glance.save()
        self.glance = glance
        WidgetCenter.shared.reloadAllTimelines()
    }
}

struct GlanceScreen: View {
    let glance: WatchGlance?

    var body: some View {
        if let g = glance {
            List {
                Gauge(value: g.kcalProgress) {
                    Label("Calories", systemImage: "flame.fill")
                } currentValueLabel: {
                    Text("\(g.kcal) / \(g.kcalGoal)")
                }
                .tint(.orange)
                if let water = g.water, let goal = g.waterGoal {
                    Label("\(water) of \(goal) glasses", systemImage: "drop.fill").foregroundStyle(.cyan)
                }
                if let start = g.fastStartedAt {
                    Label {
                        Text(timerInterval: start...Date.distantFuture, countsDown: false).monospacedDigit()
                    } icon: { Image(systemName: "timer") }
                    .foregroundStyle(.orange)
                }
                if let title = g.nextWorkoutTitle, let at = g.nextWorkoutAt {
                    Label("\(title) · \(at.formatted(date: .omitted, time: .shortened))", systemImage: "dumbbell.fill")
                }
            }
        } else {
            ContentUnavailableView("Open the app on your iPhone", systemImage: "iphone")
        }
    }
}
