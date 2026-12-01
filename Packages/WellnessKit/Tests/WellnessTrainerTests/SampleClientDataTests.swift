import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessTrainer
import WellnessCatalog

@Suite("Sample client data")
struct SampleClientDataTests {
    @Test("every sample client gets a full plan: 3 workouts a week, 3-4 meals a day, nightly sleep")
    func everyClientHasAFullSchedule() {
        for persona in SampleClientData.personas {
            let d = sample(persona.id)
            #expect(d.workoutsPerWeek == 3, "\(persona.name) is not on 3 workouts/week")
            #expect((3...4).contains(d.mealsPerDay), "\(persona.name) has \(d.mealsPerDay) meals/day")

            // Distinct weekdays carrying a workout event.
            let workoutDays = Set(d.events.filter { $0.type == .workout }
                .compactMap { $0.recurrenceDays.first })
            #expect(workoutDays.count == 3)

            // Distinct meal slots per day.
            let mealSlots = Set(d.events.filter { $0.type == .meal }.map(\.title))
            #expect(mealSlots.count == d.mealsPerDay)

            // A sleep event every single day of the window.
            let sleepDays = Set(d.events.filter { $0.type == .sleep }
                .map { civilCal.startOfDay(for: $0.scheduledAt) })
            let span = SampleClientData.weeksOfHistory * 7 + SampleClientData.weeksAhead * 7
            #expect(sleepDays.count >= span - 1, "\(persona.name) is missing sleep nights")
        }
    }

    @Test("generation is deterministic — the same client is the same data next launch")
    func generationIsDeterministic() {
        let fixed = Date(timeIntervalSince1970: 1_760_000_000)
        let a = SampleClientData.dataset(for: "sample-2", now: fixed, timeZone: tz)
        let b = SampleClientData.dataset(for: "sample-2", now: fixed, timeZone: tz)
        #expect(a.workouts.count == b.workouts.count)
        #expect(a.meals.count == b.meals.count)
        #expect(a.workouts.first?.sets.first?.weight == b.workouts.first?.sets.first?.weight)
        #expect(a.meals.first?.items.first?.kcal == b.meals.first?.items.first?.kcal)
    }

    @Test("workouts contain real catalog exercises with progressive loading")
    func workoutsUseRealExercises() throws {
        let d = sample("sample-4")
        let session = try #require(d.workouts.last)
        #expect(session.sets.count == 15)                       // 5 exercises × 3 sets
        #expect(Set(session.sets.map(\.exerciseId)).count == 5)
        for set in session.sets {
            #expect(d.exerciseNames[set.exerciseId] != nil, "unknown exercise id")
            #expect((set.weight ?? 0) > 0)
            #expect((6...12).contains(set.reps))
        }
        // Later sessions are heavier than earlier ones.
        let first = d.workouts.first!.sets.map { $0.weight ?? 0 }.max() ?? 0
        let last = session.sets.map { $0.weight ?? 0 }.max() ?? 0
        #expect(last > first, "no progressive overload across the block")
    }

    @Test("meals contain real foods with plausible composition and portions")
    func mealsAreRealistic() throws {
        let d = sample("sample-2", language: .english)
        let breakfast = try #require(d.meals.first { $0.name == "Breakfast" })
        #expect(breakfast.items.count == 3)
        for item in breakfast.items {
            #expect(d.foodNames[item.foodId] != nil, "unknown food id")
            #expect(item.kcal > 0, "a food logged at 0 kcal means the unit math is wrong")
        }
        // A single meal that lands outside this band means portions or unit maths
        // have drifted — 2,900 kcal dinners were a real bug caught this way.
        for meal in d.meals where !meal.isOffPlanSample {
            let kcal = d.totals(for: meal).kcal
            #expect(kcal > 80 && kcal < 1400, "\(meal.name) came to \(Int(kcal)) kcal")
        }
    }

    @Test("portions respect each food's own unit")
    func portionsRespectServingUnit() {
        // Kefir is priced per ml and was once logged as 191 "units" for 1 kcal;
        // per-piece foods were being handed 150-piece portions.
        let d = sample("sample-5")
        var checked = 0
        for meal in d.meals {
            for item in meal.items {
                guard let food = d.foodMacros[item.foodId] else { continue }
                checked += 1
                switch food.unit.lowercased() {
                case "100g": #expect(item.amount <= 3.0, "\(food.name): \(item.amount * 100)g")
                case "ml":   #expect(item.amount >= 100 && item.amount <= 400)
                default:     #expect(item.amount <= 4, "\(food.name): \(item.amount) × \(food.unit)")
                }
            }
        }
        #expect(checked > 0, "no logged item had macro data to check")
    }

