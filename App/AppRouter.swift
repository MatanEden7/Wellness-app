import Foundation
import WellnessModels
import WellnessServices
import WellnessStores
import WellnessUI

/// Routes notification taps and actions to real behavior (NTF-4).
///
/// The app delegate can be handed an action before the stores have loaded (a
/// cold start from an action button), so work is queued until `attach` is called
/// after the first load, then drained in order. (The tab/path router itself is
/// `WellnessUI.AppRouter`, shared with the shell.)
///
/// Actions that need no screen (log / skip a meal, start / stop sleep) run in the
/// background and are awaited by the delegate, so they work from the Apple Watch
/// and the lock screen without opening the app. They use `backgroundStores`, set
/// when the store opens, which can be before any view exists: a background launch
/// never shows a window, so `attach` would never come.
@MainActor
final class NotificationActionHandler {
    static let shared = NotificationActionHandler()

    private var stores: AppStores?
    private var router: AppRouter?
    private var pending: [@MainActor (AppStores, AppRouter) async -> Void] = []
    private var backgroundStores: AppStores?

    /// As soon as the store is open (`AppEnvironment.init`), with or without UI.
    func attachBackground(stores: AppStores) {
        backgroundStores = stores
    }

    func attach(stores: AppStores, router: AppRouter) {
        self.stores = stores
        self.router = router
        let queued = pending
        pending.removeAll()
        Task {
            for work in queued { await work(stores, router) }
        }
    }

    private func enqueue(_ work: @escaping @MainActor (AppStores, AppRouter) async -> Void) {
        if let stores, let router {
            Task { await work(stores, router) }
        } else {
            pending.append(work)
        }
    }

    // MARK: Actions

    /// "Approve" on a meal reminder: log the planned meal and link it to today's
    /// occurrence. A second approve for the same day is a no-op.
    func mealApprove(eventId: String, templateId: String?, title: String?, now: Date = .now) async {
        guard let stores = backgroundStores ?? stores else { return }
        do {
            await stores.calendar.load()
            await stores.meals.loadFoods()
            await stores.meals.loadTemplates()
            let today = stores.calendar.eventsForDate(now)
            if today.first(where: { $0.id == eventId })?.status == .completed { return }

            let name = title ?? today.first(where: { $0.id == eventId })?.title ?? ""
            var meal: Meal
            if let templateId, let template = stores.meals.mealTemplates.first(where: { $0.id == templateId }) {
                meal = stores.meals.mealFromTemplate(template)
            } else {
                meal = Meal(id: UUID().uuidString, date: 0, name: name)
            }
            meal.date = LocalDate(now).intValue
            meal.sourceEventId = eventId
            do {
                try await stores.meals.addMeal(meal)
                try await stores.calendar.linkLog(eventId: eventId, on: now, logId: meal.id)
            } catch {
                Log.notifications.error("meal approve failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    /// "Remove" on a meal reminder: skip today's occurrence only.
    func mealRemove(eventId: String, now: Date = .now) async {
        await skipOccurrence(eventId: eventId, now: now)
    }

    /// "Skip today" / "Skip tonight" on any reminder: skip that day's occurrence
    /// only, the series stays (P2 — works from the Watch, app in the background).
    func skipOccurrence(eventId: String, now: Date = .now) async {
        guard let stores = backgroundStores ?? stores else { return }
        await stores.calendar.load()
        do {
            try await stores.calendar.deleteEvent(id: eventId, scope: .occurrence, on: now)
        } catch {
            Log.notifications.error("skip failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// "Done" on a workout reminder: complete today's occurrence without opening
    /// a session (the user trained without logging it). Already done → no-op.
    func markDone(eventId: String, now: Date = .now) async {
        guard let stores = backgroundStores ?? stores else { return }
        await stores.calendar.load()
        if stores.calendar.eventsForDate(now).first(where: { $0.id == eventId })?.status == .completed { return }
        do {
            try await stores.calendar.completeEvent(eventId, on: now)
        } catch {
            Log.notifications.error("mark done failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// "Start Workout": resume the open session if there is one (never two),
    /// otherwise start one from the event's template, then open it.
    func workoutStart(eventId: String, templateId: String?, now: Date = .now) {
        enqueue { stores, router in
            if let active = stores.workouts.activeSession {
                router.navigate(to: .workoutSession(id: active.id), in: .workouts)
                return
            }
            do {
                let session = try await stores.workouts.startSession(templateId: templateId)
                try? await stores.calendar.linkLog(eventId: eventId, on: now, logId: session.id)
                router.navigate(to: .workoutSession(id: session.id), in: .workouts)
            } catch {
                Log.notifications.error("workout start failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    func sleepStart(eventId: String, now: Date = .now) async {
        guard let stores = backgroundStores ?? stores else { return }
        await stores.sleep.load()
        guard stores.sleep.activeSleep == nil else { return }
        do {
            await stores.calendar.load()
            let entry = try await stores.sleep.startSleep()
            try? await stores.calendar.linkLog(eventId: eventId, on: now, logId: entry.id)
        } catch {
            Log.notifications.error("sleep start failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    func sleepStop() async {
        guard let stores = backgroundStores ?? stores else { return }
        await stores.sleep.load()
        guard let active = stores.sleep.activeSleep else { return }
        do { try await stores.sleep.stopSleep(active.id) } catch {
            Log.notifications.error("sleep stop failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Tapping the notification body opens the relevant tab.
    /// A tapped notification that carries its own link (the weekly summary → Analytics).
    func open(link: WellnessDeepLink) {
        enqueue { _, router in router.open(link) }
    }

    func tapped(type: EventType) {
        enqueue { _, router in
            switch type {
            case .meal: router.select(.meals)
            case .workout: router.select(.workouts)
            case .sleep: router.select(.sleep)
            }
        }
    }
}
