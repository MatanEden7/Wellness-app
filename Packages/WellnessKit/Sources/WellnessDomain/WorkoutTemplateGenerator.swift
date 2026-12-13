import Foundation
import WellnessModels

/// The weekly split the generator builds for a number of training days, named the
/// way gym-goers know them (W-5).
public enum WorkoutSplit: String, Sendable, CaseIterable {
    case fullBody
    case upperLower
    /// Five days: an upper / lower pair plus push / pull / legs.
    case upperLowerPushPullLegs
    case pushPullLegs

    public static func forDays(_ days: Int) -> WorkoutSplit {
        switch min(max(days, 1), 7) {
        case 1...3: .fullBody
        case 4: .upperLower
        case 5: .upperLowerPushPullLegs
        default: .pushPullLegs
        }
    }
}

public struct WorkoutTemplateGenerator: Sendable {
    public let profile: UserProfile
    public let language: AppLanguage
    /// The time one session may take (W-1: 30 / 45 / 60 minutes).
    public let sessionSeconds: Int

    public init(
        profile: UserProfile, language: AppLanguage,
        sessionSeconds: Int = WorkoutProgramming.targetSessionSeconds
    ) {
        self.profile = profile
        self.language = language
        self.sessionSeconds = sessionSeconds
    }

    private func text(_ english: String, _ hebrew: String) -> String {
        language == .hebrew ? hebrew : english
    }

    // MARK: - Muscle groups

    private static let push: [MuscleGroup] = [.chest, .shoulders, .triceps]
    private static let pull: [MuscleGroup] = [.back, .biceps]
    private static let legs: [MuscleGroup] = [.quadriceps, .hamstrings, .glutes, .calves]
    private static let core: [MuscleGroup] = [.core]
    private static let allTrained = push + pull + legs + core

    // MARK: - Movement patterns

    private static let pushPatterns: [MovementPattern] = [.horizontalPush, .verticalPush]
    private static let pullPatterns: [MovementPattern] = [.horizontalPull, .verticalPull]
    private static let legPatterns: [MovementPattern] = [.squat, .hinge, .lunge]
    private static let corePatterns: [MovementPattern] = [.coreBrace]

    private static let allPatterns: [MovementPattern] = [
        .squat, .horizontalPush, .horizontalPull, .hinge,
        .verticalPush, .verticalPull, .lunge, .coreBrace,
    ]

    // MARK: - Generate

