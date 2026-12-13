import Foundation
import WellnessModels

/// W-7 Smart progression (Pro, `ReleaseScope.proSmartProgression`): after each
/// finished session the plan's prescribed weight and reps follow what was logged,
/// with a lighter deload week now and then. Pure: the caller passes the session,
/// the template, the saved `State` and a calendar, and stores what comes back.
///
/// Rules, per plan row (a template exercise):
/// - **Loaded lift, every rep hit** at the plan's weight for the plan's sets → next
///   time +2.5 kg (upper body) or +5 kg (lower body). A step bigger than 10% of the
///   weight is too big: lower body tries +2.5 kg first, and a light weight earns a
///   rep instead (up to the plan's reps + 4), then the step with reps back down.
/// - **Missed reps** → the same again; the **third miss in a row** → about 7.5% less.
/// - **Bodyweight / band**: a rep more each time up to 20, then a harder variation
///   (or a stronger band) is suggested — once.
/// - A beginner's "start light" session (W-2) sets the plan to the weight they found.
/// - Fewer sets than planned, a lighter weight than planned, another exercise
///   swapped in, timed work, rehab exercises, physio templates and exercises an
///   injury rules out: nothing changes.
/// - A value the user changed by hand since the last adjustment is kept and becomes
///   the new starting point (recorded as `.keptYourValue`); overwriting a value the
///   engine never wrote on a user-made template is flagged `overridesHandSet`.
/// - Sets are never added, so a plan stays inside its session length.
///
/// **Deload**: the 5th week of every 5-week cycle (counted from the first adjusted
/// session), or the week after a session where most lifts missed twice in a row:
/// ~60% of the sets at the same weights. A break of a week or more already rests
/// the body, so no scheduled deload follows one. Deload sessions change nothing.
public enum SmartProgression {
    public static let upperStepKg = 2.5
    public static let lowerStepKg = 5.0
    /// The biggest jump, as a share of the current weight.
    public static let maxStepFraction = 0.10
    /// Reps a light lift may climb above the plan's reps before the weight goes up.
    public static let repRangeWidth = 4
    /// Bodyweight and band work climbs to this many reps, then gets harder.
    public static let unloadedRepCap = 20
    public static let missesBeforeReduce = 3
    public static let reduceFraction = 0.075
    public static let cycleWeeks = 5
    public static let deloadSetFraction = 0.6
    /// Sessions in a row a lift must miss to count as stalled for a deload.
    public static let stallsForDeload = 2
    /// No scheduled deload after a gap this long: the break was the rest.
    public static let breakDays = 7
    static let keptChanges = 300
    static let keptSessionIds = 60

    // MARK: - Types

    /// What a plan row asks for.
    public struct Prescription: Codable, Hashable, Sendable {
        public var sets: Int
        public var reps: Int?
        public var weight: Double?

        public init(sets: Int, reps: Int?, weight: Double?) {
            self.sets = sets
            self.reps = reps
            self.weight = weight
        }

        public init(_ row: TemplateExercise) {
            self.init(sets: row.defaultSets, reps: row.defaultReps, weight: row.defaultWeight)
        }
    }

    /// What the engine remembers about one plan row (`TemplateExercise.id`).
    public struct RowState: Codable, Hashable, Sendable {
        /// Sessions in a row that missed the target.
        public var missStreak: Int
        /// What the engine last left in the row: a different value means a hand edit.
        public var lastWritten: Prescription?
        /// The bottom of the rep range: the plan's reps when tracking began.
        public var baseReps: Int?
        /// A harder variation was already suggested at the rep cap.
        public var suggestedHarder: Bool

        public init(missStreak: Int = 0, lastWritten: Prescription? = nil, baseReps: Int? = nil,
                    suggestedHarder: Bool = false) {
            self.missStreak = missStreak
            self.lastWritten = lastWritten
            self.baseReps = baseReps
            self.suggestedHarder = suggestedHarder
        }
    }

