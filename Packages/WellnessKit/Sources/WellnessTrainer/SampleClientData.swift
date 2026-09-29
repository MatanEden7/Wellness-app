import Foundation
import WellnessModels
import WellnessCatalog
import WellnessDomain

/// A full, realistic dataset for one sample client — real catalog exercises and
/// foods, a weekly plan, and a logging history that matches the client's
/// persona.
///
/// Deterministic: the same client id always produces the same data, so a bug
/// found while testing is still there on the next launch.
public struct ClientDataset: Sendable {
    public let traineeId: String
    public let displayName: String
    public let events: [ScheduledEvent]      // the plan
    public let workouts: [WorkoutSession]    // what they actually trained
    public let meals: [Meal]                 // what they actually ate
    public let sleep: [SleepEntry]
    public let weights: [BodyWeightEntry]

    /// Names for ids, so a workout can be rendered without a store.
    public let exerciseNames: [String: String]
    public let foodNames: [String: String]
    public let foodMacros: [String: StarterFood]

    /// The client's own nightly sleep goal in hours, when known. Charts draw
    /// their goal line from this and fall back to 8.0 only when it is nil.
    public let sleepGoalHours: Double?
    /// The trainee's time zone — every day boundary in this dataset is theirs,
    /// never the trainer's device zone (§8, §6.2).
    public let timeZone: TimeZone

    public static let defaultSleepGoalHours = 8.0
    public var effectiveSleepGoalHours: Double { sleepGoalHours ?? Self.defaultSleepGoalHours }

    public init(
        traineeId: String, displayName: String, events: [ScheduledEvent],
        workouts: [WorkoutSession], meals: [Meal], sleep: [SleepEntry],
        weights: [BodyWeightEntry], exerciseNames: [String: String],
        foodNames: [String: String], foodMacros: [String: StarterFood],
        sleepGoalHours: Double? = nil, timeZone: TimeZone = .current
    ) {
        self.traineeId = traineeId; self.displayName = displayName
        self.events = events; self.workouts = workouts; self.meals = meals
        self.sleep = sleep; self.weights = weights
        self.exerciseNames = exerciseNames; self.foodNames = foodNames
        self.foodMacros = foodMacros
        self.sleepGoalHours = sleepGoalHours; self.timeZone = timeZone
    }
}

/// A civil calendar date (year-month-day) in a given time zone.
///
/// Day-keyed data must not be a device-midnight `Date`: the same day is a
/// different instant in a trainer's and a trainee's zone (SYN-B). WellnessModels
/// is gaining a shared `LocalDate`; until it lands this private stand-in keeps
/// trainer code off midnight-`Date` keys. Swap for `LocalDate` after merge.
public struct DayKey: Hashable, Comparable, Sendable {
    public let year: Int, month: Int, day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year; self.month = month; self.day = day
    }

    public init(_ date: Date, timeZone: TimeZone) {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let c = cal.dateComponents([.year, .month, .day], from: date)
        self.init(year: c.year!, month: c.month!, day: c.day!)
    }

    /// `yyyymmdd`, the same encoding `Meal.date` uses.
    public var intValue: Int { year * 10_000 + month * 100 + day }

    public static func < (a: DayKey, b: DayKey) -> Bool { a.intValue < b.intValue }
}

/// How a client behaves, which is what makes the four roster verdicts real
/// rather than asserted.
public struct ClientPersona: Sendable {
    public let id: String
    public let name: String
    public let mealsPerDay: Int          // 3 or 4
    public let workoutWeekdays: [Int]    // 0 = Sunday, three per week
    public let startWeightKg: Double
    public let weeklyWeightChange: Double
    /// Probability a scheduled item gets logged, 0...1.
    public let compliance: Double
    /// Days ago they stopped logging entirely. nil = still active.
    public let stoppedLoggingDaysAgo: Int?
    /// Extra unplanned meals per week.
    public let offPlanMealsPerWeek: Int
    public let seed: UInt64
    /// The client's sleep goal in hours; nil = unknown (charts default to 8.0).
    public var sleepGoalHours: Double? = nil
}

/// Tiny deterministic PRNG. Foundation's `random` is seeded per process, which
/// would make the sample data different on every launch — useless for testing.
struct SeededRNG: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed == 0 ? 0x9E3779B97F4A7C15 : seed }
    mutating func next() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }
}

