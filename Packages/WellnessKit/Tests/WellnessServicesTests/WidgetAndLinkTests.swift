import Testing
import Foundation
import WellnessModels
@testable import WellnessServices

// Widget snapshot building (WID-1), staleness (WID-4), deep links (WID-4 / INT-1)
// and the Live Activity summary (WID-2), all against a fixed `now`.

private let cal = Calendar.wellnessGregorian

private func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12, _ min: Int = 0) -> Date {
    cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
}

// 2026-09-30 is a Wednesday, so its Sunday-first week starts on 2026-09-27.
private let now = at(2026, 9, 30, 12, 0)
private let targets = EffectiveTargets(kcal: 2200, protein: 150, carbs: 250, fat: 70)

private func meal(_ id: String, _ date: Int, kcal: Double, protein: Double = 0) -> Meal {
    Meal(id: id, date: date, name: id, items: [
        MealItem(id: id + "i", mealId: id, foodId: "f", amount: 1, kcal: kcal, protein: protein, carbs: 10, fat: 5)
    ])
}

private func session(_ id: String, day: Date, ended: Bool = true) -> WorkoutSession {
    WorkoutSession(id: id, startedAt: day, endedAt: ended ? day.addingTimeInterval(3600) : nil)
}

@Suite("WidgetSnapshotBuilder")
struct WidgetSnapshotBuilderTests {
    @Test func todayTotalsUseOnlyTodaysMealsAndTheEffectiveTargets() {
        let input = WidgetSnapshotBuilder.Input(
            meals: [meal("a", 20260930, kcal: 500, protein: 30), meal("b", 20260930, kcal: 300, protein: 20),
                    meal("old", 20260929, kcal: 900)],
            targets: targets)
        let s = WidgetSnapshotBuilder.build(input, now: now)
        #expect(s.todayKcal == 800)
        #expect(s.todayProtein == 50)
        #expect(s.todayCarbs == 20)
        #expect(s.kcalGoal == 2200 && s.proteinGoal == 150)
        #expect(s.updatedAt == now)
    }

    @Test func weekIsSundayFirstAndMarksEachLoggedKind() {
        let input = WidgetSnapshotBuilder.Input(
            meals: [meal("m", 20260927, kcal: 100), meal("w", 20260930, kcal: 100)],
            sessions: [session("s", day: at(2026, 9, 28, 18))],
            sleep: [SleepEntry(id: "z", startedAt: at(2026, 9, 28, 23), endedAt: at(2026, 9, 29, 7))],
            targets: targets)
        let week = WidgetSnapshotBuilder.build(input, now: now).weekAdherence
        #expect(week.map(\.dayOfWeek) == [1, 2, 3, 4, 5, 6, 7])      // Sunday … Saturday
        #expect(week[0].mealsLogged && !week[0].workoutDone)          // Sun 27th
        #expect(week[1].workoutDone && !week[1].mealsLogged)          // Mon 28th
        #expect(week[2].sleepLogged)                                  // the night ends Tue 29th
        #expect(week[3].mealsLogged)                                  // Wed 30th
        #expect(week[4].score == 0 && week[6].score == 0)             // future days
    }

    @Test func streakCountsBackFromTodayOrYesterday() {
        let today = LocalDate(now)
        let days = [at(2026, 9, 30), at(2026, 9, 29), at(2026, 9, 28)]
        #expect(WidgetSnapshotBuilder.workoutStreak(sessions: days.map { session(UUID().uuidString, day: $0) }, today: today) == 3)
        // Today not done yet: the streak is still alive through yesterday.
        #expect(WidgetSnapshotBuilder.workoutStreak(sessions: days.dropFirst().map { session(UUID().uuidString, day: $0) }, today: today) == 2)
        // A gap yesterday breaks it; an unfinished session doesn't count.
        #expect(WidgetSnapshotBuilder.workoutStreak(sessions: [session("x", day: at(2026, 9, 28))], today: today) == 0)
        #expect(WidgetSnapshotBuilder.workoutStreak(sessions: [session("y", day: at(2026, 9, 30), ended: false)], today: today) == 0)
    }