    public enum Reason: String, Codable, Sendable, CaseIterable {
        /// Every rep hit: more weight.
        case hitAllReps
        /// Every rep hit on a light or unloaded lift: one rep more.
        case repsUp
        /// Top of the rep range: more weight, reps back to the plan's.
        case topOfRange
        /// Third miss in a row: a little lighter.
        case missedThreeTimes
        /// A beginner's first time (start light): the plan takes the weight found.
        case foundYourWeight
        /// The user changed the row by hand; that value stays.
        case keptYourValue
        /// Bodyweight / band at the rep cap: time for a harder variation.
        case harderVariation
    }

    /// One adjustment to one plan row, for the "your plan adjusted" note and the
    /// template's history.
    public struct Change: Codable, Hashable, Sendable, Identifiable {
        public var id: String { sessionId + "#" + rowId }
        public var templateId: String
        public var rowId: String
        public var exerciseId: String
        public var sessionId: String
        public var date: Date
        public var from: Prescription
        public var to: Prescription
        public var reason: Reason
        /// The old value was set by the user, not by this engine.
        public var overridesHandSet: Bool
        /// For `.harderVariation`: an exercise to try (nil: a stronger band, or
        /// slower reps / a pause when the catalog has nothing harder).
        public var suggestedExerciseId: String?

        public init(templateId: String, rowId: String, exerciseId: String, sessionId: String, date: Date,
                    from: Prescription, to: Prescription, reason: Reason,
                    overridesHandSet: Bool = false, suggestedExerciseId: String? = nil) {
            self.templateId = templateId
            self.rowId = rowId
            self.exerciseId = exerciseId
            self.sessionId = sessionId
            self.date = date
            self.from = from
            self.to = to
            self.reason = reason
            self.overridesHandSet = overridesHandSet
            self.suggestedExerciseId = suggestedExerciseId
        }

        public var weightDelta: Double { (to.weight ?? 0) - (from.weight ?? 0) }
        public var repsDelta: Int { (to.reps ?? 0) - (from.reps ?? 0) }
    }

    public enum DeloadReason: String, Codable, Sendable {
        /// Every 5th week.
        case scheduled
        /// Most lifts missed twice in a row.
        case stalled
    }

    public struct Deload: Equatable, Sendable {
        public var reason: DeloadReason
        /// The first day after the deload.
        public var until: Date

        public init(reason: DeloadReason, until: Date) {
            self.reason = reason
            self.until = until
        }
    }

    /// Everything the engine keeps between sessions (stored as JSON on the device).
    public struct State: Codable, Equatable, Sendable {
        /// The start of the current 5-week cycle (a day start).
        public var cycleStart: Date?
        /// A deload brought forward by stalled lifts: [start, end).
        public var stallDeloadStart: Date?
        public var stallDeloadEnd: Date?
        public var rows: [String: RowState]
        /// Every change, oldest first, the most recent `keptChanges`.
        public var changes: [Change]
        /// Sessions already handled, so finishing twice changes nothing.
        public var processedSessionIds: [String]

        public init(cycleStart: Date? = nil, stallDeloadStart: Date? = nil, stallDeloadEnd: Date? = nil,
                    rows: [String: RowState] = [:], changes: [Change] = [], processedSessionIds: [String] = []) {
            self.cycleStart = cycleStart
            self.stallDeloadStart = stallDeloadStart
            self.stallDeloadEnd = stallDeloadEnd
            self.rows = rows
            self.changes = changes
            self.processedSessionIds = processedSessionIds
        }

        /// The template's changes, newest first.
        public func history(templateId: String) -> [Change] {
            changes.filter { $0.templateId == templateId }.reversed()
        }

        /// The changes made after the template's most recent adjusted session —
        /// "your plan adjusted" on the next session. `excludingSessionId` leaves out
        /// the session being shown, so its own changes are not announced to it.
        public func latestChanges(templateId: String, excludingSessionId: String? = nil) -> [Change] {
            let mine = changes.filter { $0.templateId == templateId && $0.sessionId != excludingSessionId }
            guard let last = mine.last else { return [] }
            return mine.filter { $0.sessionId == last.sessionId }
        }
    }

    /// What `afterSession` produced.
    public struct Outcome: Equatable, Sendable {
        public var template: WorkoutTemplate
        public var changes: [Change]
        public var state: State
        /// A deload starts with the next session because most lifts stalled.
        public var startedDeload: Bool
        /// The template rows changed: store `template`.
        public var templateChanged: Bool { !changes.filter { $0.from != $0.to }.isEmpty }
    }