/// The one place that knows how a generated off-plan meal is marked.
///
/// `Meal` has no dedicated flag (WellnessModels is out of scope for trainer
/// code), so sample data borrows the free-text `note`. Every read goes through
/// `Meal.isOffPlanSample`; nothing else compares the raw string.
public enum SampleMealFlag {
    public static let offPlanNote = "offPlan"
}

public extension Meal {
    /// Whether trainer sample data marked this meal as eaten off-plan.
    var isOffPlanSample: Bool { note == SampleMealFlag.offPlanNote }
}

public enum SampleClientData {

    public static let weeksOfHistory = 8
    public static let weeksAhead = 2

    public static let personas: [ClientPersona] = [
        // Vanished nine days ago after a compliant start.
        ClientPersona(id: "sample-1", name: "Yossi K.", mealsPerDay: 3,
                      workoutWeekdays: [0, 2, 4], startWeightKg: 88.0,
                      weeklyWeightChange: -0.1, compliance: 0.85,
                      stoppedLoggingDaysAgo: 9, offPlanMealsPerWeek: 1, seed: 11),
        // Does the work; the body is not responding. Off-plan eating explains it.
        ClientPersona(id: "sample-2", name: "Maya L.", mealsPerDay: 4,
                      workoutWeekdays: [0, 2, 4], startWeightKg: 68.6,
                      weeklyWeightChange: -0.02, compliance: 0.93,
                      stoppedLoggingDaysAgo: nil, offPlanMealsPerWeek: 4, seed: 22,
                      sleepGoalHours: 7.5),
        // Not doing the work, but does play football on his own.
        ClientPersona(id: "sample-3", name: "Ron A.", mealsPerDay: 3,
                      workoutWeekdays: [1, 3, 5], startWeightKg: 95.0,
                      weeklyWeightChange: -0.05, compliance: 0.25,
                      stoppedLoggingDaysAgo: nil, offPlanMealsPerWeek: 2, seed: 33),
        ClientPersona(id: "sample-4", name: "Dana S.", mealsPerDay: 4,
                      workoutWeekdays: [0, 2, 4], startWeightKg: 76.5,
                      weeklyWeightChange: -0.35, compliance: 1.0,
                      stoppedLoggingDaysAgo: nil, offPlanMealsPerWeek: 1, seed: 44),
        ClientPersona(id: "sample-5", name: "Amit B.", mealsPerDay: 3,
                      workoutWeekdays: [1, 3, 5], startWeightKg: 71.2,
                      weeklyWeightChange: -0.28, compliance: 0.92,
                      stoppedLoggingDaysAgo: nil, offPlanMealsPerWeek: 1, seed: 55,
                      sleepGoalHours: 8.5),
    ]

    /// nil for any id that is not a sample persona. There is deliberately no
    /// fallback persona: a real client's id used to resolve to `personas[0]`,
    /// showing Yossi K.'s fake data under the real client's name (TR-1).
    public static func persona(for id: String) -> ClientPersona? {
        personas.first { $0.id == id }
    }

    // MARK: - Generation