    @Test("each persona produces its intended verdict from generated history alone", arguments: dayClocks)
    func personasProduceTheirVerdicts(_ clock: DayClock) {
        // The verdicts are not asserted anywhere in the fixtures — they fall out of
        // logging behaviour, which is the point.
        let expected: [String: RosterVerdict] = [
            "sample-1": .disengaging,
            "sample-2": .planNeedsChanging,
            "sample-3": .notFollowing,
            "sample-4": .onTrack,
            "sample-5": .onTrack,
        ]
        let label = clock.label, now = clock.now
        for (id, verdict) in expected {
            let entry = sample(id, now: now).rosterEntry(now: now)
            #expect(entry.verdict == verdict,
                    "\(entry.displayName) at \(label): expected \(verdict), got \(entry.verdict)")
        }
    }

    @Test("the client who stopped logging still has a plan running against them")
    func stoppedClientStillHasPlan() {
        // The gap between a plan that keeps arriving and logging that stopped is
        // exactly what the roster reads as disengagement.
        let d = sample("sample-1")
        let a = d.activity(now: morning)
        #expect(a.daysSinceLastLog(now: morning, timeZone: tz) >= 9)
        #expect(!a.missed.isEmpty)
        #expect(!d.events.filter { $0.scheduledAt > morning }.isEmpty)
    }

    @Test("off-plan meals are generated and marked, not mixed into the plan")
    func offPlanMealsAreMarked() {
        let d = sample("sample-2")
        let offPlan = d.meals.filter { $0.isOffPlanSample }
        #expect(!offPlan.isEmpty)
        #expect(d.activity(now: morning).offPlan.count == offPlan.count)
    }

    @Test("generated content is Hebrew by default")
    func contentIsHebrewByDefault() {
        let d = sample("sample-2")

        // Workout names, meal names and sleep titles all come out in Hebrew.
        let workoutTitles = Set(d.events.filter { $0.type == .workout }.map(\.title))
        #expect(workoutTitles.allSatisfy { $0.contains("אימון") },
                "workout names not Hebrew: \(workoutTitles)")

        let mealTitles = Set(d.events.filter { $0.type == .meal }.map(\.title))
        #expect(mealTitles.contains("ארוחת בוקר"))
        #expect(mealTitles.allSatisfy { $0.range(of: "[A-Za-z]", options: .regularExpression) == nil },
                "meal names contain Latin script: \(mealTitles)")

        #expect(d.events.filter { $0.type == .sleep }.allSatisfy { $0.title == "שינה" })
    }

    @Test("exercise and food names are Hebrew too, not just the containers")
    func catalogNamesAreHebrew() throws {
        let d = sample("sample-4")
        let session = try #require(d.workouts.last)
        for set in session.sets {
            let name = try #require(d.exerciseNames[set.exerciseId])
            #expect(name.range(of: "[A-Za-z]", options: .regularExpression) == nil,
                    "exercise still in English: \(name)")
        }
        let meal = try #require(d.meals.first)
        for item in meal.items {
            let name = try #require(d.foodNames[item.foodId])
            #expect(name.range(of: "[A-Za-z]", options: .regularExpression) == nil,
                    "food still in English: \(name)")
        }
    }

    @Test("English is still available when explicitly asked for")
    func englishStillAvailable() {
        let d = sample("sample-2", language: .english)
        #expect(d.events.contains { $0.title == "Breakfast" })
        #expect(d.events.contains { $0.title == "Push Day" })
    }

    @Test("derived rows follow the dataset's language, not the device's")
    func derivedRowsFollowDatasetLanguage() {
        // Sleep and weigh-in rows have no scheduled event to borrow a name from, so
        // they were the ones most likely to leak English into a Hebrew client.
        let he = sample("sample-4").activity(now: morning)
        #expect(he.completed.filter { $0.kind == .sleep }.allSatisfy { $0.title == "שינה" })
        #expect(he.completed.filter { $0.kind == .bodyWeight }.allSatisfy { $0.title == "שקילה" })

        let en = sample("sample-4", language: .english).activity(now: morning)
        #expect(en.completed.filter { $0.kind == .sleep }.allSatisfy { $0.title == "Sleep" })
    }

    @Test("an id that is not a sample persona resolves to nothing, never to Yossi K. (TR-1)")
    func unknownIdHasNoPersona() {
        #expect(SampleClientData.persona(for: "real-client-42") == nil)
        #expect(SampleClientData.persona(for: "sample-2")?.name == "Maya L.")
    }

    @Test("plan counts come from the plan itself, so a dataset needs no persona (TR-1, TR-7)")
    func planCountsAreDerivedFromEvents() {
        func workout(_ id: String, days: [Int], at date: Date) -> ScheduledEvent {
            ScheduledEvent(id: id, title: "w", type: .workout, scheduledAt: date,
                           recurrenceType: .weekly, recurrenceDays: days)
        }
        let meal = { (id: String, title: String) in
            ScheduledEvent(id: id, title: title, type: .meal, scheduledAt: morning,
                           recurrenceType: .daily)
        }
        let real = ClientDataset(
            traineeId: "real-client-42", displayName: "Real", events: [
                workout("a", days: [2, 4, 6], at: morning),       // Mon/Wed/Fri on one event (1 = Sunday)
                workout("b", days: [], at: civil(2026, 9, 20)),   // no days: its own weekday (Sun)
                meal("m1", "Breakfast"), meal("m2", "Lunch"), meal("m3", "Breakfast"),
            ],
            workouts: [], meals: [], sleep: [], weights: [],
            exerciseNames: [:], foodNames: [:], foodMacros: [:], timeZone: tz
        )
        #expect(real.workoutsPerWeek == 4)
        #expect(real.mealsPerDay == 2)
    }

    private func todays(_ a: ClientActivity, kind: ActivityKind, day: Date) -> [ClientActivityItem] {
        a.items.filter { $0.kind == kind && civilCal.isDate($0.date, inSameDayAs: day) }
    }

    @Test("in the morning tonight's dinner and sleep are ahead, not logged and not missed (TR-4)")
    func eveningItemsAreUpcomingInTheMorning() {
        let d = sample("sample-4", now: morning)          // compliance 1.0: would log everything
        let a = d.activity(now: morning)
        let dinner = todays(a, kind: .meal, day: morning).first { $0.date > morning }
        #expect(dinner?.status == .upcoming)
        #expect(d.meals.allSatisfy { ($0.loggedAt ?? $0.createdAt) <= morning })
        #expect(d.sleep.allSatisfy { ($0.endedAt ?? $0.startedAt) <= morning })
        #expect(todays(a, kind: .sleep, day: morning).allSatisfy { $0.status == .upcoming })
        #expect(!a.missed.contains { $0.date > morning })
    }

    @Test("at 23:30 dinner is logged, and tonight's sleep is in progress rather than missed (TR-4)")
    func lateNightStateIsCoherent() {
        let d = sample("sample-4", now: lateNight)
        let a = d.activity(now: lateNight)
        let meals = todays(a, kind: .meal, day: lateNight)
        #expect(meals.contains { $0.status == .completed })
        #expect(meals.allSatisfy { $0.status != .missed })
        #expect(todays(a, kind: .sleep, day: lateNight).allSatisfy { $0.status == .upcoming })
        #expect(!d.sleep.contains { civilCal.isDate($0.startedAt, inSameDayAs: lateNight) })
    }

    @Test("the same day's past data is identical whichever hour the roster is opened")
    func pastDataDoesNotDependOnTheHour() {
        let a = sample("sample-2", now: morning)
        let b = sample("sample-2", now: lateNight)
        let cutoff = civilCal.startOfDay(for: morning)
        #expect(a.workouts.filter { $0.startedAt < cutoff }.map(\.id)
                == b.workouts.filter { $0.startedAt < cutoff }.map(\.id))
        #expect(a.meals.filter { $0.createdAt < cutoff }.map(\.id)
                == b.meals.filter { $0.createdAt < cutoff }.map(\.id))
    }

    @Test("the sleep goal comes from the client, defaulting to 8h only when unknown (GAP-7)")
    func sleepGoalComesFromTheClient() {
        #expect(sample("sample-2").sleepGoalHours == 7.5)
        #expect(sample("sample-2").effectiveSleepGoalHours == 7.5)
        #expect(sample("sample-1").sleepGoalHours == nil)
        #expect(sample("sample-1").effectiveSleepGoalHours == 8.0)
    }

    @Test("off-plan is read through one flag, not a scattered string compare")
    func offPlanFlag() {
        var meal = Meal(id: "m", date: 20260916, name: "x", createdAt: morning, updatedAt: morning)
        #expect(!meal.isOffPlanSample)
        meal.note = SampleMealFlag.offPlanNote
        #expect(meal.isOffPlanSample)
        meal.note = "my own note"
        #expect(!meal.isOffPlanSample)
    }

    @Test("DayKey is a civil date: one instant is different days in different zones (SYN-B)")
    func dayKeyIsCivil() {
        let instant = civil(2026, 9, 16, 23, 30)   // 23:30 in Jerusalem
        let jerusalem = DayKey(instant, timeZone: tz)
        let la = DayKey(instant, timeZone: TimeZone(identifier: "America/Los_Angeles")!)
        let auckland = DayKey(instant, timeZone: TimeZone(identifier: "Pacific/Auckland")!)
        #expect(jerusalem.intValue == 20260916)
        #expect(la.intValue == 20260916)
        #expect(auckland.intValue == 20260917)
        #expect(jerusalem < auckland)
    }
}