    /// - Parameter catalogMuscleById: Optional exercise id -> English catalog muscle
    ///   (from StarterExercise.primaryMuscle), mirroring `MealTemplateGenerator`'s
    ///   `catalogNameById`. Muscles are resolved through `MuscleGroup(legacy:)`, which
    ///   understands English and Hebrew spellings, so Hebrew-seeded rows already match
    ///   without this map (DOM-2); the map just makes id-based resolution win when a
    ///   caller has it (e.g. rows whose stored muscle was user-edited).
    public func generateTemplates(
        allExercises: [Exercise],
        catalogMuscleById: [String: String] = [:],
        makeId: () -> String
    ) -> [(template: WorkoutTemplate, exercises: [TemplateExercise])] {
        let available = allExercises.filter { ProfileFit.exerciseFits($0, profile) }
        if available.isEmpty { return [] }
        let strength = available.filter { !Self.isTimedCardio($0, catalogMuscleById[$0.id] ?? $0.primaryMuscle) }

        func canonicalMuscle(_ exercise: Exercise) -> String? {
            catalogMuscleById[exercise.id] ?? exercise.primaryMuscle
        }

        let scheme = WorkoutProgramming.schemeFor(profile.goal)
        var results: [(WorkoutTemplate, [TemplateExercise])] = []

        for (day, fitted) in trainingDays(available: strength, canonicalMuscle: canonicalMuscle).days {
            let picks = fitted.exercises

            let templateId = makeId()
            let template = WorkoutTemplate(
                id: templateId,
                name: text(day.name, day.nameHe),
                notes: text(day.notes, day.notesHe) + "\n\n" + progressionNote(scheme, sets: fitted.sets),
                origin: .generated
            )

            var templateExercises: [TemplateExercise] = []
            for (i, exercise) in picks.enumerated() {
                templateExercises.append(TemplateExercise(
                    id: makeId(),
                    templateId: templateId,
                    exerciseId: exercise.id,
                    orderIndex: i,
                    defaultSets: fitted.sets,
                    defaultReps: scheme.reps,
                    defaultWeight: WorkoutProgramming.startingWeightKg(
                        loadClass: exercise.loadClassOrDefault,
                        unit: exercise.unit,
                        bodyweightKg: profile.weightKg,
                        sex: profile.sex,
                        experience: profile.trainingExperience,
                        ageYears: profile.ageYears,
                        reps: scheme.reps,
                        ownsLoadEquipment: ProfileFit.ownsLoadEquipment(for: exercise, profile)
                    ),
                    defaultRestSeconds: fitted.rest(for: exercise)
                ))
            }
            results.append((template, templateExercises))
        }

        let rehabScheme = WorkoutProgramming.schemeFor("mobility_rehab")
        for injury in profile.injuries {
            guard let part = BodyPart.forProfileId(injury) else { continue }
            let rehab = allExercises.filter {
                $0.rehabFor.contains(part) && ProfileFit.exerciseFits($0, profile)
            }
            if rehab.isEmpty { continue }

            let templateId = makeId()
            let template = WorkoutTemplate(
                id: templateId,
                name: text(
                    "Physiotherapy — \(part.label(.english))",
                    "פיזיותרפיה — \(part.label(.hebrew))"
                ),
                notes: text(
                    "Rehab work for your \(part.label(.english).lowercased()). Low load; safe on a rest day.",
                    "עבודת שיקום ל\(part.label(.hebrew)). עומס נמוך; בטוח ליום מנוחה."
                ) + "\n\n" + progressionNote(rehabScheme),
                origin: .generated,
                kind: .physio
            )

            var templateExercises: [TemplateExercise] = []
            for (i, exercise) in rehab.prefix(5).enumerated() {
                templateExercises.append(TemplateExercise(
                    id: makeId(),
                    templateId: templateId,
                    exerciseId: exercise.id,
                    orderIndex: i,
                    defaultSets: rehabScheme.sets,
                    defaultReps: rehabScheme.reps,
                    defaultWeight: WorkoutProgramming.startingWeightKg(
                        loadClass: exercise.loadClassOrDefault,
                        unit: exercise.unit,
                        bodyweightKg: profile.weightKg,
                        sex: profile.sex,
                        experience: profile.trainingExperience,
                        ageYears: profile.ageYears,
                        reps: rehabScheme.reps,
                        ownsLoadEquipment: ProfileFit.ownsLoadEquipment(for: exercise, profile)
                    ),
                    defaultRestSeconds: rehabScheme.restFor(exercise.mechanicOrDefault)
                ))
            }
            results.append((template, templateExercises))
        }

        return results
    }

    // MARK: - Split

    /// The split the plan is built on: the one for the number of days, unless the
    /// user's equipment and injuries leave one of its days with fewer than three
    /// exercises — then a broader split (upper / lower, then full body), which
    /// keeps every day a real workout.
    public func split(allExercises: [Exercise], catalogMuscleById: [String: String] = [:]) -> WorkoutSplit {
        let available = allExercises.filter {
            ProfileFit.exerciseFits($0, profile) && !Self.isTimedCardio($0, catalogMuscleById[$0.id] ?? $0.primaryMuscle)
        }
        return trainingDays(available: available) { catalogMuscleById[$0.id] ?? $0.primaryMuscle }.split
    }

    private func trainingDays(
        available: [Exercise], canonicalMuscle: (Exercise) -> String?
    ) -> (split: WorkoutSplit, days: [(SessionPlan, FittedDay)]) {
        let days = profile.trainingDaysPerWeek
        let preferred = WorkoutSplit.forDays(days)
        var options = [preferred]
        for broader in [WorkoutSplit.upperLower, .fullBody] where !options.contains(broader) {
            if preferred != .fullBody { options.append(broader) }
        }

        var best: (split: WorkoutSplit, days: [(SessionPlan, FittedDay)], problems: Int)?
        for split in options {
            let built = buildDays(Self.sessionsFor(split, days: days), available: available,
                                  canonicalMuscle: canonicalMuscle)
            let problems = Self.problems(built)
            if problems == 0 { return (split, built) }
            if best == nil || problems < best!.problems { best = (split, built, problems) }
        }
        return (best!.split, best!.days)
    }