    // MARK: - After a session

    /// Updates `template` from `session` (finished, from this template).
    ///
    /// - Parameters:
    ///   - exercise: looks an exercise up by id.
    ///   - lastTrainedBefore: when the previous finished session started (any template), for the deload rules.
    ///   - startedLight: whether a row's exercise was a beginner's start-light first time in this session
    ///     (`LastPerformance.startsLight` against the history before it).
    ///   - harderVariation: an exercise to suggest when bodyweight work reaches the rep cap.
    public static func afterSession(
        _ session: WorkoutSession,
        template: WorkoutTemplate,
        state: State,
        exercise: (String) -> Exercise?,
        injuries: Set<BodyPart>,
        lastTrainedBefore: Date?,
        startedLight: (String) -> Bool = { _ in false },
        harderVariation: (Exercise) -> Exercise? = { _ in nil },
        calendar: Calendar
    ) -> Outcome {
        var state = state
        let unchanged = Outcome(template: template, changes: [], state: state, startedDeload: false)
        guard session.isCompleted, session.templateId == template.id,
              !state.processedSessionIds.contains(session.id) else { return unchanged }
        state.processedSessionIds = Array((state.processedSessionIds + [session.id]).suffix(keptSessionIds))
        if template.isPhysio { return Outcome(template: template, changes: [], state: state, startedDeload: false) }

        let date = session.endedAt ?? session.startedAt
        if state.cycleStart == nil { state.cycleStart = calendar.startOfDay(for: session.startedAt) }
        // A deload session is lighter on purpose: it says nothing about strength.
        if deload(at: session.startedAt, state: state, lastTrainedBefore: lastTrainedBefore, calendar: calendar) != nil {
            return Outcome(template: template, changes: [], state: state, startedDeload: false)
        }

        var updated = template
        var changes: [Change] = []
        var evaluated = 0
        var stalled = 0
        for index in updated.exercises.indices {
            let row = updated.exercises[index]
            guard !row.isRest, let ex = exercise(row.exerciseId) else { continue }
            let logged = session.sets.filter { $0.exerciseId == row.exerciseId }.sorted { $0.orderIndex < $1.orderIndex }
            guard !logged.isEmpty, isProgressable(ex, injuries: injuries) else { continue }
            let rowState = state.rows[row.id] ?? RowState()
            let decision = decide(row: row, exercise: ex, logged: logged, rowState: rowState,
                                  startedLight: startedLight(ex.id), harderVariation: harderVariation)
            state.rows[row.id] = decision.state
            if decision.evaluated {
                evaluated += 1
                if decision.state.missStreak >= stallsForDeload { stalled += 1 }
            }
            guard let reason = decision.reason else { continue }
            let from = Prescription(row)
            let handSet = rowState.lastWritten == nil && template.origin == .user && decision.to != from
            changes.append(Change(
                templateId: template.id, rowId: row.id, exerciseId: row.exerciseId, sessionId: session.id,
                date: date, from: reason == .keptYourValue ? (rowState.lastWritten ?? from) : from,
                to: decision.to, reason: reason,
                overridesHandSet: handSet, suggestedExerciseId: decision.suggestedExerciseId))
            updated.exercises[index].defaultSets = decision.to.sets
            updated.exercises[index].defaultReps = decision.to.reps
            updated.exercises[index].defaultWeight = decision.to.weight
        }

        // Most lifts stuck twice in a row: rest a week now rather than at week 5.
        var startedDeload = false
        if evaluated >= 2, stalled * 2 > evaluated {
            let start = calendar.startOfDay(for: date)
            let end = calendar.date(byAdding: .day, value: 7, to: start) ?? start
            state.stallDeloadStart = date
            state.stallDeloadEnd = end
            state.cycleStart = end
            for key in state.rows.keys where updated.exercises.contains(where: { $0.id == key }) {
                state.rows[key]?.missStreak = 0
            }
            startedDeload = true
        }
        state.changes = Array((state.changes + changes).suffix(keptChanges))
        return Outcome(template: updated, changes: changes, state: state, startedDeload: startedDeload)
    }

    struct Decision {
        var to: Prescription
        var state: RowState
        var reason: Reason?
        var evaluated: Bool
        var suggestedExerciseId: String?
    }