    /// Hebrew is the default content language for generated data, matching the
    /// app's own demo seed. Content is frozen in one language at generation
    /// time — the same convention the catalog seeding follows — so this is a
    /// generation-time choice, not a display-time one.
    public static func dataset(
        for traineeId: String, now: Date = .now, language: AppLanguage = .hebrew,
        timeZone: TimeZone = .current
    ) -> ClientDataset {
        // Fixture generator only: an unknown id is a programming error, never a
        // request to invent data for a real client.
        guard let persona = persona(for: traineeId) else {
            preconditionFailure(
                "SampleClientData.dataset(for:) called with '\(traineeId)', which is not a "
                + "sample persona. A real client's data must come from the mirror, never a fixture."
            )
        }
        var rng = SeededRNG(seed: persona.seed)
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone

        let exercises = Catalog.exercises
        let foods = Catalog.foods
        let exerciseNames = Dictionary(uniqueKeysWithValues: exercises.map {
            ($0.id, language == .hebrew ? $0.nameHe : $0.name)
        })
        let foodNames = Dictionary(uniqueKeysWithValues: foods.map {
            ($0.id, language == .hebrew ? $0.nameHe : $0.name)
        })
        let foodMacros = Dictionary(uniqueKeysWithValues: foods.map { ($0.id, $0) })

        // Three rotating workouts, each built from real catalog exercises.
        let splits = workoutSplits(from: exercises, language: language, rng: &rng)

        var events: [ScheduledEvent] = []
        var workouts: [WorkoutSession] = []
        var meals: [Meal] = []
        var sleep: [SleepEntry] = []
        var weights: [BodyWeightEntry] = []

        let today = cal.startOfDay(for: now)
        let firstDay = cal.date(byAdding: .day, value: -weeksOfHistory * 7, to: today)!
        let lastDay = cal.date(byAdding: .day, value: weeksAhead * 7, to: today)!

        var day = firstDay
        var splitIndex = 0
        var dayNumber = 0

        while day <= lastDay {
            let weekday = cal.component(.weekday, from: day) - 1   // 0 = Sunday
            let isFuture = day > today
            let daysAgo = cal.dateComponents([.day], from: day, to: today).day ?? 0
            // A client who stopped logging still has a plan — the events keep
            // being generated, they just stop being fulfilled. That gap is
            // exactly what the roster reads as disengagement.
            let loggingActive = persona.stoppedLoggingDaysAgo.map { daysAgo > $0 } ?? true

            // --- Workouts: three a week on fixed days ---
            if persona.workoutWeekdays.contains(weekday) {
                let split = splits[splitIndex % splits.count]
                splitIndex += 1
                let at = cal.date(bySettingHour: 7, minute: 0, second: 0, of: day)!

                // Per item, not per day: tonight's dinner is still ahead at 08:00
                // even though today is not a "future" day (TR-4).
                events.append(ScheduledEvent(
                    id: "\(persona.id)-wev-\(dayNumber)", title: split.name,
                    type: .workout, scheduledAt: at,
                    status: at > now ? .planned : .completed,
                    recurrenceType: .weekly, recurrenceDays: [weekday + 1]   // stored 1-7, 1 = Sunday (CAL-1)
                ))

                if !isFuture && loggingActive && chance(persona.compliance, &rng) {
                    let done = session(
                        id: "\(persona.id)-w-\(dayNumber)",
                        split: split, at: at, weekIndex: dayNumber / 7, rng: &rng
                    )
                    // Only once it has finished.
                    if (done.endedAt ?? at) <= now { workouts.append(done) }
                }
            }

            // --- Meals: 3 or 4 every day ---
            for (slot, name) in mealSlots(persona.mealsPerDay, language).enumerated() {
                let at = cal.date(bySettingHour: name.hour, minute: name.minute, second: 0, of: day)!
                events.append(ScheduledEvent(
                    id: "\(persona.id)-mev-\(dayNumber)-\(slot)", title: name.label,
                    type: .meal, scheduledAt: at,
                    status: at > now ? .planned : .completed,
                    recurrenceType: .daily
                ))

                if !isFuture && loggingActive && chance(persona.compliance, &rng) {
                    let eaten = meal(
                        id: "\(persona.id)-m-\(dayNumber)-\(slot)",
                        name: name.label, at: at, cal: cal,
                        foods: foods, slot: name.type, language: language, rng: &rng
                    )
                    if at <= now { meals.append(eaten) }
                }
            }

            // --- Off-plan meals: the thing adherence hides ---
            if !isFuture && loggingActive,
               chance(Double(persona.offPlanMealsPerWeek) / 7.0, &rng) {
                let at = cal.date(bySettingHour: 22, minute: 30, second: 0, of: day)!
                var extra = meal(
                    id: "\(persona.id)-off-\(dayNumber)",
                    name: language == .hebrew ? "חטיף לילה" : "Late-night snack",
                    at: at, cal: cal, foods: foods, slot: .offPlan, language: language, rng: &rng
                )
                extra.note = SampleMealFlag.offPlanNote
                if at <= now { meals.append(extra) }
            }

            // --- Sleep every night ---
            let bed = cal.date(bySettingHour: 23, minute: 0, second: 0, of: day)!
            events.append(ScheduledEvent(
                id: "\(persona.id)-sev-\(dayNumber)",
                title: language == .hebrew ? "שינה" : "Sleep",
                type: .sleep, scheduledAt: bed,
                status: bed > now ? .planned : .completed,
                recurrenceType: .daily
            ))
            if !isFuture && loggingActive && chance(persona.compliance, &rng) {
                let hours = 6.2 + Double(next(&rng, 0, 18)) / 10.0
                let entry = SleepEntry(
                    id: "\(persona.id)-s-\(dayNumber)",
                    startedAt: bed,
                    endedAt: bed.addingTimeInterval(hours * 3600),
                    quality: Int(next(&rng, 3, 5))
                )
                // A night is logged once it has ended, not at 23:30 the same day.
                if (entry.endedAt ?? bed) <= now { sleep.append(entry) }
            }

            // --- Weekly weigh-in ---
            let weighAt = cal.date(bySettingHour: 7, minute: 30, second: 0, of: day)!
            if weekday == 0 && !isFuture && loggingActive && weighAt <= now {
                let weeksIn = Double(dayNumber) / 7.0
                let drift = Double(next(&rng, 0, 6)) / 10.0 - 0.3
                weights.append(BodyWeightEntry(
                    id: "\(persona.id)-bw-\(dayNumber)",
                    recordedAt: cal.date(bySettingHour: 7, minute: 30, second: 0, of: day)!,
                    kg: ((persona.startWeightKg + persona.weeklyWeightChange * weeksIn + drift)
                         * 10).rounded() / 10
                ))
            }

            day = cal.date(byAdding: .day, value: 1, to: day)!
            dayNumber += 1
        }

        return ClientDataset(
            traineeId: persona.id, displayName: persona.name,
            events: events, workouts: workouts, meals: meals,
            sleep: sleep, weights: weights,
            exerciseNames: exerciseNames, foodNames: foodNames, foodMacros: foodMacros,
            sleepGoalHours: persona.sleepGoalHours, timeZone: timeZone
        )
    }