    /// What makes a week look amateur: a training day under its minimum, or two
    /// variations of one day ("Push A" / "Push B") sharing more than half their
    /// exercises.
    private static func problems(_ days: [(SessionPlan, FittedDay)]) -> Int {
        var count = days.filter { !$0.0.isLight && $0.1.exercises.count < $0.0.minimumExercises }.count
        for i in days.indices {
            for j in days.indices where j > i && days[i].0.family == days[j].0.family {
                let a = Set(days[i].1.exercises.map(\.id))
                let b = Set(days[j].1.exercises.map(\.id))
                if a.intersection(b).count * 2 > min(a.count, b.count) { count += 1 }
            }
        }
        return count
    }

    private func buildDays(
        _ plan: [SessionPlan], available: [Exercise], canonicalMuscle: (Exercise) -> String?
    ) -> [(SessionPlan, FittedDay)] {
        let scheme = WorkoutProgramming.schemeFor(profile.goal)
        let perSession = WorkoutProgramming.exerciseBudget(scheme, budgetSeconds: sessionSeconds)
        // Exercises earlier variations of the same day already use: "Push B"
        // prefers others, so A and B are real variations, not the same list
        // reshuffled. Different days (Upper, then Push) keep their best lifts.
        var usedByFamily: [String: Set<String>] = [:]
        var result: [(SessionPlan, FittedDay)] = []
        for (position, day) in plan.enumerated() {
            let family = plan.filter { $0.family == day.family }.count
            let index = plan[..<position].filter { $0.family == day.family }.count
            let patterns = Self.substitutingMissing(day.patterns, available: available)
            let picked = Self.pick(
                available: available,
                patterns: patterns,
                muscles: day.muscles,
                count: max(perSession, day.minimumExercises),
                variant: day.variant,
                avoiding: usedByFamily[day.family, default: []],
                minimum: day.minimumExercises,
                share: (index % family, family),
                canonicalMuscle: canonicalMuscle
            )
            if picked.isEmpty { continue }
            usedByFamily[day.family, default: []].formUnion(picked.map(\.id))
            result.append((day, Self.fit(picked, scheme: scheme, budgetSeconds: sessionSeconds,
                                         minimumExercises: day.minimumExercises)))
        }
        return result
    }

    /// A pattern the user has no big lift for is replaced by its nearest one —
    /// no pull-up bar: rows for the vertical pull; a knee that can't squat: the
    /// lunge, then the hinge — so the day still has its legs, push and pull.
    static func substitutingMissing(_ patterns: [MovementPattern], available: [Exercise]) -> [MovementPattern] {
        func hasCompound(_ p: MovementPattern) -> Bool {
            available.contains { $0.pattern == p && $0.mechanicOrDefault == .compound }
        }
        let family: [MovementPattern: [MovementPattern]] = [
            .squat: [.lunge, .hinge], .lunge: [.squat, .hinge], .hinge: [.squat, .lunge],
            .horizontalPush: [.verticalPush], .verticalPush: [.horizontalPush],
            .horizontalPull: [.verticalPull], .verticalPull: [.horizontalPull],
        ]
        var result: [MovementPattern] = []
        for pattern in patterns {
            let chosen = hasCompound(pattern) ? pattern
                : (family[pattern] ?? []).first { hasCompound($0) && !result.contains($0) } ?? pattern
            if !result.contains(chosen) { result.append(chosen) }
        }
        return result
    }

    /// A rowing machine or burpees for minutes: cardio, which can't take sets ×
    /// reps, so never part of a strength day.
    static func isTimedCardio(_ exercise: Exercise, _ muscle: String?) -> Bool {
        muscle.flatMap { MuscleGroup(legacy: $0) } == .cardio || ExerciseUnit(legacy: exercise.unit) == .minutes
    }

    // MARK: - Progression note