    /// One row's next prescription.
    static func decide(
        row: TemplateExercise, exercise: Exercise, logged: [SetEntry], rowState: RowState,
        startedLight: Bool, harderVariation: (Exercise) -> Exercise?
    ) -> Decision {
        let current = Prescription(row)
        var state = rowState
        func hold(evaluated: Bool = false) -> Decision {
            state.lastWritten = current
            return Decision(to: current, state: state, reason: nil, evaluated: evaluated)
        }
        func change(_ to: Prescription, _ reason: Reason, suggestion: String? = nil) -> Decision {
            state.lastWritten = to
            return Decision(to: to, state: state, reason: reason, evaluated: true, suggestedExerciseId: suggestion)
        }

        // The user changed this row by hand since the last adjustment: theirs wins.
        if let written = rowState.lastWritten, written != current {
            state = RowState(lastWritten: current, baseReps: current.reps)
            return Decision(to: current, state: state, reason: .keptYourValue, evaluated: false)
        }
        guard let target = row.defaultReps, target > 0, row.defaultSets > 0 else { return hold() }
        if state.baseReps == nil { state.baseReps = target }
        let baseReps = state.baseReps ?? target
        // Fewer sets than planned: an unfinished exercise, not a verdict.
        guard logged.count >= row.defaultSets else { return hold() }
        let counted = Array(logged.prefix(row.defaultSets))
        let hit = counted.allSatisfy { $0.reps >= target }
        let unit = ExerciseUnit(legacy: exercise.unit) ?? .kg

        if unit == .kg {
            let weights = counted.compactMap(\.weight).filter { $0 > 0 }
            // Weight left blank on some sets: nothing reliable to go on.
            guard !weights.isEmpty, weights.count == counted.count, let worked = weights.min() else { return hold() }
            let plan = row.defaultWeight ?? 0
            // W-2: the beginner found their weight — that is the plan now, no jump yet.
            if startedLight, rowState.lastWritten == nil {
                state.missStreak = 0
                guard abs(worked - plan) > 0.001 else { return hold(evaluated: true) }
                return change(Prescription(sets: row.defaultSets, reps: target, weight: worked), .foundYourWeight)
            }
            // Lighter than planned (a bad day, a sore spot): the user's choice, no verdict.
            if worked + 0.001 < plan { return hold() }
            if hit {
                state.missStreak = 0
                let base = worked
                if let step = step(for: exercise, at: base) {
                    if target > baseReps {
                        return change(Prescription(sets: row.defaultSets, reps: baseReps, weight: base + step), .topOfRange)
                    }
                    return change(Prescription(sets: row.defaultSets, reps: target, weight: base + step), .hitAllReps)
                }
                // Light weight: a rep first, the step at the top of the range.
                if target < baseReps + repRangeWidth {
                    return change(Prescription(sets: row.defaultSets, reps: target + 1, weight: base), .repsUp)
                }
                return change(Prescription(sets: row.defaultSets, reps: baseReps, weight: base + upperStepKg), .topOfRange)
            }
            state.missStreak += 1
            guard state.missStreak >= missesBeforeReduce else { return hold(evaluated: true) }
            state.missStreak = 0
            let base = plan > 0 ? plan : worked
            return change(Prescription(sets: row.defaultSets, reps: target, weight: reduced(base)), .missedThreeTimes)
        }

        // Bodyweight and band: reps, then a harder variation.
        if hit {
            state.missStreak = 0
            if target < unloadedRepCap {
                state.suggestedHarder = false
                return change(Prescription(sets: row.defaultSets, reps: target + 1, weight: row.defaultWeight), .repsUp)
            }
            guard !rowState.suggestedHarder else { return hold(evaluated: true) }
            state.suggestedHarder = true
            let suggestion = unit == .bodyweight ? harderVariation(exercise)?.id : nil
            return change(current, .harderVariation, suggestion: suggestion)
        }
        state.missStreak += 1
        guard state.missStreak >= missesBeforeReduce else { return hold(evaluated: true) }
        state.missStreak = 0
        let fewer = max(target - 2, 1)
        guard fewer < target else { return hold(evaluated: true) }
        return change(Prescription(sets: row.defaultSets, reps: fewer, weight: row.defaultWeight), .missedThreeTimes)
    }