    @Test func nextEventsUseOccurrenceTimesSkipDoneAndPastAndKeepOrder() {
        // A daily 18:00 workout that began weeks ago, and a one-off meal at 08:00 today (already past).
        let daily = ScheduledEvent(id: "w", title: "Lift", type: .workout, scheduledAt: at(2026, 9, 1, 18), recurrenceType: .daily)
        let past = ScheduledEvent(id: "m", title: "Breakfast", type: .meal, scheduledAt: at(2026, 9, 30, 8))
        var done = ScheduledEvent(id: "d", title: "Done", type: .meal, scheduledAt: at(2026, 9, 30, 13))
        done.status = .completed
        let today = LocalDate(now)
        let upcoming: [LocalDate: [ScheduledEvent]] = [today: [daily, past, done], today.adding(days: 1): [daily]]
        let events = WidgetSnapshotBuilder.nextEvents(upcoming, now: now)
        #expect(events.map(\.scheduledAt) == [at(2026, 9, 30, 18), at(2026, 10, 1, 18)])
        #expect(Set(events.map(\.id)).count == 2)                     // same event, different days
        #expect(events.allSatisfy { $0.type == "workout" })
    }

    @Test func nextEventsAreCapped() {
        let events = (0..<12).map { ScheduledEvent(id: "e\($0)", title: "E", type: .meal, scheduledAt: at(2026, 9, 30, 13, $0)) }
        let out = WidgetSnapshotBuilder.nextEvents([LocalDate(now): events], now: now)
        #expect(out.count == WidgetSnapshotBuilder.maxEvents)
    }
}

@Suite("WidgetSnapshot staleness")
struct WidgetSnapshotStalenessTests {
    private func snapshot(updated: Date) -> WidgetSnapshot {
        WidgetSnapshot(todayKcal: 1800, kcalGoal: 2200, todayProtein: 120, proteinGoal: 150,
                       workoutStreak: 4, lastWorkoutDate: at(2026, 9, 29, 19),
                       nextEvents: [WidgetEvent(id: "a", title: "Old", type: "meal", scheduledAt: at(2026, 9, 29, 8)),
                                    WidgetEvent(id: "b", title: "New", type: "meal", scheduledAt: at(2026, 9, 30, 19))],
                       weekAdherence: [WidgetDayStatus(dayOfWeek: 1, mealsLogged: true)],
                       updatedAt: updated)
    }

    @Test func todaysValuesAreKeptWhenWrittenToday() {
        let s = snapshot(updated: at(2026, 9, 30, 9)).resolved(at: now)
        #expect(s.todayKcal == 1800 && s.todayProtein == 120 && s.kcalGoal == 2200)
        #expect(s.nextEvents.map(\.id) == ["b"])                      // past event dropped
        #expect(s.weekAdherence.count == 1)
    }

    @Test func yesterdaysIntakeReadsAsZeroButGoalsAndAliveStreakStay() {
        let s = snapshot(updated: at(2026, 9, 29, 21)).resolved(at: now)
        #expect(s.todayKcal == 0 && s.todayProtein == 0 && s.todayCarbs == 0 && s.todayFat == 0)
        #expect(s.kcalGoal == 2200)
        #expect(s.workoutStreak == 4)                                 // worked out yesterday: alive
    }

    @Test func aStreakWithNoWorkoutYesterdayOrTodayReadsAsZero() {
        var s = snapshot(updated: at(2026, 9, 27, 21))
        s.lastWorkoutDate = at(2026, 9, 27, 19)
        #expect(s.resolved(at: now).workoutStreak == 0)
    }

    @Test func aWeekFromEarlierIsNotShown() {
        let s = snapshot(updated: at(2026, 9, 22, 21)).resolved(at: now)   // the previous week
        #expect(s.weekAdherence.isEmpty)
    }
}