    /// Matches what the session screen does: +2.5 kg once every set reaches the
    /// target, and no number on a beginner's first time (W-2, W-4).
    private func progressionNote(_ scheme: RepScheme, sets: Int? = nil) -> String {
        let sets = sets ?? scheme.sets
        return text(
            "Leave \(scheme.repsInReserve) rep(s) in reserve on every set. "
            + "When you hit \(scheme.reps) reps on all \(sets) sets, add 2.5 kg next time. "
            + "First time on a lift? Start light and find your weight.",
            "השאירו \(scheme.repsInReserve) חזרות במלאי בכל סט. "
            + "כשתגיעו ל-\(scheme.reps) חזרות בכל \(sets) הסטים, הוסיפו 2.5 ק״ג בפעם הבאה. "
            + "פעם ראשונה בתרגיל? התחילו קל ומצאו את המשקל."
        )
    }

    // MARK: - Session length

    /// A day's exercises with the sets and rests that make it fit the session.
    struct FittedDay {
        let exercises: [Exercise]
        let sets: Int
        let compoundRestSeconds: Int
        let isolationRestSeconds: Int

        /// Big lifts rest long; accessories and trunk work (even a "compound"
        /// mountain climber) rest short.
        func rest(for exercise: Exercise) -> Int {
            exercise.mechanicOrDefault == .compound && exercise.pattern != .coreBrace
                ? compoundRestSeconds : isolationRestSeconds
        }
    }

    /// The fewest exercises a day is cut to: enough for legs, a push and a pull.
    static let minimumExercisesPerDay = 3
    /// The shortest rests a short session uses, and the fewest sets.
    static let shortestCompoundRestSeconds = 90
    static let shortestIsolationRestSeconds = 45
    static let fewestSets = 2

    /// Makes the day fit `budgetSeconds` (warm-up included), in the order a coach
    /// would: drop the last accessory exercises (down to three), then shorten
    /// rests, then take a set off every exercise. `picked` is already ordered
    /// big lifts first, so the end of the list is what goes.
    static func fit(
        _ picked: [Exercise], scheme: RepScheme, budgetSeconds: Int,
        minimumExercises: Int = minimumExercisesPerDay
    ) -> FittedDay {
        func day(_ e: [Exercise], sets: Int, compoundRest: Int, isolationRest: Int) -> FittedDay {
            FittedDay(exercises: e, sets: sets, compoundRestSeconds: compoundRest, isolationRestSeconds: isolationRest)
        }
        func duration(_ d: FittedDay) -> Int {
            WorkoutProgramming.sessionDurationSeconds(d.exercises.map {
                let compound = $0.mechanicOrDefault == .compound
                return Prescription(sets: d.sets, reps: scheme.reps,
                                    restSeconds: d.rest(for: $0), isCompound: compound)
            })
        }
        var current = day(picked, sets: scheme.sets,
                          compoundRest: scheme.compoundRestSeconds, isolationRest: scheme.isolationRestSeconds)
        while duration(current) > budgetSeconds, current.exercises.count > minimumExercises {
            current = day(Array(current.exercises.dropLast()), sets: current.sets,
                          compoundRest: current.compoundRestSeconds, isolationRest: current.isolationRestSeconds)
        }
        if duration(current) > budgetSeconds {
            current = day(current.exercises, sets: current.sets,
                          compoundRest: min(current.compoundRestSeconds, shortestCompoundRestSeconds),
                          isolationRest: min(current.isolationRestSeconds, shortestIsolationRestSeconds))
        }
        while duration(current) > budgetSeconds, current.sets > fewestSets {
            current = day(current.exercises, sets: current.sets - 1,
                          compoundRest: current.compoundRestSeconds, isolationRest: current.isolationRestSeconds)
        }
        return current
    }

    // MARK: - Session plans

    private struct SessionPlan {
        let name: String
        let notes: String
        let patterns: [MovementPattern]
        let muscles: [MuscleGroup]
        let nameHe: String
        let notesHe: String
        let variant: Int

        /// The light core & mobility day, which may be short.
        var isLight: Bool { patterns == [.coreBrace] }
        /// The day's minimum number of exercises (the once-a-week full body day
        /// needs a squat, a hinge, a push and a pull).
        let minimumExercises: Int
        /// Variations of one day share a family ("Push A" / "Push B": "Push").
        let family: String