    // MARK: - Rules

    /// Whether the engine may touch an exercise: reps-based, not rehab, not ruled
    /// out by an injury.
    public static func isProgressable(_ exercise: Exercise, injuries: Set<BodyPart>) -> Bool {
        if ExerciseUnit(legacy: exercise.unit) == .minutes { return false }
        if !exercise.rehabFor.isEmpty { return false }
        if MuscleGroup(legacy: exercise.primaryMuscle ?? "") == .rehab { return false }
        return exercise.contraindicatedFor.isDisjoint(with: injuries)
    }

    /// Squats, hinges, lunges and leg muscles take the bigger step.
    public static func isLowerBody(_ exercise: Exercise) -> Bool {
        switch exercise.loadClassOrDefault {
        case .squatPattern, .deadliftPattern: return true
        case .benchPattern, .pressPattern: return false
        case .accessory, .none: break
        }
        switch exercise.pattern {
        case .squat, .hinge, .lunge: return true
        case .horizontalPush, .verticalPush, .horizontalPull, .verticalPull: return false
        case .carry, .coreBrace, .isolation: break
        }
        switch MuscleGroup(legacy: exercise.primaryMuscle ?? "") {
        case .quadriceps, .hamstrings, .glutes, .calves: return true
        default: return false
        }
    }

    /// The weight step for a lift at `weight`, or nil when even the small step is
    /// more than 10% of it (the lift earns reps instead).
    public static func step(for exercise: Exercise, at weight: Double) -> Double? {
        let limit = weight * maxStepFraction + 0.001
        if isLowerBody(exercise), lowerStepKg <= limit { return lowerStepKg }
        return upperStepKg <= limit ? upperStepKg : nil
    }

    /// About 7.5% lighter, rounded down to a loadable weight (2.5 kg steps from
    /// 20 kg, 0.5 kg below), and at least one step lighter.
    public static func reduced(_ weight: Double) -> Double {
        let grain = weight >= 20 ? 2.5 : 0.5
        let target = weight * (1 - reduceFraction)
        var result = (target / grain).rounded(.down) * grain
        if result >= weight - 0.001 { result = weight - grain }
        return max(result, 0)
    }

    // MARK: - Deload

    /// The deload in force at `date`, if any. `lastTrainedBefore` is when the
    /// previous finished session started: none, or a week's break, means no
    /// scheduled deload (a stalled one still holds).
    public static func deload(at date: Date, state: State, lastTrainedBefore: Date?, calendar: Calendar) -> Deload? {
        if let start = state.stallDeloadStart, let end = state.stallDeloadEnd, date >= start, date < end {
            return Deload(reason: .stalled, until: end)
        }
        guard let cycleStart = state.cycleStart, let last = lastTrainedBefore,
              date.timeIntervalSince(last) < Double(breakDays) * 86_400 else { return nil }
        let day = calendar.startOfDay(for: date)
        guard let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: cycleStart), to: day).day,
              days >= 0 else { return nil }
        let week = days / 7
        guard week % cycleWeeks == cycleWeeks - 1 else { return nil }
        let weekEnd = calendar.date(byAdding: .day, value: (week + 1) * 7, to: calendar.startOfDay(for: cycleStart))
        return Deload(reason: .scheduled, until: weekEnd ?? day)
    }

    /// A deload's set count: ~60% of the plan's, at least one.
    public static func deloadSets(_ sets: Int) -> Int {
        max(1, Int((Double(sets) * deloadSetFraction).rounded()))
    }

    /// The exercise to suggest when bodyweight work reaches the rep cap: a loaded
    /// exercise of the same pattern (and muscle where possible) that fits the
    /// profile's equipment and injuries.
    public static func harderVariation(
        for exercise: Exercise, in pool: [Exercise], profile: UserProfile?,
        canonicalMuscle: (Exercise) -> String? = { $0.primaryMuscle }
    ) -> Exercise? {
        ExerciseSwap.candidates(for: exercise, in: pool, profile: profile, canonicalMuscle: canonicalMuscle)
            .first { ExerciseUnit(legacy: $0.exercise.unit) == .kg && $0.exercise.pattern == exercise.pattern }?
            .exercise
    }
}
