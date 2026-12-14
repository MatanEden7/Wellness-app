import Testing
import Foundation
@preconcurrency import UserNotifications
import WellnessModels
import WellnessDomain
import WellnessTestSupport
@testable import WellnessServices

@Suite("AreaChoices — what to show (L14)")
struct AreaChoicesTests {

    @Test("everything is shown by default")
    func defaultsAllOn() {
        let c = AreaChoices.allOn
        #expect(AppArea.allCases.allSatisfy(c.shows))
        #expect(c.shownMainAreas == [.meals, .workouts, .sleep])
    }

    @Test("the last main area can't be hidden; others can")
    func lastMainAreaStays() {
        var c = AreaChoices.allOn.setting(.workouts, shown: false).setting(.sleep, shown: false)
        #expect(c.shownMainAreas == [.meals])
        #expect(!c.canHide(.meals))
        #expect(c.canHide(.insights))
        #expect(c.canHide(.workouts))   // already hidden
        c = c.setting(.meals, shown: false)
        #expect(c.meals, "hiding the last main area is refused")
        c = c.setting(.bodyWeight, shown: false).setting(.schedule, shown: false).setting(.insights, shown: false)
        #expect(!c.bodyWeight && !c.schedule && !c.insights)
    }

    @Test("a stored state with every main area hidden brings Meals back")
    func repairsAllMainHidden() {
        let c = AreaChoices(hidden: [.meals, .workouts, .sleep, .insights])
        #expect(c.meals && !c.workouts && !c.sleep && !c.insights)
    }

    @Test("turning an area back on restores it")
    func turnBackOn() {
        let c = AreaChoices.allOn.setting(.sleep, shown: false).setting(.sleep, shown: true)
        #expect(c == .allOn)
    }

    @Test("with the flag off the app shows everything, whatever is stored")
    func flagOff() {
        let stored = AreaChoices(hidden: [.meals, .insights])
        #expect(AreaChoices.effective(stored: stored, featureOn: false) == .allOn)
        #expect(AreaChoices.effective(stored: stored, featureOn: true) == stored)
    }

    @Test("reminders need the area and the schedule; the daily sleep reminder only Sleep")
    func reminders() {
        let noWorkouts = AreaChoices(hidden: [.workouts])
        #expect(noWorkouts.remindsFor(.meal) && noWorkouts.remindsFor(.sleep))
        #expect(!noWorkouts.remindsFor(.workout))
        let noSchedule = AreaChoices(hidden: [.schedule])
        #expect(EventType.allCases.allSatisfy { !noSchedule.remindsFor($0) })
        #expect(noSchedule.remindsSleepDaily)
        #expect(!AreaChoices(hidden: [.sleep]).remindsSleepDaily)
    }

    @Test("every insight names its areas; cross-area ones need both")
    func insightAreas() {
        for kind in InsightKind.allCases { _ = AreaChoices.areas(for: kind) }   // exhaustive
        let noSleep = AreaChoices(hidden: [.sleep])
        #expect(!noSleep.allows(.sleepDebt))
        #expect(!noSleep.allows(.sleepPerformance))
        #expect(noSleep.allows(.plateau))
        #expect(noSleep.allows(.consistencyWin))
        let noWeight = AreaChoices(hidden: [.bodyWeight])
        #expect(!noWeight.allows(.consistencyWeight))
        #expect(noWeight.allows(.proteinStrength))
        let noMeals = AreaChoices(hidden: [.meals])
        let kept = noMeals.filter([
            Insight(kind: .calorieDrift, tone: .warning),
            Insight(kind: .plateau, tone: .neutral),
            Insight(kind: .proteinStrength, tone: .positive),
        ])
        #expect(kept.map(\.kind) == [.plateau])
    }

    @Test("Live Activities follow Workouts and Sleep")
    func liveActivities() {
        let c = AreaChoices(hidden: [.workouts])
        #expect(!c.workoutLiveActivity && c.sleepLiveActivity)
    }

    // MARK: Weekly summary

    @Test("the weekly summary keeps only shown areas, nil when nothing is left")
    func weeklySummary() {
        let full = WeeklySummary(workouts: 3, averageKcal: 2100, weightChangeKg: -0.4, loggedDays: 6, metWorkoutGoal: true)
        #expect(AreaChoices.allOn.limit(full) == full)
        let noWorkouts = AreaChoices(hidden: [.workouts]).limit(full)
        #expect(noWorkouts?.workouts == 0)
        #expect(noWorkouts?.metWorkoutGoal == false)
        #expect(noWorkouts?.averageKcal == 2100)
        let noMealsNoWeight = AreaChoices(hidden: [.meals, .bodyWeight]).limit(full)
        #expect(noMealsNoWeight?.averageKcal == nil && noMealsNoWeight?.weightChangeKg == nil)
        let onlyWorkouts = WeeklySummary(workouts: 2, averageKcal: nil, weightChangeKg: nil, loggedDays: 3, metWorkoutGoal: false)
        #expect(AreaChoices(hidden: [.workouts]).limit(onlyWorkouts) == nil)
    }