    // MARK: - Building blocks

    public struct Split: Sendable {
        public let name: String
        public let exerciseIds: [String]
    }

    static func workoutSplits(
        from exercises: [StarterExercise], language: AppLanguage, rng: inout SeededRNG
    ) -> [Split] {
        func name(_ en: String, _ he: String) -> String { language == .hebrew ? he : en }
        func pick(_ muscles: [String], _ n: Int) -> [String] {
            let matching = exercises.filter { muscles.contains($0.primaryMuscle.lowercased()) }
            return Array(matching.prefix(n)).map(\.id)
        }
        let push = pick(["chest", "shoulders", "triceps"], 5)
        let pull = pick(["back", "biceps", "traps"], 5)
        let legs = pick(["quadriceps", "hamstrings", "glutes", "calves"], 5)

        return [
            Split(name: name("Push Day", "אימון דחיפה"),
                  exerciseIds: push.isEmpty ? fallback(exercises, 5) : push),
            Split(name: name("Pull Day", "אימון משיכה"),
                  exerciseIds: pull.isEmpty ? fallback(exercises, 5) : pull),
            Split(name: name("Leg Day", "אימון רגליים"),
                  exerciseIds: legs.isEmpty ? fallback(exercises, 5) : legs),
        ]
    }

    static func fallback(_ exercises: [StarterExercise], _ n: Int) -> [String] {
        Array(exercises.prefix(n)).map(\.id)
    }

    static func session(
        id: String, split: Split, at: Date, weekIndex: Int, rng: inout SeededRNG
    ) -> WorkoutSession {
        var sets: [SetEntry] = []
        var order = 0
        for exId in split.exerciseIds {
            // The working weight for an exercise must be STABLE across sessions
            // and derived from the exercise itself. Re-rolling it each session
            // buried the +1.25 kg/week progression under ±40 kg of noise, so the
            // strength trend the analytics reports was pure randomness.
            let base = 20.0 + Double(stableHash(exId) % 40)
            let progressed = base + Double(weekIndex) * 1.25
            for setNo in 0..<3 {
                sets.append(SetEntry(
                    id: "\(id)-\(order)", sessionId: id, exerciseId: exId,
                    orderIndex: order,
                    reps: Int(next(&rng, 6, 12)),
                    weight: ((progressed - Double(setNo)) * 2).rounded() / 2,
                    restSeconds: 90
                ))
                order += 1
            }
        }
        let minutes = 38 + Int(next(&rng, 0, 22))
        return WorkoutSession(
            id: id, templateId: nil, startedAt: at,
            endedAt: at.addingTimeInterval(Double(minutes) * 60),
            note: split.name, sets: sets
        )
    }

    /// Semantic, not positional. Using the slot's index as its meaning meant
    /// dinner in a four-meal day (index 3) collided with the off-plan marker and
    /// was served croissants and fast food.
    enum SlotType { case breakfast, lunch, snack, dinner, offPlan }

    struct Slot { let label: String; let hour: Int; let minute: Int; let type: SlotType }

