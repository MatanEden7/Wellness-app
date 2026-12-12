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

        func canonicalMuscle(_ exercise: Exercise) -> String? {
            catalogMuscleById[exercise.id] ?? exercise.primaryMuscle
        }

        let scheme = WorkoutProgramming.schemeFor(profile.goal)
        let perSession = WorkoutProgramming.exerciseBudget(scheme, budgetSeconds: sessionSeconds)

        var results: [(WorkoutTemplate, [TemplateExercise])] = []

        let plan = Self.sessionsFor(profile.trainingDaysPerWeek)
        for day in plan {
            let picks = Self.pick(
                available: available,
                patterns: day.patterns,
                muscles: day.muscles,
                count: perSession,
                variant: day.variant,
                canonicalMuscle: canonicalMuscle
            )
            if picks.isEmpty { continue }

            let templateId = makeId()
            let template = WorkoutTemplate(
                id: templateId,
                name: text(day.name, day.nameHe),
                notes: text(day.notes, day.notesHe) + "\n\n" + progressionNote(scheme),
                origin: .generated
            )

            var templateExercises: [TemplateExercise] = []
            for (i, exercise) in picks.enumerated() {
                templateExercises.append(TemplateExercise(
                    id: makeId(),
                    templateId: templateId,
                    exerciseId: exercise.id,
                    orderIndex: i,
                    defaultSets: scheme.sets,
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
                    defaultRestSeconds: scheme.restFor(exercise.mechanicOrDefault)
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

    // MARK: - Progression note

    /// Matches what the session screen does: +2.5 kg once every set reaches the
    /// target, and no number on a beginner's first time (W-2, W-4).
    private func progressionNote(_ scheme: RepScheme) -> String {
        text(
            "Leave \(scheme.repsInReserve) rep(s) in reserve on every set. "
            + "When you hit \(scheme.reps) reps on all \(scheme.sets) sets, add 2.5 kg next time. "
            + "First time on a lift? Start light and find your weight.",
            "השאירו \(scheme.repsInReserve) חזרות במלאי בכל סט. "
            + "כשתגיעו ל-\(scheme.reps) חזרות בכל \(scheme.sets) הסטים, הוסיפו 2.5 ק״ג בפעם הבאה. "
            + "פעם ראשונה בתרגיל? התחילו קל ומצאו את המשקל."
        )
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

        init(
            _ name: String, _ notes: String,
            _ patterns: [MovementPattern], _ muscles: [MuscleGroup],
            nameHe: String, notesHe: String, variant: Int = 0
        ) {
            self.name = name; self.notes = notes
            self.patterns = patterns; self.muscles = muscles
            self.nameHe = nameHe; self.notesHe = notesHe
            self.variant = variant
        }

        private static let lettersEn = ["A", "B", "C"]
        private static let lettersHe = ["א", "ב", "ג"]

        /// "Push A" / "דחיפה א": the `index`-th variation of this session.
        func lettered(_ index: Int, notes: String? = nil, notesHe: String? = nil) -> SessionPlan {
            SessionPlan(
                "\(name) \(Self.lettersEn[index])", notes ?? self.notes, patterns, muscles,
                nameHe: "\(nameHe) \(Self.lettersHe[index])", notesHe: notesHe ?? self.notesHe, variant: index
            )
        }

        func with(notes: String? = nil, notesHe: String? = nil, variant: Int? = nil) -> SessionPlan {
            SessionPlan(
                name, notes ?? self.notes, patterns, muscles,
                nameHe: nameHe, notesHe: notesHe ?? self.notesHe, variant: variant ?? self.variant
            )
        }
    }

    private static func sessionsFor(_ days: Int) -> [SessionPlan] {
        let fullBody = SessionPlan("Full Body", "Every major pattern", allPatterns, allTrained,
                                   nameHe: "גוף מלא", notesHe: "כל דפוסי התנועה המרכזיים")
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

        switch min(max(days, 1), 7) {
        case 1:
            return [fullBody.with(notes: "Everything, once a week", notesHe: "הכול, פעם בשבוע")]
        case 2, 3:
            return Array([
                fullBody.lettered(0),
                fullBody.lettered(1, notes: "Same coverage, different lifts", notesHe: "אותו כיסוי, תרגילים אחרים"),
                fullBody.lettered(2, notes: "Third variation to keep it fresh", notesHe: "וריאציה שלישית לשמירה על גיוון"),
            ].prefix(days))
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

    static func pick(
        available: [Exercise],
        patterns: [MovementPattern],
        muscles: [MuscleGroup],
        count: Int,
        variant: Int,
        canonicalMuscle: (Exercise) -> String? = { $0.primaryMuscle }
    ) -> [Exercise] {
        let isolationSlots = min(max((count + 1) / 3, 1), count - 1)
        let compoundCap = count - isolationSlots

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
                if let choice = rotated(options, round: round, variant: variant),
                   !picked.contains(where: { $0.id == choice.id }) {
                    picked.append(choice)
                }
            }
        }

        func takeIsolationRound(_ round: Int) {
            for muscle in muscles {
                if picked.count >= count { return }
                let options = isolationFor(muscle)
                if let choice = rotated(options, round: round, variant: variant),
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

        if picked.count < count {
            for exercise in available {
                if picked.count >= count { break }
                if !picked.contains(where: { $0.id == exercise.id }) {
                    picked.append(exercise)
                }
            }
        }

        picked.sort {
            WorkoutProgramming.orderRank($0.pattern, $0.mechanicOrDefault)
            < WorkoutProgramming.orderRank($1.pattern, $1.mechanicOrDefault)
        }
        return picked
    }
}