    // MARK: Widgets

    @Test("the widget snapshot drops hidden areas' events, marks and streak")
    func widgetSnapshot() {
        let now = at(2026, 3, 10, 8)
        let snapshot = WidgetSnapshot(
            workoutStreak: 4, lastWorkoutDate: now,
            nextEvents: [
                WidgetEvent(id: "m", title: "Lunch", type: "meal", scheduledAt: now),
                WidgetEvent(id: "w", title: "Legs", type: "workout", scheduledAt: now),
            ],
            weekAdherence: [WidgetDayStatus(dayOfWeek: 1, mealsLogged: true, workoutDone: true, sleepLogged: true)],
            updatedAt: now)
        let all = AreaChoices.allOn.apply(to: snapshot)
        #expect(all.hiddenAreas == nil && all.nextEvents.count == 2 && all.workoutStreak == 4)
        #expect(all.shows(.meals))

        let noWorkouts = AreaChoices(hidden: [.workouts]).apply(to: snapshot)
        #expect(noWorkouts.nextEvents.map(\.id) == ["m"])
        #expect(noWorkouts.workoutStreak == 0 && noWorkouts.lastWorkoutDate == nil)
        #expect(noWorkouts.weekAdherence.first?.score == 2)
        #expect(!noWorkouts.shows(.workouts) && noWorkouts.shows(.meals))

        let noSchedule = AreaChoices(hidden: [.schedule]).apply(to: snapshot)
        #expect(noSchedule.nextEvents.isEmpty)
    }

    @Test("a snapshot saved before hiddenAreas existed decodes as everything shown")
    func oldSnapshotDecodes() throws {
        let data = try JSONEncoder().encode(WidgetSnapshot(updatedAt: at(2026, 3, 10)))
        var json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        json.removeValue(forKey: "hiddenAreas")
        let old = try JSONDecoder().decode(WidgetSnapshot.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(AppArea.allCases.allSatisfy(old.shows))
    }

    // MARK: Storage

    @Test("stored switches round-trip and travel in the backup")
    func storageAndBackup() {
        let prefs = Preferences(defaults: TestDefaults.make())
        #expect(prefs.areaChoices == .allOn)
        prefs.areaChoices = AreaChoices(hidden: [.sleep, .insights])
        #expect(prefs.areaChoices == AreaChoices(hidden: [.sleep, .insights]))

        let restored = Preferences(defaults: TestDefaults.make())
        restored.restoreAll(from: prefs.encodeAll())
        #expect(restored.areaChoices == AreaChoices(hidden: [.sleep, .insights]))

        prefs.removeAll()
        #expect(prefs.areaChoices == .allOn)
    }
}

// MARK: - Quiet: cancel and rebuild

/// The real coordinator over the recording center, its areas read from a box the
/// test flips — the way the app reads them from `Preferences` on each reschedule.
private final class AreasBox: @unchecked Sendable {
    var value = AreaChoices.allOn
}

private struct QuietRig {
    let center = RecordingNotificationCenter()
    let prefsStore = NotificationPreferencesStore(defaults: TestDefaults.make())
    let areas = AreasBox()
    let coordinator: NotificationCoordinator

    init(sleepReminder: Bool = false) {
        let box = areas
        coordinator = NotificationCoordinator(
            scheduler: NotificationScheduler(center: center, calendar: .wellnessGregorian),
            prefsStore: prefsStore, areas: { box.value })
        prefsStore.save(NotificationPrefs(sleepEnabled: sleepReminder))
    }

    func reschedule(_ events: [ScheduledEvent], now: Date) async {
        await coordinator.rescheduleAll(events: events, occurrences: [], language: .hebrew, now: now)
    }

    func pending(_ eventId: String) -> [String] {
        center.identifiers.filter { $0.hasPrefix("occ_\(eventId)_") }
    }
}

@Suite("AreaChoices — reminders cancelled and rebuilt (L14)")
struct AreaQuietTests {
    /// 2026-03-10 is a Tuesday.
    private let now = at(2026, 3, 10, 8)
    private let lunch = Fixture.event(id: "lunch", title: "Lunch", type: .meal,
                                      scheduledAt: at(2026, 3, 10, 13), recurrence: .daily)
    private let legs = Fixture.event(id: "legs", title: "Legs", type: .workout,
                                     scheduledAt: at(2026, 3, 10, 18), recurrence: .daily)

