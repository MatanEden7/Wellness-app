import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessServices

// Widget snapshot building (WID-1), staleness (WID-4) and the store the widgets read,
// all against a fixed `now`.

// 2026-09-30 is a Wednesday, so its Sunday-first week starts on 2026-09-27.
private let now = at(2026, 9, 30, 12, 0)
private let targets = EffectiveTargets(kcal: 2200, protein: 150, carbs: 250, fat: 70)

private func meal(_ id: String, _ date: Int, kcal: Double, protein: Double = 0) -> Meal {
    Fixture.meal(id: id, date: date, name: id, items: [
        Fixture.mealItem(id: id + "i", mealId: id, foodId: "f", kcal: kcal, protein: protein, carbs: 10, fat: 5)
    ])
}

private func session(_ id: String, day: Date, ended: Bool = true) -> WorkoutSession {
    Fixture.session(id: id, startedAt: day, endedAt: ended ? day.addingTimeInterval(3600) : nil)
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

@Suite("WidgetSnapshot progress")
struct WidgetSnapshotProgressTests {
    @Test("progress is intake over goal")
    func fraction() {
        let s = WidgetSnapshot(todayKcal: 550, kcalGoal: 2200, todayProtein: 75, proteinGoal: 150)
        #expect(s.kcalProgress == 0.25)
        #expect(s.proteinProgress == 0.5)
    }

    @Test("progress stops at 1 when the goal is exceeded")
    func capped() {
        let s = WidgetSnapshot(todayKcal: 3000, kcalGoal: 2200, todayProtein: 151, proteinGoal: 150)
        #expect(s.kcalProgress == 1)
        #expect(s.proteinProgress == 1)
    }

    @Test("a zero goal reads as no progress, not a division by zero")
    func zeroGoal() {
        let s = WidgetSnapshot(todayKcal: 500, kcalGoal: 0, todayProtein: 40, proteinGoal: 0)
        #expect(s.kcalProgress == 0)
        #expect(s.proteinProgress == 0)
    }

    @Test("an empty snapshot has no progress")
    func empty() {
        #expect(WidgetSnapshot(updatedAt: now).kcalProgress == 0)
        #expect(WidgetSnapshot(updatedAt: now).proteinProgress == 0)
    }
}

@Suite("WidgetSnapshotStore")
struct WidgetSnapshotStoreTests {
    private func snapshot(updated: Date = now) -> WidgetSnapshot {
        WidgetSnapshot(todayKcal: 1800, kcalGoal: 2200, todayProtein: 120, proteinGoal: 150,
                       todayCarbs: 200, todayFat: 60, workoutStreak: 4, lastWorkoutDate: at(2026, 9, 29, 19),
                       nextEvents: [WidgetEvent(id: "b", title: "Dinner", type: "meal", scheduledAt: at(2026, 9, 30, 19))],
                       weekAdherence: [WidgetDayStatus(dayOfWeek: 1, mealsLogged: true, workoutDone: true)],
                       updatedAt: updated)
    }

    @Test("nothing saved loads as nil")
    func emptyLoad() {
        let d = TestDefaults.make()
        #expect(WidgetSnapshotStore.load(defaults: d) == nil)
        #expect(WidgetSnapshotStore.loadResolved(at: now, defaults: d) == nil)
    }

    @Test("save then load returns every field")
    func roundTrip() throws {
        let d = TestDefaults.make()
        WidgetSnapshotStore.save(snapshot(), defaults: d)
        let s = try #require(WidgetSnapshotStore.load(defaults: d))
        #expect(s.todayKcal == 1800 && s.kcalGoal == 2200 && s.todayProtein == 120 && s.proteinGoal == 150)
        #expect(s.todayCarbs == 200 && s.todayFat == 60)
        #expect(s.workoutStreak == 4 && s.lastWorkoutDate == at(2026, 9, 29, 19))
        #expect(s.nextEvents.map(\.id) == ["b"] && s.nextEvents.first?.scheduledAt == at(2026, 9, 30, 19))
        #expect(s.weekAdherence.first?.dayOfWeek == 1 && s.weekAdherence.first?.score == 2)
        #expect(s.updatedAt == now)
    }

    @Test("a second save replaces the first")
    func overwrite() throws {
        let d = TestDefaults.make()
        WidgetSnapshotStore.save(snapshot(), defaults: d)
        var next = snapshot()
        next.todayKcal = 100
        WidgetSnapshotStore.save(next, defaults: d)
        #expect(try #require(WidgetSnapshotStore.load(defaults: d)).todayKcal == 100)
    }

    @Test("clear forgets the snapshot")
    func clear() {
        let d = TestDefaults.make()
        WidgetSnapshotStore.save(snapshot(), defaults: d)
        WidgetSnapshotStore.clear(defaults: d)
        #expect(WidgetSnapshotStore.load(defaults: d) == nil)
    }

    @Test("stored data that is not a snapshot loads as nil")
    func corrupt() {
        let d = TestDefaults.make()
        d.set(Data("not a snapshot".utf8), forKey: "widget_snapshot")
        #expect(WidgetSnapshotStore.load(defaults: d) == nil)
    }

    @Test("loadResolved keeps today's intake on the day it was written, at either end of the day", arguments: [
        at(2026, 9, 30, 8), at(2026, 9, 30, 23, 30),
    ])
    func resolvedSameDay(at date: Date) throws {
        let d = TestDefaults.make()
        WidgetSnapshotStore.save(snapshot(updated: at(2026, 9, 30, 7)), defaults: d)
        let s = try #require(WidgetSnapshotStore.loadResolved(at: date, defaults: d))
        #expect(s.todayKcal == 1800 && s.todayProtein == 120)
    }

    @Test("loadResolved on the next day zeroes intake and keeps the goals")
    func resolvedNextDay() throws {
        let d = TestDefaults.make()
        WidgetSnapshotStore.save(snapshot(updated: at(2026, 9, 30, 23, 30)), defaults: d)
        let s = try #require(WidgetSnapshotStore.loadResolved(at: at(2026, 10, 1, 0, 5), defaults: d))
        #expect(s.todayKcal == 0 && s.todayProtein == 0 && s.todayCarbs == 0 && s.todayFat == 0)
        #expect(s.kcalGoal == 2200 && s.proteinGoal == 150)
    }

    @Test("the timeline needs an entry now and one at the next midnight", arguments: [
        (at(2026, 9, 30, 8), at(2026, 10, 1, 0, 0)),
        (at(2026, 9, 30, 23, 30), at(2026, 10, 1, 0, 0)),
        (at(2026, 12, 31, 23, 30), at(2027, 1, 1, 0, 0)),
    ])
    func timeline(from start: Date, midnight: Date) {
        #expect(WidgetSnapshotStore.timelineDates(from: start) == [start, midnight])
    }
}