    static func mealSlots(_ count: Int, _ language: AppLanguage) -> [Slot] {
        func name(_ en: String, _ he: String) -> String { language == .hebrew ? he : en }
        let breakfast = Slot(label: name("Breakfast", "ארוחת בוקר"), hour: 8, minute: 0, type: .breakfast)
        let lunch = Slot(label: name("Lunch", "ארוחת צהריים"), hour: 12, minute: 30, type: .lunch)
        let snack = Slot(label: name("Snack", "חטיף"), hour: 16, minute: 0, type: .snack)
        let dinner4 = Slot(label: name("Dinner", "ארוחת ערב"), hour: 19, minute: 30, type: .dinner)
        let dinner3 = Slot(label: name("Dinner", "ארוחת ערב"), hour: 19, minute: 0, type: .dinner)
        return count >= 4 ? [breakfast, lunch, snack, dinner4] : [breakfast, lunch, dinner3]
    }

    /// A plausible plate for the slot.
    ///
    /// Picking uniformly from the whole catalog produced 213g of cheddar and a
    /// McFlurry for breakfast — technically data, useless for judging whether
    /// the screens read like a real client.
    static func plate(for type: SlotType) -> [FoodCategory] {
        switch type {
        case .breakfast:      [.dairy, .grains, .fruit]
        case .snack:          [.fruit, .nutsAndSeeds]
        case .offPlan:        [.snacksAndSweets, .fastFood]
        case .lunch, .dinner: [.protein, .grains, .vegetables]
        }
    }

    /// A sane portion, expressed in the units the food is actually priced in.
    ///
    /// `storedQuantity` is the macro multiplier: 1.5 of a per-100g food is 150g,
    /// but 1.5 of a per-count food is one and a half slices. Treating every food
    /// as per-100g gave Kefir — priced per ml — 1 kcal for 191 ml, and handed
    /// per-piece foods 150-piece portions.
    static func portion(for food: FoodItem, rng: inout SeededRNG) -> Double {
        // Calorie-dense things are eaten in far smaller amounts. Without this a
        // "snack" came out as 140 g of peanuts — 794 kcal.
        let dense: Set<FoodCategory> = [.nutsAndSeeds, .fatsAndOils, .condiments]
        if dense.contains(food.category), food.servingKind == .per100g {
            return Double(next(&rng, 2, 4)) / 10.0            // 20–40 g
        }
        switch food.servingKind {
        case .per100g:  return Double(next(&rng, 6, 22)) / 10.0   // 60–220 g
        case .perGram:  return Double(next(&rng, 60, 220))
        case .perMl:    return Double(next(&rng, 150, 300))
        case .perOz:    return Double(next(&rng, 3, 8))
        case .perCount: return Double(next(&rng, 1, 3))
        }
    }

    static func meal(
        id: String, name: String, at: Date, cal: Calendar,
        foods: [StarterFood], slot: SlotType, language: AppLanguage,
        rng: inout SeededRNG
    ) -> Meal {
        var items: [MealItem] = []
        for (i, category) in plate(for: slot).enumerated() {
            let pool = foods.filter { $0.category == category }
            guard !pool.isEmpty else { continue }
            let starter = pool[Int(next(&rng, 0, UInt64(pool.count - 1)))]
            let food = starter.toFoodItem(language: language)
            var quantity = portion(for: food, rng: &rng)
            // The app's own nutrition math, not a re-derivation of it.
            var macros = FoodNutritionMath.computeMacros(food, storedQuantity: quantity)
            // Some catalog entries are enormous per unit — a "serving" of Double
            // Mac Fish is 740 kcal, and three of them made a 2,200 kcal item.
            // Scale the portion back rather than serving an implausible plate.
            let perItemCap = 450.0
            if macros.kcal > perItemCap {
                let scale = perItemCap / macros.kcal
                quantity = food.servingKind == .perCount
                    ? max(1, (quantity * scale).rounded(.down))
                    : (quantity * scale * 10).rounded() / 10
                macros = FoodNutritionMath.computeMacros(food, storedQuantity: quantity)
            }
            items.append(MealItem(
                id: "\(id)-i\(i)", mealId: id, foodId: food.id,
                amount: quantity,
                kcal: macros.kcal.rounded(),
                protein: (macros.protein * 10).rounded() / 10,
                carbs: (macros.carbs * 10).rounded() / 10,
                fat: (macros.fat * 10).rounded() / 10
            ))
        }
        let c = cal.dateComponents([.year, .month, .day], from: at)
        let dateInt = c.year! * 10000 + c.month! * 100 + c.day!
        return Meal(
            id: id, date: dateInt, name: name,
            createdAt: at, updatedAt: at, loggedAt: at, items: items
        )
    }