    @Test("hiding Workouts cancels its reminders and keeps the others; showing it rebuilds them")
    func workoutsOffThenOn() async {
        let rig = QuietRig()
        await rig.reschedule([lunch, legs], now: now)
        let workoutCount = rig.pending("legs").count
        #expect(workoutCount > 0)
        let mealCount = rig.pending("lunch").count

        rig.areas.value = AreaChoices(hidden: [.workouts])
        await rig.reschedule([lunch, legs], now: now)
        #expect(rig.pending("legs").isEmpty)
        // The freed slots under iOS's 64-request cap go to the shown area.
        #expect(rig.pending("lunch").count >= mealCount)

        rig.areas.value = .allOn
        await rig.reschedule([lunch, legs], now: now)
        #expect(rig.pending("legs").count == workoutCount)
    }

    @Test("hiding the schedule silences every event reminder, not the daily sleep reminder")
    func scheduleOff() async {
        let rig = QuietRig(sleepReminder: true)
        rig.areas.value = AreaChoices(hidden: [.schedule])
        await rig.reschedule([lunch, legs], now: now)
        #expect(rig.pending("lunch").isEmpty && rig.pending("legs").isEmpty)
        #expect(!rig.pending(NotificationCoordinator.sleepReminderEventId).isEmpty)
    }

    @Test("hiding Sleep cancels the daily sleep reminder; showing it again brings it back")
    func sleepOffThenOn() async {
        let rig = QuietRig(sleepReminder: true)
        await rig.reschedule([lunch], now: now)
        let count = rig.pending(NotificationCoordinator.sleepReminderEventId).count
        #expect(count > 0)
        rig.areas.value = AreaChoices(hidden: [.sleep])
        await rig.reschedule([lunch], now: now)
        #expect(rig.pending(NotificationCoordinator.sleepReminderEventId).isEmpty)
        rig.areas.value = .allOn
        await rig.reschedule([lunch], now: now)
        #expect(rig.pending(NotificationCoordinator.sleepReminderEventId).count == count)
    }

    @Test("pure expansion leaves out a hidden area's occurrences")
    func expandFilters() {
        let prefs = NotificationPrefs(sleepEnabled: false)
        let all = NotificationCoordinator.expand(events: [lunch, legs], prefs: prefs, language: .hebrew, now: now)
        let noMeals = NotificationCoordinator.expand(
            events: [lunch, legs], prefs: prefs, areas: AreaChoices(hidden: [.meals]), language: .hebrew, now: now)
        #expect(Set(all.map(\.event.id)) == ["lunch", "legs"])
        #expect(Set(noMeals.map(\.event.id)) == ["legs"])
    }
}

@Suite("AreaChoices — the first plan (L14)")
struct AreaFirstPlanTests {
    @Test("setup plans no events for an area the person doesn't track")
    func planSkipsHiddenAreas() {
        let events = [
            Fixture.event(id: "m", type: .meal), Fixture.event(id: "w", type: .workout),
            Fixture.event(id: "s", type: .sleep),
        ]
        #expect(AreaChoices.allOn.plan(events).map(\.id) == ["m", "w", "s"])
        #expect(AreaChoices(hidden: [.workouts]).plan(events).map(\.id) == ["m", "s"])
        #expect(AreaChoices(hidden: [.meals, .sleep]).plan(events).map(\.id) == ["w"])
    }

    @Test("a monthly-report highlight shows only while its area does; the Home insights card follows Insights")
    func monthlyHighlightsAndInsightsCard() {
        let highlights: [(MonthlyHighlight, AppArea)] = [
            (.moreWorkouts(2), .workouts), (.records(1), .workouts),
            (.moreCompleteDays(3), .meals), (.moreSleep(0.5), .sleep),
            (.weightTowardGoal(-1), .bodyWeight), (.weightSteady, .bodyWeight),
        ]
        for (highlight, area) in highlights {
            #expect(AreaChoices.allOn.allows(highlight), "\(highlight)")
            #expect(AreaChoices(hidden: [area]).allows(highlight) == false, "\(highlight)")
        }
        #expect(AreaChoices.allOn.showsHomeInsights)
        #expect(AreaChoices(hidden: [.insights]).showsHomeInsights == false)
    }
}