        init(
            _ name: String, _ notes: String,
            _ patterns: [MovementPattern], _ muscles: [MuscleGroup],
            nameHe: String, notesHe: String, variant: Int = 0,
            minimumExercises: Int = WorkoutTemplateGenerator.minimumExercisesPerDay,
            family: String? = nil
        ) {
            self.name = name; self.notes = notes
            self.patterns = patterns; self.muscles = muscles
            self.nameHe = nameHe; self.notesHe = notesHe
            self.variant = variant
            self.minimumExercises = minimumExercises
            self.family = family ?? name
        }

        private static let lettersEn = ["A", "B", "C"]
        private static let lettersHe = ["א", "ב", "ג"]

        /// "Push A" / "דחיפה א": the `index`-th variation of this session.
        func lettered(_ index: Int, notes: String? = nil, notesHe: String? = nil) -> SessionPlan {
            SessionPlan(
                "\(name) \(Self.lettersEn[index])", notes ?? self.notes, patterns, muscles,
                nameHe: "\(nameHe) \(Self.lettersHe[index])", notesHe: notesHe ?? self.notesHe, variant: index,
                minimumExercises: minimumExercises, family: family
            )
        }

        func with(notes: String? = nil, notesHe: String? = nil, variant: Int? = nil) -> SessionPlan {
            SessionPlan(
                name, notes ?? self.notes, patterns, muscles,
                nameHe: nameHe, notesHe: notesHe ?? self.notesHe, variant: variant ?? self.variant,
                minimumExercises: minimumExercises, family: family
            )
        }
    }

    private static func sessionsFor(_ split: WorkoutSplit, days: Int) -> [SessionPlan] {
        let fullBody = SessionPlan("Full Body", "Every major pattern", allPatterns, allTrained,
                                   nameHe: "גוף מלא", notesHe: "כל דפוסי התנועה המרכזיים")
        // Full-body variations lead with a different leg pattern, push and pull,
        // so even a short session covers the week's squat, hinge and lunge.
        let fullBodyB = SessionPlan("Full Body", "Every major pattern",
                                    [.hinge, .verticalPush, .verticalPull, .squat,
                                     .horizontalPush, .horizontalPull, .lunge, .coreBrace],
                                    allTrained, nameHe: "גוף מלא", notesHe: "כל דפוסי התנועה המרכזיים")
        let fullBodyC = SessionPlan("Full Body", "Every major pattern",
                                    [.lunge, .horizontalPush, .verticalPull, .hinge,
                                     .verticalPush, .horizontalPull, .squat, .coreBrace],
                                    allTrained, nameHe: "גוף מלא", notesHe: "כל דפוסי התנועה המרכזיים")
        // One day a week has to hold everything: squat, hinge, push and pull first.
        let fullBodyOnce = SessionPlan("Full Body", "Everything, once a week",
                                       [.squat, .horizontalPush, .horizontalPull, .hinge,
                                        .verticalPush, .verticalPull, .lunge, .coreBrace],
                                       allTrained, nameHe: "גוף מלא", notesHe: "הכול, פעם בשבוע",
                                       minimumExercises: 4)
        let upper = SessionPlan("Upper", "Chest, back, shoulders and arms",
                                pushPatterns + pullPatterns, push + pull,
                                nameHe: "עליון", notesHe: "חזה, גב, כתפיים וידיים")
        let upperPullFirst = SessionPlan("Upper", "Back first, then chest, shoulders and arms",
                                         pullPatterns + pushPatterns, pull + push,
                                         nameHe: "עליון", notesHe: "קודם גב, אחר כך חזה, כתפיים וידיים")
        let lower = SessionPlan("Lower", "Legs and trunk", legPatterns + corePatterns, legs + core,
                                nameHe: "תחתון", notesHe: "רגליים וליבה")
        let pushDay = SessionPlan("Push", "Chest, shoulders and triceps", pushPatterns, push,
                                  nameHe: "דחיפה", notesHe: "חזה, כתפיים ותלת-ראשי")
        let pullDay = SessionPlan("Pull", "Back and biceps", pullPatterns, pull,
                                  nameHe: "משיכה", notesHe: "גב ודו-ראשי")
        let legDay = SessionPlan("Legs", "Quads, hamstrings, glutes and trunk",
                                 legPatterns + corePatterns, legs + core,
                                 nameHe: "רגליים", notesHe: "ארבע-ראשי, ירך אחורית, ישבן וליבה")
        let coreDay = SessionPlan("Core & Mobility", "Light trunk and mobility work", corePatterns, core,
                                  nameHe: "ליבה וניידות", notesHe: "עבודת ליבה וניידות קלה")

        let days = min(max(days, 1), 7)
        let fullBodyWeek = [
            fullBody.lettered(0),
            fullBodyB.lettered(1, notes: "Same coverage, different lifts", notesHe: "אותו כיסוי, תרגילים אחרים"),
            fullBodyC.lettered(2, notes: "Third variation to keep it fresh", notesHe: "וריאציה שלישית לשמירה על גיוון"),
        ]
        // A seventh day is always the light one.
        let trainingDays = days == 7 ? 6 : days
        let light = days == 7 ? [coreDay] : []
        switch split {
        case .fullBody where days == 1:
            return [fullBodyOnce]
        case .fullBody:
            return (0..<trainingDays).map { fullBodyWeek[$0 % 3] } + light
        case .upperLower where days >= 5:
            let uppers = [upper.lettered(0), upperPullFirst.lettered(1), upper.lettered(2)]
            let lowers = [lower.lettered(0), lower.lettered(1), lower.lettered(2)]
            return (0..<trainingDays).map { $0 % 2 == 0 ? uppers[$0 / 2] : lowers[$0 / 2] } + light
        default:
            break
        }

        switch days {
        case 1...3:
            return Array(fullBodyWeek.prefix(days))
        case 4:
            return [upper.lettered(0), lower.lettered(0), upperPullFirst.lettered(1), lower.lettered(1)]
        case 5:
            return [upper, lower, pushDay, pullDay, legDay.with(variant: 1)]
        case 6:
            return [pushDay.lettered(0), pullDay.lettered(0), legDay.lettered(0),
                    pushDay.lettered(1), pullDay.lettered(1), legDay.lettered(1)]
        default:
            return [pushDay.lettered(0), pullDay.lettered(0), legDay.lettered(0),
                    pushDay.lettered(1), pullDay.lettered(1), legDay.lettered(1), coreDay]
        }
    }

