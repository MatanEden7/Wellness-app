import SwiftUI
import WatchConnectivity
import WidgetKit
import WellnessModels

// The Watch app (§25 Watch, P3 groundwork): it exists so the complications can live on
// the Watch. It receives the iPhone's glance (WatchConnectivity application context),
// keeps it in the Watch's App Group for its widgets and shows it.

@main
struct WellnessWatchApp: App {
    @State private var receiver = GlanceReceiver()

    var body: some Scene {
        WindowGroup {
            GlanceScreen(glance: receiver.glance?.resolved(at: .now, calendar: .current))
                .onAppear { receiver.activate() }
        }
    }
}

@MainActor @Observable
final class GlanceReceiver: NSObject, WCSessionDelegate {
    private(set) var glance: WatchGlance? = WatchGlance.load()

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState,
                             error: Error?) {
        let data = session.receivedApplicationContext[WatchGlance.contextKey] as? Data
        Task { @MainActor in self.receive(data) }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        let data = context[WatchGlance.contextKey] as? Data
        Task { @MainActor in self.receive(data) }
    }

    private func receive(_ data: Data?) {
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
