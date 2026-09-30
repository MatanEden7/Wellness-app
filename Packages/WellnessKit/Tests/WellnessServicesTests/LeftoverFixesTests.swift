import Testing
import Foundation
import SwiftData
import WellnessModels
import WellnessDomain
import WellnessCatalog
@testable import WellnessPersistence
@testable import WellnessServices

// Backup completeness (occurrences, slot, kind) and the CAL-9 / CAL-10 schedule fixes.

private let cal = Calendar(identifier: .gregorian)
private func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 8) -> Date {
    cal.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
}
private let t0 = Date(timeIntervalSince1970: 1_780_000_000.5)   // fixed `now`, with a fractional second

private func service(_ s: SwiftDataStore, prefs: Preferences? = nil) -> BackupService {
    BackupService(
        food: s, meal: s, mealTemplate: s, exercise: s, workoutTemplate: s,
        workoutSession: s, sleep: s, bodyWeight: s, event: s, profile: s,
        occurrence: s, prefs: prefs)
}

private func newStore() throws -> SwiftDataStore {
    SwiftDataStore(modelContainer: try WellnessContainer.create(inMemory: true))
}

@Suite("Backup completeness")
struct BackupCompletenessTests {
    @Test("a full round trip preserves content, not just counts")
    func fullContentRoundTrip() async throws {
        let src = try newStore()
        try await src.insertFood(FoodItem(id: "f", name: "Rice", unit: "100g", kcalPerUnit: 130,
                                          proteinPerUnit: 2.7, carbsPerUnit: 28, fatPerUnit: 0.3,
                                          tags: [], category: .grains, createdAt: t0, updatedAt: t0))
        let mt = MealTemplate(id: "mt", name: "Lunch: bowl", description: "d", origin: .generated,
                              isFavorite: true, createdAt: t0, updatedAt: t0,
                              items: [MealTemplateItem(id: "mti", templateId: "mt", foodId: "f", amount: 1.5)],
                              slot: .lunch)
        try await src.insertMealTemplate(mt)
        let wt = WorkoutTemplate(id: "wt", name: "Physio", notes: "n", origin: .generated, customRest: true,
                                 isFavorite: true,
                                 exercises: [TemplateExercise(id: "te", templateId: "wt", exerciseId: "e", orderIndex: 2,
                                                              defaultSets: 4, defaultReps: 12, defaultWeight: 7.5,
                                                              defaultRestSeconds: 45, isRest: false)],
                                 kind: .physio)
        try await src.insertWorkoutTemplate(wt)
        let session = WorkoutSession(id: "s", templateId: "wt", startedAt: t0, endedAt: t0.addingTimeInterval(3600),
                                     note: "good", sourceEventId: "ev",
                                     sets: [SetEntry(id: "se", sessionId: "s", exerciseId: "e", orderIndex: 1,
                                                     reps: 10, weight: 20, restSeconds: 60)])
        try await src.insertWorkoutSession(session)
        try await src.insertSetEntry(session.sets[0])
        let sleep = SleepEntry(id: "sl", startedAt: t0, endedAt: t0.addingTimeInterval(28_800), quality: 4, note: "ok")
        try await src.insertSleepEntry(sleep)
        let bw = BodyWeightEntry(id: "bw", recordedAt: t0, kg: 81.4, note: "morning")
        try await src.insertBodyWeightEntry(bw)
        let event = ScheduledEvent(id: "ev", title: "Run", description: "easy", type: .workout, scheduledAt: t0,
                                   recurrenceType: .weekly, recurrenceDays: [2, 4], templateId: "wt")
        try await src.insertScheduledEvent(event)
        let occ1 = EventOccurrence(eventId: "ev", date: LocalDate(year: 2026, month: 6, day: 2), status: .completed, linkedLogId: "s")
        let occ2 = EventOccurrence(eventId: "ev", date: LocalDate(year: 2026, month: 6, day: 4), status: .skipped)
        try await src.upsertEventOccurrence(occ1)
        try await src.upsertEventOccurrence(occ2)

        let defaults = UserDefaults(suiteName: "leftover-\(UUID())")!
        let prefs = Preferences(defaults: defaults)
        prefs.calorieOverride = 2222
        prefs.defaultRestTimeSeconds = 95

        let data = try await service(src, prefs: prefs).exportToJSON()

        let dst = try newStore()
        let dstDefaults = UserDefaults(suiteName: "leftover-\(UUID())")!
        let dstPrefs = Preferences(defaults: dstDefaults)
        try await service(dst, prefs: dstPrefs).importFromJSON(data)

        let gotMT = try #require(try await dst.allMealTemplates().first)
        #expect(gotMT == mt)
        #expect(gotMT.slot == .lunch)
        let gotWT = try #require(try await dst.allWorkoutTemplates().first)
        #expect(gotWT == wt)
        #expect(gotWT.kind == .physio)
        #expect(try await dst.allWorkoutSessions() == [session])
        #expect(try await dst.allSleepEntries() == [sleep])
        #expect(try await dst.allBodyWeightEntries() == [bw])
        #expect(try await dst.allScheduledEvents() == [event])
        let occs = try await dst.allEventOccurrences().sorted { $0.id < $1.id }
        #expect(occs == [occ1, occ2])
        #expect(dstPrefs.calorieOverride == 2222)
        #expect(dstPrefs.defaultRestTimeSeconds == 95)

        // Counts agree too, including the new occurrence row count.
        let before = try await service(src, prefs: prefs).rowCounts()
        let after = try await service(dst, prefs: dstPrefs).rowCounts()
        #expect(before == after)
        #expect(after.eventOccurrences == 2)
    }