@Suite("Deep links")
struct DeepLinkTests {
    @Test func everyLinkRoundTripsThroughItsURL() {
        for link in [WellnessDeepLink.dashboard, .meals, .newMeal, .workouts, .sleep, .calendar, .analytics] {
            #expect(WellnessDeepLink(url: link.url) == link)
        }
    }

    @Test func unknownOrForeignURLsAreIgnored() {
        #expect(WellnessDeepLink(url: URL(string: "https://example.com/tab/meals")!) == nil)
        #expect(WellnessDeepLink(url: URL(string: "wellness://tab/unknown")!) == nil)
        #expect(WellnessDeepLink(url: URL(string: "wellness://")!) == nil)
        #expect(WellnessDeepLink(url: URL(string: "WELLNESS://TAB/Meals")!) == .meals)
    }

    @Test func pendingLinkIsTakenOnce() {
        let suite = "test.pending.\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let store = PendingDeepLinkStore(suiteName: suite)
        #expect(store.take() == nil)
        store.set(.sleep)
        #expect(store.take() == .sleep)
        #expect(store.take() == nil)
    }
}

@Suite("LiveActivityPlanner")
struct LiveActivityPlannerTests {
    private let squat = Exercise(id: "sq", name: "Squat")
    private let bench = Exercise(id: "bp", name: "Bench")
    private func template() -> WorkoutTemplate {
        WorkoutTemplate(id: "t", name: "Push/Legs", exercises: [
            TemplateExercise(id: "1", templateId: "t", exerciseId: "sq", orderIndex: 0, defaultSets: 3),
            TemplateExercise(id: "r", templateId: "t", exerciseId: "rest", orderIndex: 1, isRest: true),
            TemplateExercise(id: "2", templateId: "t", exerciseId: "bp", orderIndex: 2, defaultSets: 2),
        ])
    }
    private func sets(_ ids: [String]) -> [SetEntry] {
        ids.enumerated().map { SetEntry(id: "s\($0.offset)", sessionId: "x", exerciseId: $0.element, orderIndex: $0.offset, reps: 5) }
    }

    @Test func startsOnTheFirstExerciseAndCountsRestRowsOut() {
        let s = LiveActivityPlanner.workoutSummary(
            session: WorkoutSession(id: "x", templateId: "t", startedAt: now), template: template(),
            exercises: [squat, bench], restEndDate: nil, now: now)
        #expect(s.exerciseName == "Squat" && s.currentSet == 1 && s.totalSets == 5)
        #expect(s.templateName == "Push/Legs" && s.restEndDate == nil)
    }

    @Test func advancesToTheNextExerciseAfterItsSetsAreDone() {
        let session = WorkoutSession(id: "x", templateId: "t", startedAt: now, sets: sets(["sq", "sq", "sq", "bp"]))
        let s = LiveActivityPlanner.workoutSummary(
            session: session, template: template(), exercises: [squat, bench], restEndDate: nil, now: now)
        #expect(s.exerciseName == "Bench" && s.currentSet == 5 && s.totalSets == 5)
    }

    @Test func aRunningRestIsKeptAndAFinishedOneIsDropped() {
        let session = WorkoutSession(id: "x", templateId: "t", startedAt: now)
        let running = LiveActivityPlanner.workoutSummary(
            session: session, template: template(), exercises: [squat], restEndDate: now.addingTimeInterval(45), now: now)
        #expect(running.restEndDate == now.addingTimeInterval(45))
        let over = LiveActivityPlanner.workoutSummary(
            session: session, template: template(), exercises: [squat], restEndDate: now.addingTimeInterval(-1), now: now)
        #expect(over.restEndDate == nil)                              // never a negative countdown
    }

    @Test func aSessionWithoutATemplateStillProducesASummary() {
        let session = WorkoutSession(id: "x", startedAt: now, sets: sets(["sq"]))
        let s = LiveActivityPlanner.workoutSummary(session: session, template: nil, exercises: [squat], restEndDate: nil, now: now)
        #expect(s.templateName == "" && s.exerciseName == "Squat" && s.currentSet == 2 && s.totalSets == 2)
    }
}