    /// Deterministic across processes. `String.hashValue` is seeded per launch,
    /// so it cannot be used for anything that must reproduce.
    static func stableHash(_ s: String) -> UInt64 {
        var h: UInt64 = 1469598103934665603
        for byte in s.utf8 {
            h ^= UInt64(byte)
            h = h &* 1099511628211
        }
        return h
    }

    // MARK: - RNG helpers

    static func next(_ rng: inout SeededRNG, _ lower: UInt64, _ upper: UInt64) -> UInt64 {
        guard upper > lower else { return lower }
        return lower + rng.next() % (upper - lower + 1)
    }

    static func chance(_ p: Double, _ rng: inout SeededRNG) -> Bool {
        Double(rng.next() % 1000) / 1000.0 < p
    }
}

// MARK: - Deriving the coach-facing views

public extension ClientDataset {

    /// Derived from the plan itself, not looked up by id — a lookup could only
    /// ever be answered for sample personas (TR-1).
    var mealsPerDay: Int {
        Set(events.filter { $0.type == .meal }.map(\.title)).count
    }

    /// Distinct weekdays carrying a workout. Every recurrence day counts, and
    /// an event with none counts by its own weekday (TR-7).
    var workoutsPerWeek: Int {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let days = events.filter { $0.type == .workout }.flatMap { event -> [Int] in
            event.recurrenceDays.isEmpty
                ? [cal.component(.weekday, from: event.scheduledAt)]
                : event.recurrenceDays
        }
        return Set(days).count
    }

    func totals(for meal: Meal) -> (kcal: Double, protein: Double, carbs: Double, fat: Double) {
        meal.items.reduce(into: (0.0, 0.0, 0.0, 0.0)) {
            $0.0 += $1.kcal; $0.1 += $1.protein; $0.2 += $1.carbs; $0.3 += $1.fat
        }
    }

    /// The roster/detail view, derived from the real objects above rather than
    /// written by hand — so what a coach sees and what the client "did" cannot
    /// drift apart.
    /// Titles for rows that have no scheduled event to borrow a name from.
    /// Derived from the dataset's own language rather than the UI's, so a
    /// Hebrew-generated client never shows a stray English row.
    private var isHebrew: Bool {
        events.contains { $0.title.contains("ארוחת") || $0.title.contains("אימון") }
    }
    private var sleepTitle: String { isHebrew ? "שינה" : "Sleep" }
    private var weighInTitle: String { isHebrew ? "שקילה" : "Weigh-in" }
    // The dataset speaks one frozen language (see `isHebrew`), so units follow it.
    private var hoursAbbreviation: String { isHebrew ? "שע׳" : "h" }
    private var kgUnit: String { isHebrew ? "ק\"ג" : "kg" }