    @Test("restoring a backup replaces occurrences; a backup without them leaves history alone")
    func occurrenceReplacement() async throws {
        let dst = try newStore()
        let stale = EventOccurrence(eventId: "old", date: LocalDate(year: 2026, month: 1, day: 1), status: .completed)
        try await dst.upsertEventOccurrence(stale)

        // Pre-1.6 backup has no eventOccurrences key: existing per-day history survives.
        let old = try JSONSerialization.data(withJSONObject: ["version": "1.5.0", "data": ["foods": [[String: Any]]()]])
        try await service(dst).importFromJSON(old)
        #expect(try await dst.allEventOccurrences() == [stale])

        // A backup that carries an (empty) list is authoritative.
        let empty = try JSONSerialization.data(withJSONObject: ["version": "1.6.0", "data": ["eventOccurrences": [[String: Any]]()]])
        try await service(dst).importFromJSON(empty)
        #expect(try await dst.allEventOccurrences().isEmpty)
    }
}

@Suite("Schedule generator: slots and physio")
struct SlotAndPhysioScheduleTests {
    private func profile(meals: String = "3", days: Int = 3) -> UserProfile {
        UserProfile(sex: "male", ageYears: 30, heightCm: 180, weightKg: 80, goal: "maintenance",
                    activityLevel: "moderate", trainingDaysPerWeek: days, mealCountPerDay: meals)
    }

    private func schedule(_ p: UserProfile, workouts: [CalendarScheduleGenerator.WorkoutTemplateRef] = [],
                          meals: [CalendarScheduleGenerator.MealTemplateRef] = []) -> [ScheduledEvent] {
        var n = 0
        return CalendarScheduleGenerator(profile: p, language: .english).buildSchedule(
            workoutTemplates: workouts, mealTemplates: meals, now: at(2026, 3, 4, 10),
            includeSleep: false, makeId: { n += 1; return "id\(n)" })
    }

    @Test("CAL-9: a skipped slot keeps its own title and later slots keep their templates")
    func skippedSlotDoesNotShift() {
        // The generator produced Breakfast and Dinner only (Lunch skipped).
        let refs = [
            CalendarScheduleGenerator.MealTemplateRef(id: "b", name: "Breakfast: oats", origin: .generated, slot: .breakfast),
            CalendarScheduleGenerator.MealTemplateRef(id: "d", name: "Dinner: fish", origin: .generated, slot: .dinner),
        ]
        let meals = schedule(profile(), meals: refs).filter { $0.type == .meal }
        #expect(meals.map(\.templateId) == ["b", nil, "d"])
        #expect(meals.map(\.title) == ["Breakfast: oats", "Lunch", "Dinner: fish"])
    }

