import BackgroundTasks
import Foundation
import WellnessServices
import WellnessStores

/// A periodic `BGAppRefreshTask` that tops up local reminders (PROD-5).
///
/// Local notifications only exist if something schedules them, and iOS caps
/// pending requests at 64, so the schedule is a rolling window. Someone who
/// doesn't open the app for a couple of weeks would run off the end of it; this
/// rebuilds the window in the background and asks for the next run each time.
@MainActor
final class BackgroundRefresh {
    static let shared = BackgroundRefresh()
    static let identifier = "com.matan.wellnessx123.refresh"

    private var stores: AppStores?
    private var outside: OutsideWriteRefresh?

    /// Must run before the app finishes launching (called from the app delegate).
    func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.identifier, using: .main) { task in
            nonisolated(unsafe) let task = task
            MainActor.assumeIsolated { BackgroundRefresh.shared.handle(task) }
        }
    }

    /// Gives the task something to refresh once the stores exist.
    func attach(stores: AppStores, outside: OutsideWriteRefresh) {
        self.stores = stores
        self.outside = outside
    }

    /// Asks the system for the next run. Safe to call repeatedly: a new request
    /// for the same identifier replaces the pending one.
    func schedule(now: Date = .now) {
        let request = BGAppRefreshTaskRequest(identifier: Self.identifier)
        request.earliestBeginDate = RefreshSchedule.earliestBeginDate(after: now)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            Log.notifications.error("schedule refresh failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func handle(_ task: BGTask) {
        schedule()                                   // keep the chain going
        let work = Task { @MainActor in
            await self.refresh()
            task.setTaskCompleted(success: !Task.isCancelled)
        }
        task.expirationHandler = { work.cancel() }
    }

    /// Reloads events, rebuilds the reminder window, the widgets and the Watch glance.
    private func refresh() async {
        guard let stores else { return }
        await stores.calendar.load()
        guard !Task.isCancelled else { return }
        await stores.calendar.rescheduleNotifications()
        await stores.refreshWeeklySummary()
        // Apple Health (steps, energy), weigh-ins saved elsewhere, queued taps, then
        // the widgets.
        await outside?.refreshAll()
        // The Watch too, even when the snapshot didn't change (it may have missed one).
        WatchGlanceSender.shared.sendStored()
    }
}