    // MARK: - Exercise selection

    private static func rotated(_ options: [Exercise], round: Int, variant: Int) -> Exercise? {
        if options.isEmpty || round >= options.count { return nil }
        return options[(round + variant) % options.count]
    }

    /// Options not used on an earlier day first (each part keeping its order),
    /// then the rotation; once a day has fresh options the variant offset is not
    /// needed — it would only skip the best fresh one.
    /// Only the first round may fall back to an exercise an earlier day used (a
    /// day's main lift may repeat); later rounds take fresh ones or none, so two
    /// days never end up as the same list.
    ///
    /// `share` splits the extra options among a day's variations (Push A takes
    /// every other one, Push B the rest), so the first day doesn't take them all.
    private static func choose(
        _ options: [Exercise], round: Int, variant: Int, avoiding: Set<String>,
        share: (index: Int, of: Int) = (0, 1),
        allowUsed: Bool = true
    ) -> Exercise? {
        if round > 0, share.of > 1 {
            let mine = options.enumerated().filter { $0.offset % share.of == share.index }.map(\.element)
            return rotated(mine.filter { !avoiding.contains($0.id) }, round: round, variant: 0)
        }
        if avoiding.isEmpty { return rotated(options, round: round, variant: variant) }
        let fresh = options.filter { !avoiding.contains($0.id) }
        if round > 0 || !allowUsed { return rotated(fresh, round: round, variant: fresh.isEmpty ? variant : 0) }
        let used = options.filter { avoiding.contains($0.id) }
        return rotated(fresh + used, round: round, variant: fresh.isEmpty ? variant : 0)
    }