    @Test("CAL-9: generated templates carry the slot the calendar looks up, incl. IF 16:8")
    func generatorAndCalendarAgreeOnSlots() {
        for count in ["2", "3", "4", "intermittent_fasting_16_8"] {
            let p = MealSlotPlan.entries(forMealCount: count)
            var profile = profile(meals: count)
            profile.calorieTarget = 2400; profile.proteinTargetG = 150; profile.carbsTargetG = 250; profile.fatTargetG = 70
            let foods = Catalog.foods.map { $0.toFoodItem(language: .english) }
            let names = Dictionary(uniqueKeysWithValues: Catalog.foods.map { ($0.id, $0.name) })
            var n = 0
            let generated = MealTemplateGenerator(profile: profile, language: .english)
                .generateTemplates(availableFoods: foods, catalogNameById: names, makeId: { n += 1; return "g\(n)" })
            #expect(generated.map(\.template.slot) == p.map { Optional($0.slot) })
            let refs = generated.map {
                CalendarScheduleGenerator.MealTemplateRef(id: $0.template.id, name: $0.template.name,
                                                          origin: .generated, slot: $0.template.slot)
            }
            let events = schedule(profile, meals: refs).filter { $0.type == .meal }
            #expect(events.count == p.count)
            for (event, entry) in zip(events, p) {
                let template = generated.first { $0.template.slot == entry.slot }?.template
                #expect(event.templateId == template?.id)
                #expect(event.title.hasPrefix(entry.slot.label(.english)))
                #expect(cal.component(.hour, from: event.scheduledAt) == entry.hour)
            }
        }
    }

    @Test("CAL-9: legacy templates without a slot still pair by position")
    func legacyPositional() {
        let refs = (0..<3).map { CalendarScheduleGenerator.MealTemplateRef(id: "m\($0)", name: "M\($0)", origin: .generated) }
        #expect(schedule(profile(), meals: refs).filter { $0.type == .meal }.map(\.templateId) == ["m0", "m1", "m2"])
    }

    @Test("CAL-10: physio templates are scheduled on non-training days, not in the training rotation")
    func physioOnRestDays() {
        let workouts = [
            CalendarScheduleGenerator.WorkoutTemplateRef(id: "a", name: "A", origin: .generated),
            CalendarScheduleGenerator.WorkoutTemplateRef(id: "b", name: "B", origin: .generated),
            CalendarScheduleGenerator.WorkoutTemplateRef(id: "p", name: "Physio", origin: .generated, kind: .physio),
        ]
        let events = schedule(profile(days: 3), workouts: workouts).filter { $0.type == .workout }
        let training = events.filter { $0.templateId != "p" }
        let physio = events.filter { $0.templateId == "p" }
        #expect(training.count == 3)                       // Sun, Tue, Thu: physio didn't take a slot
        #expect(training.map(\.templateId) == ["a", "b", "a"])
        #expect(!physio.isEmpty)
        let trainingDays = Set(training.flatMap(\.recurrenceDays))
        #expect(physio.allSatisfy { Set($0.recurrenceDays).isDisjoint(with: trainingDays) })
        #expect(physio.allSatisfy { $0.recurrenceType == .weekly && cal.component(.hour, from: $0.scheduledAt) == 18 })
    }

    @Test("CAL-10: with only physio templates there is still no training event, and a 7-day week still schedules them")
    func physioEdgeCases() {
        let only = [CalendarScheduleGenerator.WorkoutTemplateRef(id: "p", name: "P", origin: .generated, kind: .physio)]
        #expect(schedule(profile(days: 3), workouts: only).filter { $0.type == .workout }.allSatisfy { $0.templateId == "p" })
        let all = [
            CalendarScheduleGenerator.WorkoutTemplateRef(id: "a", name: "A", origin: .generated),
            CalendarScheduleGenerator.WorkoutTemplateRef(id: "p", name: "P", origin: .generated, kind: .physio),
        ]
        let events = schedule(profile(days: 7), workouts: all).filter { $0.type == .workout }
        #expect(events.filter { $0.templateId == "a" }.count == 7)
        #expect(events.contains { $0.templateId == "p" })
    }

    @Test("CAL-10: the workout generator tags injury templates as physio")
    func generatorTagsPhysio() {
        var p = profile(days: 3)
        p.injuries = ["knee"]
        p.equipment = ["dumbbells"]
        let exercises = Catalog.exercises.map { $0.toExercise(language: .english) }
        var n = 0
        let out = WorkoutTemplateGenerator(profile: p, language: .english)
            .generateTemplates(allExercises: exercises, makeId: { n += 1; return "w\(n)" })
        let physio = out.filter { $0.template.kind == .physio }
        #expect(!physio.isEmpty)
        #expect(out.filter { $0.template.kind != .physio }.count >= 3)
    }
}