    func activity(now: Date = .now) -> ClientActivity {
        var items: [ClientActivityItem] = []
        let loggedWorkoutDays = Set(workouts.map { dayKey($0.startedAt) })
        let loggedMealKeys = Set(meals.map { "\(dayKey($0.loggedAt ?? $0.createdAt))|\($0.name)" })
        let loggedSleepDays = Set(sleep.map { dayKey($0.startedAt) })

        for session in workouts {
            let mins = session.endedAt.map {
                Int($0.timeIntervalSince(session.startedAt) / 60)
            } ?? 0
            let exercises = Set(session.sets.map(\.exerciseId)).count
            let detail = isHebrew
                ? "\(exercises) תרגילים · \(session.sets.count) סטים · \(mins) דק׳"
                : "\(exercises) exercises · \(session.sets.count) sets · \(mins) min"
            items.append(ClientActivityItem(
                id: session.id, date: session.startedAt, kind: .workout,
                title: session.note ?? "", status: .completed, detail: detail
            ))
        }

        for meal in meals {
            let t = totals(for: meal)
            let isOffPlan = meal.isOffPlanSample
            items.append(ClientActivityItem(
                id: meal.id, date: meal.loggedAt ?? meal.createdAt, kind: .meal,
                title: meal.name,
                status: isOffPlan ? .offPlan : .completed,
                detail: isHebrew
                    ? "\(Int(t.kcal)) קק\"ל · \(Int(t.protein))g חלבון"
                    : "\(Int(t.kcal)) kcal · \(Int(t.protein))g protein"
            ))
        }

        for entry in sleep {
            guard let end = entry.endedAt else { continue }
            let h = end.timeIntervalSince(entry.startedAt) / 3600
            items.append(ClientActivityItem(
                id: entry.id, date: entry.startedAt, kind: .sleep,
                title: sleepTitle, status: .completed,
                detail: String(format: "%.1f", h) + " " + hoursAbbreviation
            ))
        }

        for w in weights {
            items.append(ClientActivityItem(
                id: w.id, date: w.recordedAt, kind: .bodyWeight,
                title: weighInTitle, status: .completed,
                detail: String(format: "%.1f", w.kg) + " " + kgUnit
            ))
        }

        // Anything scheduled in the past with nothing logged against it is a
        // miss — unless it is still in progress. A night's sleep or a workout is
        // only logged once it has ended, so it is upcoming, not missed, until
        // its window closes (TR-4).
        func inProgressWindow(_ type: EventType) -> TimeInterval {
            switch type {
            case .sleep:   12 * 3600
            case .workout: 2 * 3600
            default:       0
            }
        }
        func isFulfilled(_ event: ScheduledEvent) -> Bool {
            let key = dayKey(event.scheduledAt)
            switch event.type {
            case .workout: return loggedWorkoutDays.contains(key)
            case .meal:    return loggedMealKeys.contains("\(key)|\(event.title)")
            case .sleep:   return loggedSleepDays.contains(key)
            default:       return true
            }
        }

        for event in events where event.scheduledAt <= now {
            if isFulfilled(event) { continue }
            let pending = event.scheduledAt.addingTimeInterval(inProgressWindow(event.type)) > now
            items.append(ClientActivityItem(
                id: event.id, date: event.scheduledAt,
                kind: kind(for: event.type), title: event.title,
                status: pending ? .upcoming : .missed
            ))
        }

        for event in events where event.scheduledAt > now {
            items.append(ClientActivityItem(
                id: event.id, date: event.scheduledAt,
                kind: kind(for: event.type), title: event.title, status: .upcoming
            ))
        }

        return ClientActivity(items: items)
    }

    private func kind(for type: EventType) -> ActivityKind {
        switch type {
        case .workout: .workout
        case .meal:    .meal
        case .sleep:   .sleep
        default:       .workout
        }
    }

    /// Civil day in the trainee's zone (SYN-B), not the trainer device's.
    private func dayKey(_ date: Date) -> Int {
        DayKey(date, timeZone: timeZone).intValue
    }

    /// Roster summary computed from the generated history, so the verdict a
    /// coach sees is the one the data actually supports.
    func rosterEntry(now: Date = .now) -> RosterEntry {
        let a = activity(now: now)
        // Least-squares slope over the recent weigh-ins, not last-minus-first.
        // Two endpoints let a single noisy morning weight flip a client's
        // verdict, which is exactly the kind of false signal a coach would act
        // on wrongly.
        let recent = Array(weights.suffix(5))
        let delta: Double = {
            guard recent.count >= 2 else { return 0 }
            let n = Double(recent.count)
            let xs = (0..<recent.count).map(Double.init)
            let ys = recent.map(\.kg)
            let meanX = xs.reduce(0, +) / n
            let meanY = ys.reduce(0, +) / n
            let num = zip(xs, ys).reduce(0) { $0 + ($1.0 - meanX) * ($1.1 - meanY) }
            let den = xs.reduce(0) { $0 + pow($1 - meanX, 2) }
            guard den != 0 else { return 0 }
            let slopePerWeek = num / den
            return slopePerWeek * (n - 1)   // projected change across the window
        }()
        return RosterEntry(
            traineeId: traineeId, displayName: displayName,
            adherence: a.adherence(now: now, timeZone: timeZone),
            response: GoalResponse(delta: delta, desiredDirection: -1, noiseThreshold: 0.5),
            weeksCoached: SampleClientData.weeksOfHistory
        )
    }
}

public extension SampleClientData {
    /// All five clients, triage-ordered — the roster's actual data source.
    static func roster(now: Date = .now) -> [RosterEntry] {
        RosterAnalytics.triageOrder(
            personas.map { dataset(for: $0.id, now: now).rosterEntry(now: now) }
        )
    }
}