    static func pick(
        available: [Exercise],
        patterns: [MovementPattern],
        muscles: [MuscleGroup],
        count: Int,
        variant: Int,
        avoiding: Set<String> = [],
        minimum: Int = minimumExercisesPerDay,
        share: (index: Int, of: Int) = (0, 1),
        canonicalMuscle: (Exercise) -> String? = { $0.primaryMuscle }
    ) -> [Exercise] {
        // Three exercises or fewer are all big lifts (a short full-body day needs
        // legs, a push and a pull); longer days keep about a third for accessories.
        let isolationSlots = count <= 3 ? 0 : min(max((count + 1) / 3, 1), count - 1)
        // …but never fewer big lifts than the day's minimum asks for.
        let compoundCap = max(count - isolationSlots, min(minimum, count))

        func ofPattern(_ p: MovementPattern, _ m: Mechanic) -> [Exercise] {
            available
                .filter { $0.pattern == p && $0.mechanicOrDefault == m }
                .sorted { ($0.unit == "kg" ? 0 : 1) < ($1.unit == "kg" ? 0 : 1) }
        }

        func isolationFor(_ muscle: MuscleGroup) -> [Exercise] {
            available
                .filter { $0.mechanicOrDefault == .isolation && muscleGroup($0) == muscle }
                .sorted { ($0.unit == "kg" ? 0 : 1) < ($1.unit == "kg" ? 0 : 1) }
        }

        func muscleGroup(_ e: Exercise) -> MuscleGroup? {
            canonicalMuscle(e).flatMap { MuscleGroup(legacy: $0) }
        }

        var picked: [Exercise] = []

        func takeCompoundRound(_ round: Int, cap: Int? = nil) {
            for pattern in patterns {
                if picked.count >= count { return }
                if let cap, picked.count >= cap { return }
                let options = ofPattern(pattern, .compound)
                // A main lift may repeat an earlier day's; trunk work may not.
                if let choice = choose(options, round: round, variant: variant, avoiding: avoiding, share: share,
                                       allowUsed: pattern != .coreBrace),
                   !picked.contains(where: { $0.id == choice.id }) {
                    picked.append(choice)
                }
            }
        }

        func takeIsolationRound(_ round: Int) {
            for muscle in muscles {
                if picked.count >= count { return }
                let options = isolationFor(muscle)
                // Accessories never repeat an earlier day's (only a main lift may).
                if let choice = choose(options, round: round,
                                       variant: variant, avoiding: avoiding, share: share,
                                       allowUsed: false),
                   !picked.contains(where: { $0.id == choice.id }) {
                    picked.append(choice)
                }
            }
        }

        takeCompoundRound(0, cap: compoundCap)
        takeIsolationRound(0)

        for round in 1..<4 where picked.count < count {
            takeCompoundRound(round)
            takeIsolationRound(round)
        }

        // Still short (a small catalog): only more of this day's own patterns and
        // muscles — never a leg exercise on a push day or a rehab drill. A shorter
        // day beats an off-topic one or a copy of an earlier day; exercises an
        // earlier day used, and the user's own exercises of unknown muscle, only
        // to reach the minimum.
        func fill(_ candidates: [Exercise], upTo target: Int) {
            for exercise in candidates where picked.count < target {
                if !picked.contains(where: { $0.id == exercise.id }) { picked.append(exercise) }
            }
        }
        let onTopic = available.filter { e in
            if muscleGroup(e) == .rehab { return false }
            if e.mechanicOrDefault == .compound { return patterns.contains(e.pattern) }
            return muscleGroup(e).map(muscles.contains) ?? false
        }
        let fresh = onTopic.filter { !avoiding.contains($0.id) }
        // With siblings to come ("Pull A" before "Pull B"), a day tops up only to
        // its share of a small pool: taking all seven home pull options for a long
        // Pull A would leave Pull B nothing but repeats.
        let shareCap = share.of > 1 ? max(min(minimum, count), (fresh.count + share.of - 1) / share.of + 1) : count
        fill(fresh.enumerated().filter { $0.offset % share.of == share.index }.map(\.element),
             upTo: min(count, max(picked.count, shareCap)))
        if share.of == 1 { fill(fresh, upTo: count) }
        let floor = min(minimum, count)
        fill(fresh, upTo: floor)
        fill(onTopic, upTo: floor)
        fill(available.filter { muscleGroup($0) == nil }, upTo: floor)

        picked.sort {
            WorkoutProgramming.orderRank($0.pattern, $0.mechanicOrDefault)
            < WorkoutProgramming.orderRank($1.pattern, $1.mechanicOrDefault)
        }
        return picked
    }
}
