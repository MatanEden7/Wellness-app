import Testing
import Foundation
import WellnessCatalog
import WellnessDomain
import WellnessModels
import WellnessTestSupport

// schedule_generation.json: the calendar `CalendarScheduleGenerator` builds for each
// profile in workout_generation.json, from the templates the two generators produce
// for that profile. Template ids ("parity-0001", …) number the templates (workouts,
// then meals) in one counter that runs across the profiles in file order, so an entry's
// ids depend on its predecessors. (The generators also draw ids for template rows;
// those are not numbered.)

/// The day the corpus was generated on: a Thursday (ISO weekday 4).
private let scheduleNow = at(2026, 1, 1, 0, 0)

/// The corpus stores the ISO weekday (Monday = 1 … Sunday = 7) of an event's first
/// occurrence; `Calendar.wellnessGregorian` numbers Sunday = 1.
private func isoWeekday(_ date: Date) -> Int {
    (Calendar.wellnessGregorian.component(.weekday, from: date) + 5) % 7 + 1
}

/// Builds one entry's schedule. `nextId` is the corpus-wide counter behind the ids.
private func scheduleEntry(
    from input: [String: Any], profile: UserProfile, nextId: () -> Int
) -> [String: Any] {
    var rowId = 0
    func rowIds() -> String { rowId += 1; return "row-\(rowId)" }

    let exercises = Catalog.exercises.map { $0.toExercise(language: .english) }
    let workouts = WorkoutTemplateGenerator(profile: profile, language: .english)
        .generateTemplates(allExercises: exercises, makeId: rowIds)

    let foods = Catalog.foods.map { $0.toFoodItem(language: .english) }
    let names = Dictionary(uniqueKeysWithValues: Catalog.foods.map { ($0.id, $0.name) })
    let meals = MealTemplateGenerator(profile: profile, language: .english)
        .generateTemplates(availableFoods: foods, catalogNameById: names, makeId: rowIds)

    func parityId() -> String { String(format: "parity-%04d", nextId()) }
    var eventCounter = 0
    let events = CalendarScheduleGenerator(profile: profile, language: .english).buildSchedule(
        workoutTemplates: workouts.map {
            .init(id: parityId(), name: $0.template.name, origin: $0.template.origin,
                  kind: $0.template.kind)
        },
        mealTemplates: meals.map {
            .init(id: parityId(), name: $0.template.name, origin: $0.template.origin,
                  slot: $0.template.slot)
        },
        now: scheduleNow,
        makeId: { eventCounter += 1; return "event-\(eventCounter)" })

    let calendar = Calendar.wellnessGregorian
    var out = input
    out["eventCount"] = events.count
    out["events"] = events.map { e -> [String: Any] in
        [
            "title": e.title,
            "type": e.type.rawValue,
            "dayOfWeek": isoWeekday(e.scheduledAt),
            "hour": calendar.component(.hour, from: e.scheduledAt),
            "minute": calendar.component(.minute, from: e.scheduledAt),
            "recurrenceType": e.recurrenceType.rawValue,
            "recurrenceDays": e.recurrenceDays,
            "templateId": e.templateId.map { $0 as Any } ?? NSNull(),
        ]
    }
    return out
}

/// Every schedule entry recomputed in file order.
func recomputedScheduleEntries() throws -> [[String: Any]] {
    let profiles = try goldenProfiles()
    var counter = 0
    return try loadGolden("schedule_generation").map {
        scheduleEntry(from: $0, profile: try #require(profiles[$0["profileKey"] as! String]),
                      nextId: { counter += 1; return counter })
    }
}

@Suite("Golden corpus — schedule generation")
struct GoldenScheduleReplayTests {

    @Test func goldenScheduleGenerationReplays() throws {
        let golden = try loadGolden("schedule_generation")
        #expect(golden.count == 8)
        let actual = try normalized(recomputedScheduleEntries()) as! [[String: Any]]
        let bad = zip(golden, actual).flatMap {
            fieldDivergences(golden: $0, actual: $1, label: $0["profileKey"] as! String)
        }
        #expect(bad.isEmpty, "schedule_generation: \(bad.count) fields diverged, e.g. \(bad.prefix(3))")
    }
}
