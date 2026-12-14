import Foundation
import WellnessModels
import WellnessServices

/// Picks up the widget-button taps (§25 H6) and writes them into the real stores:
/// glasses of water to their day, "Mark done" to the calendar occurrence. The app
/// calls `drain()` at launch and each time it becomes active, before the widget
/// snapshot is rebuilt. A tap is removed from the queue only once it is written,
/// so a failed save is tried again next time.
@MainActor
public final class WidgetActionInbox {
    private let queue: WidgetActionQueue
    private let water: WaterFeatureStore
    private let calendar: CalendarFeatureStore
    private let fasting: FastingFeatureStore?
    private let meals: MealFeatureStore?
    private let calendarSystem: Calendar

    public init(
        queue: WidgetActionQueue = WidgetActionQueue(),
        water: WaterFeatureStore,
        calendar: CalendarFeatureStore,
        fasting: FastingFeatureStore? = nil,
        meals: MealFeatureStore? = nil,
        calendarSystem: Calendar = .wellnessGregorian
    ) {
        self.meals = meals
        self.queue = queue
        self.water = water
        self.calendar = calendar
        self.fasting = fasting
        self.calendarSystem = calendarSystem
    }

    /// Writes every pending tap. Returns how many were written.
    @discardableResult
    public func drain() async -> Int {
        let actions = queue.pending()
        guard !actions.isEmpty else { return 0 }
        var written = Set<String>()

        // Water: one save per day, however many taps.
        let waterByDay = Dictionary(grouping: actions.filter { $0.kind == .addWater }, by: \.day)
        for day in waterByDay.keys.sorted() {
            let taps = waterByDay[day] ?? []
            if await water.addGlasses(taps.count, on: day, times: taps.map(\.at).sorted()) {
                written.formUnion(taps.map(\.id))
            }
        }

        for action in actions {
            guard case .markDone(let eventId) = action.kind else { continue }
            do {
                try await calendar.completeEvent(eventId, on: action.day.startOfDay(calendar: calendarSystem))
                written.insert(action.id)
            } catch {
                // Left in the queue; tried again on the next activation.
            }
        }

        // Start / stop fast, in the order they were tapped. A start refused because a
        // fast is already running (or a stop with none) is done: the state it asked
        // for already holds. Only a failed save stays queued.
        if let fasting {
            for action in actions {
                switch action.kind {
                case .startFast:
                    await fasting.load()
                    if fasting.active != nil {
                        written.insert(action.id)
                    } else if await fasting.start(
                        preset: fasting.preset, customHours: nil, startedAt: action.at) {
                        written.insert(action.id)
                    }
                case .stopFast:
                    await fasting.load()
                    if fasting.active == nil {
                        written.insert(action.id)
                    } else if await fasting.stop(endedAt: action.at) {
                        written.insert(action.id)
                    }
                default:
                    break
                }
            }
        }

        if let meals {
            written.formUnion(await logMeals(actions, into: meals))
        }

        queue.remove(ids: written)
        return written.count
    }

    /// Favourite meals tapped on a widget or a control (§25), logged through the same
    /// path as "use template" in the app (`mealFromTemplate`), dated the day and time of
    /// the tap. The meal's id comes from the tap's, so a replayed queue (a crash between
    /// saving and clearing) finds it already logged instead of logging it twice. A
    /// template deleted since is dropped; a failed save stays queued.
    static func mealId(for action: WidgetAction) -> String { "widget-meal-\(action.id)" }

    private func logMeals(_ actions: [WidgetAction], into meals: MealFeatureStore) async -> Set<String> {
        let taps = actions.filter { if case .logMeal = $0.kind { true } else { false } }
        guard !taps.isEmpty else { return [] }
        if meals.mealTemplates.isEmpty { await meals.loadTemplates() }
        if meals.foods.isEmpty { await meals.loadFoods() }
        var written = Set<String>()
        for action in taps {
            guard case .logMeal(let templateId, _, _, _, _) = action.kind else { continue }
            let id = Self.mealId(for: action)
            if await meals.meal(byId: id) != nil { written.insert(action.id); continue }
            guard let template = meals.mealTemplates.first(where: { $0.id == templateId }) else {
                written.insert(action.id)          // gone: nothing to log
                continue
            }
            var meal = meals.mealFromTemplate(template)
            meal.id = id
            meal.date = action.day.intValue
            meal.loggedAt = action.at
            meal.items = meal.items.map { var item = $0; item.mealId = id; return item }
            guard !meal.items.isEmpty else { written.insert(action.id); continue }
            meals.templateLinks?.record(mealId: id, templateId: template.id, day: meal.date,
                                        today: meal.date)
            do {
                try await meals.addMeal(meal)
                written.insert(action.id)
            } catch {
                // Left in the queue; tried again on the next activation.
            }
        }
        return written
    }
}
