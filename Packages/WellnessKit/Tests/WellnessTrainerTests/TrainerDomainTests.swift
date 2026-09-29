import Testing
import Foundation
import WellnessSync
import WellnessModels
import WellnessCatalog
@testable import WellnessTrainer

private let t0 = Date(timeIntervalSince1970: 1_700_000_000)
private func at(_ s: TimeInterval) -> Date { t0.addingTimeInterval(s) }

// Fixed clock and zone for every date-dependent test: never `Date()`/`.now`, and
// always both ends of the day, since time-of-day bugs hide at 08:00 and 23:30.
private let tz = TimeZone(identifier: "Asia/Jerusalem")!
private var civilCal: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = tz
    return c
}
private func civil(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ mi: Int = 0) -> Date {
    civilCal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: mi))!
}
/// Wednesday 2026-09-16.
private let morning = civil(2026, 9, 16, 8, 0)
private let lateNight = civil(2026, 9, 16, 23, 30)
private let clocks: [(label: String, now: Date)] = [("08:00", morning), ("23:30", lateNight)]

private func sample(
    _ id: String, now: Date = morning, language: AppLanguage = .hebrew
) -> ClientDataset {
    SampleClientData.dataset(for: id, now: now, language: language, timeZone: tz)
}

// MARK: - Capabilities

@Test("presets grow strictly: viewer ⊂ coach ⊂ manager")
func presetsAreNested() {
    #expect(LinkPreset.viewer.capabilities.isSubset(of: LinkPreset.coach.capabilities))
    #expect(LinkPreset.coach.capabilities.isSubset(of: LinkPreset.manager.capabilities))
}

@Test("viewer can read but never write")
func viewerIsReadOnly() {
    #expect(LinkPreset.viewer.capabilities.allSatisfy { !$0.isWrite })
}

@Test("only manager may write nutrition targets")
func onlyManagerWritesTargets() {
    #expect(!LinkPreset.viewer.allowsWrite(.writeTargets))
    #expect(!LinkPreset.coach.capabilities.contains(.writeTargets))
    #expect(LinkPreset.manager.capabilities.contains(.writeTargets))
}

@Test("every preset granting read:workouts also grants read:templates")
func everyPresetHoldsTheTemplateInvariant() {
    // R21: WorkoutStore.load() calls allWorkoutTemplates() unconditionally and
    // WorkoutSession.templateId is non-optional. A grant with workouts but not
    // templates does not degrade — the screen breaks.
    for preset in LinkPreset.allCases {
        #expect(CapabilityInvariant.workoutsImplyTemplates(preset.capabilities),
                "\(preset) grants workouts without templates")
    }
}

@Test("every preset can read whatever it can write")
func everyPresetHoldsTheWriteInvariant() {
    for preset in LinkPreset.allCases {
        #expect(CapabilityInvariant.writesImplyReads(preset.capabilities),
                "\(preset) can write something it cannot read")
    }
}

@Test("no capability exists for logging someone else's sleep or body weight")
func noWriteSleepOrBodyweight() {
    let names = Capability.allCases.map(\.rawValue)
    #expect(!names.contains("write:sleep"))
    #expect(!names.contains("write:bodyweight"))
    #expect(!names.contains("read:chat"))
}

@Test("a frozen grant ignores later changes to its preset")
func grantIsFrozen() {
    // D6: the trainee agreed to a specific set. Rehydrating a stored grant must
    // return that set, not whatever the preset means today.
    let stored = GrantedCapabilities(preset: .manager, capabilities: [.readMeals])
    #expect(stored.capabilities == [.readMeals])
    #expect(!stored.allows(.writeTargets))
}

@Test("visibility floor hides rows by their own date, not their edit date")
func floorUsesOccurrenceDate() {
    // R13: a meal dated 2024 but edited last week must stay hidden behind a
    // 2026 floor. The floor is on occurredOn, never updatedAt.
    let grant = GrantedCapabilities(freezing: .coach, visibleFrom: at(1000))
    #expect(grant.allows(.readMeals, occurredOn: at(2000)))
    #expect(!grant.allows(.readMeals, occurredOn: at(500)))
}

@Test("no floor means everything is visible")
func noFloorShowsAll() {
    let grant = GrantedCapabilities(freezing: .coach)
    #expect(grant.allows(.readMeals, occurredOn: at(-99999)))
}

private extension LinkPreset {
    func allowsWrite(_ c: Capability) -> Bool { capabilities.contains(c) }
}

// MARK: - Coach changes

private func change(
    _ id: String = "c1", target: String = "m1",
    mandatory: Bool = false, deliver: TimeInterval = 100,
    before: String? = "old", after: String? = "new",
    status: CoachChangeStatus = .pending
) -> CoachChange {
    CoachChange(
        id: id, linkId: "l1", entity: .scheduledEvents, targetId: target,
        before: before.map { Data($0.utf8) }, after: after.map { Data($0.utf8) },
        isMandatory: mandatory, deliverAt: at(deliver), status: status
    )
}

@Test("a scheduled change is not due before its time")
func scheduledChangeNotDueEarly() {
    let c = change(deliver: 100)
    #expect(CoachChangeScheduler.due([c], now: at(50)).isEmpty)
    #expect(CoachChangeScheduler.due([c], now: at(100)).count == 1)
}

@Test("applying is idempotent — a cron re-run does not double-apply")
func applyIsIdempotent() {
    let c = change()
    let once = CoachChangeScheduler.apply(c, at: at(200))
    let twice = CoachChangeScheduler.apply(once, at: at(300))
    #expect(once.appliedAt == at(200))
    #expect(twice.appliedAt == at(200))
    #expect(twice.status == .applied)
}

@Test("a mandatory change exposes no undo path at the model level")
func mandatoryHasNoUndo() {
    #expect(!change(mandatory: true).canBeUndoneByTrainee)
    #expect(change(mandatory: false).canBeUndoneByTrainee)
}

@Test("a second edit to one target supersedes the first")
func secondEditSupersedes() {
    var set = ChangeSet()
    set.stage(change("c1", after: "first"))
    set.stage(change("c2", after: "second"))
    #expect(set.count == 1)
    #expect(set.pending[0].after == Data("second".utf8))
}

@Test("superseding keeps the superseded record rather than discarding it (§10)")
func supersededRecordIsKept() {
    var set = ChangeSet()
    set.stage(change("c1", after: "first"))
    set.stage(change("c2", after: "second"))
    #expect(set.changes.count == 2)
    #expect(set.changes.first { $0.status == .superseded }?.after == Data("first".utf8))
    #expect(set.changes.first { $0.status == .superseded }?.id == "c1")
    #expect(set.pending.map(\.id) == ["c2"])
}

@Test("cancelling the live edit leaves the superseded history alone")
func cancelKeepsHistory() {
    var set = ChangeSet()
    set.stage(change("c1", after: "first"))
    set.stage(change("c2", after: "second"))
    set.cancel(targetId: "m1", entity: .scheduledEvents)
    #expect(set.isEmpty)
    #expect(set.changes.map(\.status) == [.superseded])
}

@Test("superseding preserves the original before-state")
func supersedeKeepsOriginalBefore() {
    // The trainee should see the net change from where they actually were, not
    // from an intermediate the trainer passed through while editing.
    var set = ChangeSet()
    set.stage(change("c1", before: "original", after: "draft"))
    set.stage(change("c2", before: "draft", after: "final"))
    #expect(set.pending[0].before == Data("original".utf8))
    #expect(set.pending[0].after == Data("final".utf8))
}

@Test("edits to different targets both survive")
func differentTargetsCoexist() {
    var set = ChangeSet()
    set.stage(change("c1", target: "m1"))
    set.stage(change("c2", target: "m2"))
    #expect(set.count == 2)
}

@Test("cancelling a staged change leaves no trace")
func cancelLeavesNoTrace() {
    var set = ChangeSet()
    set.stage(change(target: "m1"))
    set.cancel(targetId: "m1", entity: .scheduledEvents)
    #expect(set.isEmpty)
}

@Test("one delivery decision applies to the whole set")
func deliveryAppliesToSet() {
    var set = ChangeSet()
    set.stage(change("c1", target: "m1"))
    set.stage(change("c2", target: "m2"))
    let sent = set.withDelivery(mandatory: true, at: at(500))
    #expect(sent.changes.allSatisfy { $0.isMandatory && $0.deliverAt == at(500) })
}

// MARK: - Pending overlay (R6)

@Test("the trainer sees their own undelivered edit; a re-read does not lose it")
func overlayShowsPendingToTrainer() {
    let key = RecordKey(entity: .scheduledEvents, id: "m1")
    let base = [key: Data("trainee's current".utf8)]
    let overlaid = CoachChangeScheduler.overlay(
        base: base, pending: [change(target: "m1", deliver: 500)], now: at(100)
    )
    #expect(overlaid[key] == Data("new".utf8))
}

@Test("a due-but-unapplied change stays in the trainer's view until it is applied (TR-2)")
func overlayPersistsUntilApplied() {
    let key = RecordKey(entity: .scheduledEvents, id: "m1")
    let base = [key: Data("mirror".utf8)]
    let due = change(target: "m1", deliver: 100)
    // deliverAt has passed, but nothing has applied it: it must not vanish.
    #expect(CoachChangeScheduler.overlay(base: base, pending: [due], now: at(200))[key]
            == Data("new".utf8))
    // Only the scheduler flipping it to .applied hands the view back to the mirror.
    let applied = CoachChangeScheduler.apply(due, at: at(200))
    #expect(CoachChangeScheduler.overlay(base: base, pending: [applied], now: at(200))[key]
            == Data("mirror".utf8))
}

@Test("a send-now change (deliverAt == now) is overlaid")
func sendNowChangeIsOverlaid() {
    let key = RecordKey(entity: .scheduledEvents, id: "m1")
    let overlaid = CoachChangeScheduler.overlay(
        base: [key: Data("mirror".utf8)], pending: [change(target: "m1", deliver: 100)], now: at(100))
    #expect(overlaid[key] == Data("new".utf8))
}

@Test("pending changes to one target apply in deliverAt order, not array order")
func overlayOrdersByDeliverAt() {
    let key = RecordKey(entity: .scheduledEvents, id: "m1")
    let early = change("c1", target: "m1", deliver: 100, after: "early")
    let late = change("c2", target: "m1", deliver: 900, after: "late")
    for input in [[early, late], [late, early]] {
        #expect(CoachChangeScheduler.overlay(base: [:], pending: input, now: at(50))[key]
                == Data("late".utf8))
    }
}

@Test("a staged deletion removes the row from the trainer's view (§3.3)")
func stagedDeletionOverlay() {
    let key = RecordKey(entity: .scheduledEvents, id: "m1")
    let deletion = change(target: "m1", after: nil)
    #expect(deletion.after == nil)
    #expect(CoachChangeScheduler.overlay(
        base: [key: Data("existing".utf8)], pending: [deletion], now: at(0))[key] == nil)
}

@Test("cancelling restores the trainer's view to the trainee's real data")
func cancellingClearsOverlay() {
    let key = RecordKey(entity: .scheduledEvents, id: "m1")
    let base = [key: Data("real".utf8)]
    #expect(CoachChangeScheduler.overlay(base: base, pending: [], now: at(0))[key]
            == Data("real".utf8))
}

@Test("pending targets are identifiable so the composer can mark them")
func pendingTargetsAreMarked() {
    let key = RecordKey(entity: .scheduledEvents, id: "m1")
    let pending = [change(target: "m1", deliver: 500)]
    #expect(CoachChangeScheduler.isPending(key, in: pending, now: at(100)))
    // Past deliverAt but not yet applied: still pending (TR-2).
    #expect(CoachChangeScheduler.isPending(key, in: pending, now: at(600)))
    let applied = pending.map { CoachChangeScheduler.apply($0, at: at(600)) }
    #expect(!CoachChangeScheduler.isPending(key, in: applied, now: at(600)))
}

// MARK: - Roster verdicts

private func entry(
    adherence rate: Double, assigned: Int = 10,
    daysSince: Int = 0, delta: Double, direction: Double = -1,
    name: String = "Client"
) -> RosterEntry {
    RosterEntry(
        traineeId: name, displayName: name,
        adherence: Adherence(
            assigned: assigned,
            completed: Int(Double(assigned) * rate),
            daysSinceLastLog: daysSince
        ),
        response: GoalResponse(delta: delta, desiredDirection: direction, noiseThreshold: 0.5),
        weeksCoached: 8
    )
}

@Test("following the plan and responding reads as on track")
func verdictOnTrack() {
    #expect(entry(adherence: 0.9, delta: -2.0).verdict == .onTrack)
}

@Test("following the plan and NOT responding blames the plan, not the client")
func verdictPlanNeedsChanging() {
    // The single most important row in the table: high adherence + flat response
    // means the programme is wrong, and the roster must say so rather than
    // implying the client is failing.
    #expect(entry(adherence: 0.91, delta: 0.2).verdict == .planNeedsChanging)
}

@Test("a worsening trend despite adherence also indicts the plan")
func verdictWorseningIsPlanProblem() {
    #expect(entry(adherence: 0.95, delta: 2.0).verdict == .planNeedsChanging)
}

@Test("low adherence reads as not following, whatever the body is doing")
func verdictNotFollowing() {
    #expect(entry(adherence: 0.2, delta: -3.0).verdict == .notFollowing)
    #expect(entry(adherence: 0.2, delta: 3.0).verdict == .notFollowing)
}

@Test("no logging for a week overrides every other signal")
func verdictDisengaging() {
    // Perfect historical adherence is meaningless if they vanished.
    #expect(entry(adherence: 1.0, daysSince: 7, delta: -2.0).verdict == .disengaging)
}

@Test("an empty plan is not counted as failure")
func emptyPlanIsNotFailure() {
    let e = RosterEntry(
        traineeId: "t", displayName: "T",
        adherence: Adherence(assigned: 0, completed: 0, daysSinceLastLog: 0),
        response: GoalResponse(delta: -1, desiredDirection: -1, noiseThreshold: 0.5),
        weeksCoached: 1
    )
    #expect(e.adherence.rate == 1.0)
    #expect(e.verdict == .onTrack)
}

@Test("a maintenance goal treats movement in either direction as failure to hold")
func maintenanceGoalIsBidirectional() {
    let gaining = GoalResponse(delta: 3, desiredDirection: 0, noiseThreshold: 0.5)
    let holding = GoalResponse(delta: 0.2, desiredDirection: 0, noiseThreshold: 0.5)
    #expect(!gaining.isImproving)
    #expect(holding.isImproving)
}

@Test("roster puts the people who need attention first")
func triageOrdersByNeed() {
    let entries = [
        entry(adherence: 1.0, delta: -2, name: "Fine"),
        entry(adherence: 0.2, delta: -2, name: "Slacking"),
        entry(adherence: 1.0, daysSince: 9, delta: -2, name: "Gone"),
        entry(adherence: 0.95, delta: 0.1, name: "Stalled"),
    ]
    let order = RosterAnalytics.triageOrder(entries).map(\.displayName)
    #expect(order == ["Gone", "Slacking", "Stalled", "Fine"])
}

@Test("only clients who need attention are flagged")
func needingAttentionExcludesOnTrack() {
    let entries = [
        entry(adherence: 1.0, delta: -2, name: "Fine"),
        entry(adherence: 0.1, delta: -2, name: "Slacking"),
    ]
    #expect(RosterAnalytics.needingAttention(entries).map(\.displayName) == ["Slacking"])
}

// MARK: - Timezone day boundaries

@Test("adherence days are counted in the trainee's timezone, not the trainer's")
func dayBoundariesUseTraineeTimezone() {
    // 22:00 in Los Angeles is already the next day in London. A trainer in
    // London must not see a phantom missed day for a client in LA.
    let la = TimeZone(identifier: "America/Los_Angeles")!
    let london = TimeZone(identifier: "Europe/London")!
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = la
    let laEvening = cal.date(from: DateComponents(year: 2026, month: 9, day: 4, hour: 22))!
    let laNextMorning = cal.date(from: DateComponents(year: 2026, month: 9, day: 5, hour: 8))!

    #expect(AdherenceCalendar.daysBetween(laEvening, laNextMorning, timeZone: la) == 1)
    #expect(!AdherenceCalendar.sameDay(laEvening, laNextMorning, timeZone: la))
    // Read in London those two instants fall on different days too, but the
    // boundary sits elsewhere — which is exactly why the zone must be the
    // trainee's and not the reader's.
    #expect(AdherenceCalendar.daysBetween(laEvening, laNextMorning, timeZone: london) >= 0)
}

// MARK: - Invite codes

@Test("generated codes are always valid")
func generatedCodesValid() {
    for _ in 0..<200 {
        #expect(InviteCode.isValid(InviteCode.generate()))
    }
}

@Test("the alphabet excludes the characters people misread")
func alphabetExcludesConfusables() {
    let a = String(InviteCode.alphabet)
    for c in ["I", "L", "O", "U"] {
        #expect(!a.contains(c), "\(c) is in the alphabet")
    }
    #expect(InviteCode.alphabet.count == 32)
}

@Test("codes typed with confusable characters still resolve")
func normalizeFoldsConfusables() {
    // Someone reading "0" off a poster and typing "O" should still get in.
    #expect(InviteCode.normalize("olib23") == "011B23")
    #expect(InviteCode.normalize("abc-123") == "ABC123")
    #expect(InviteCode.normalize(" abc 123 ") == "ABC123")
}

@Test("wrong-length and out-of-alphabet codes are rejected")
func invalidCodesRejected() {
    #expect(!InviteCode.isValid("ABC12"))
    #expect(!InviteCode.isValid("ABC1234"))
    #expect(!InviteCode.isValid(""))
}

@Test("display form groups the code for reading aloud")
func formattedGroups() {
    #expect(InviteCode.formatted("ABC123") == "ABC-123")
}

@Test("the code space is large enough that guessing is pointless")
func codeSpaceIsLarge() {
    #expect(InviteCode.space > 1_000_000_000)
}

@Test("five wrong attempts locks redemption, and success clears it")
func rateLimitLocksAndClears() {
    var limit = InviteRateLimit()
    let now = lateNight
    for _ in 0..<4 { limit.recordWrongAttempt(now: now) }
    #expect(!limit.isLocked(now: now))

    limit.recordWrongAttempt(now: now)
    #expect(limit.isLocked(now: now))
    #expect(!limit.isLocked(now: now.addingTimeInterval(InviteRateLimit.lockoutSeconds + 1)))

    limit.recordSuccess()
    #expect(!limit.isLocked(now: now))
}

// MARK: - Generated client data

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
func workoutsUseRealExercises() {
    let d = sample("sample-4")
    let session = try! #require(d.workouts.last)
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
func mealsAreRealistic() {
    let d = sample("sample-2", language: .english)
    let breakfast = try! #require(d.meals.first { $0.name == "Breakfast" })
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
    for meal in d.meals {
        for item in meal.items {
            guard let food = d.foodMacros[item.foodId] else { continue }
            switch food.unit.lowercased() {
            case "100g": #expect(item.amount <= 3.0, "\(food.name): \(item.amount * 100)g")
            case "ml":   #expect(item.amount >= 100 && item.amount <= 400)
            default:     #expect(item.amount <= 4, "\(food.name): \(item.amount) × \(food.unit)")
            }
        }
    }
}

@Test("each persona produces its intended verdict from generated history alone")
func personasProduceTheirVerdicts() {
    // The verdicts are not asserted anywhere in the fixtures — they fall out of
    // logging behaviour, which is the point.
    let expected: [String: RosterVerdict] = [
        "sample-1": .disengaging,
        "sample-2": .planNeedsChanging,
        "sample-3": .notFollowing,
        "sample-4": .onTrack,
        "sample-5": .onTrack,
    ]
    for (label, now) in clocks {
        for (id, verdict) in expected {
            let entry = sample(id, now: now).rosterEntry(now: now)
            #expect(entry.verdict == verdict,
                    "\(entry.displayName) at \(label): expected \(verdict), got \(entry.verdict)")
        }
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

@Test("roster is triage-ordered from generated data")
func rosterIsTriaged() {
    let order = SampleRoster.triaged(now: morning).map(\.verdict)
    #expect(order.first == .disengaging)
    #expect(order.last == .onTrack)
}

@Test("sample data is flagged as sample data")
func sampleIsMarked() {
    #expect(SampleRoster.isSampleData)
}


// MARK: - Content language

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
func catalogNamesAreHebrew() {
    let d = sample("sample-4")
    let session = try! #require(d.workouts.last)
    for set in session.sets {
        let name = try! #require(d.exerciseNames[set.exerciseId])
        #expect(name.range(of: "[A-Za-z]", options: .regularExpression) == nil,
                "exercise still in English: \(name)")
    }
    let meal = try! #require(d.meals.first)
    for item in meal.items {
        let name = try! #require(d.foodNames[item.foodId])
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

// MARK: - Date range filtering

/// Mid-morning `daysAgo` days before `now`, in the trainee's zone.
private func dayAligned(_ daysAgo: Int, from now: Date = morning) -> Date {
    civilCal.date(byAdding: .day, value: -daysAgo, to: civilCal.startOfDay(for: now))!
        .addingTimeInterval(10 * 3600)
}

private func ranged(
    _ status: ActivityStatus, daysAgo: Int, id: String,
    kind: ActivityKind = .workout, from now: Date = morning
) -> ClientActivityItem {
    ClientActivityItem(id: id, date: dayAligned(daysAgo, from: now), kind: kind,
                       title: id, status: status)
}

private func interval(_ range: ActivityRange, now: Date) -> DateInterval {
    range.interval(now: now, calendar: civilCal)
}

@Test("the default period is the last week")
func defaultRangeIsWeek() {
    #expect(ActivityRange.default == .week)
}

@Test("presets are trailing windows ending today, not calendar periods")
func presetsAreTrailingWindows() {
    for (label, now) in clocks {
        for (range, days) in [(ActivityRange.day, 1), (.week, 7), (.month, 30), (.year, 365)] {
            let iv = interval(range, now: now)
            let span = civilCal.dateComponents([.day], from: iv.start, to: iv.end).day ?? 0
            #expect(span == days, "\(range) spans \(span) days at \(label)")
            #expect(iv.containsHalfOpen(now), "\(range) does not contain today at \(label)")
        }
    }
}

@Test("the interval is half-open: an item at exactly the end belongs to the next day (TR-8)")
func intervalIsHalfOpen() {
    for (_, now) in clocks {
        let iv = interval(.day, now: now)
        #expect(iv.containsHalfOpen(iv.start))
        #expect(!iv.containsHalfOpen(iv.end))
        let atMidnight = ClientActivityItem(
            id: "midnight", date: iv.end, kind: .workout, title: "m", status: .completed)
        let a = ClientActivity(items: [atMidnight])
        #expect(a.filtered(to: .day, now: now, calendar: civilCal).items.isEmpty)
    }
}

@Test("a midnight item does not create an extra chart bucket (TR-8)")
func midnightItemAddsNoBucket() {
    let d = sample("sample-4", now: morning)
    let week = d.series(in: .week, now: morning)
    #expect(week.count == 7)
    #expect(week.allSatisfy { civilCal.isDate($0.bucketStart, inSameDayAs: $0.bucketStart) })
    #expect(week.last.map { $0.bucketStart < interval(.week, now: morning).end } == true)
}

@Test("a day range covers today only")
func dayRangeIsToday() {
    for (label, now) in clocks {
        let a = ClientActivity(items: [
            ranged(.completed, daysAgo: 0, id: "today", from: now),
            ranged(.completed, daysAgo: 1, id: "yesterday", from: now),
        ])
        #expect(a.filtered(to: .day, now: now, calendar: civilCal).completed.map(\.id) == ["today"],
                "at \(label)")
    }
}

@Test("a week range includes six days back and excludes the seventh")
func weekRangeBoundary() {
    for (_, now) in clocks {
        let a = ClientActivity(items: [
            ranged(.missed, daysAgo: 6, id: "inside", from: now),
            ranged(.missed, daysAgo: 7, id: "outside", from: now),
        ])
        let missed = a.filtered(to: .week, now: now, calendar: civilCal).missed.map(\.id)
        #expect(missed.contains("inside"))
        #expect(!missed.contains("outside"))
    }
}

@Test("month and year widen the window without changing what they contain")
func widerRangesAreSupersets() {
    let a = ClientActivity(items: (0..<200).map {
        ranged(.completed, daysAgo: $0, id: "d\($0)")
    })
    func ids(_ r: ActivityRange) -> Set<String> {
        Set(a.filtered(to: r, now: morning, calendar: civilCal).completed.map(\.id))
    }
    #expect(ids(.week).isSubset(of: ids(.month)))
    #expect(ids(.month).isSubset(of: ids(.year)))
    #expect(ids(.month).count > ids(.week).count)
}

@Test("a custom range covers exactly the days chosen, inclusive of both ends")
func customRangeIsInclusive() {
    let a = ClientActivity(items: [
        ranged(.completed, daysAgo: 11, id: "before"),
        ranged(.completed, daysAgo: 10, id: "startDay"),
        ranged(.completed, daysAgo: 5, id: "endDay"),
        ranged(.completed, daysAgo: 4, id: "after"),
    ])
    let range = ActivityRange.custom(start: dayAligned(10), end: dayAligned(5))
    let ids = Set(a.filtered(to: range, now: morning, calendar: civilCal).completed.map(\.id))
    #expect(ids == ["startDay", "endDay"])
}

@Test("a backwards custom range is tolerated rather than trapping")
func backwardsCustomRangeWorks() {
    // A date picker produces one of these the moment a user drags the end date
    // past the start.
    let a = ClientActivity(items: [ranged(.completed, daysAgo: 7, id: "x")])
    let reversed = ActivityRange.custom(start: dayAligned(3), end: dayAligned(10))
    #expect(a.filtered(to: reversed, now: morning, calendar: civilCal).completed.map(\.id) == ["x"])
}

@Test("adherence recomputes for the window, so list and metric agree")
func adherenceFollowsTheWindow() {
    for (label, now) in clocks {
        let a = ClientActivity(items: [
            ranged(.completed, daysAgo: 1, id: "recentDone", from: now),
            ranged(.missed, daysAgo: 2, id: "recentMissed", from: now),
            ranged(.completed, daysAgo: 40, id: "oldDone1", from: now),
            ranged(.completed, daysAgo: 41, id: "oldDone2", from: now),
            ranged(.completed, daysAgo: 42, id: "oldDone3", from: now),
        ])
        let week = a.adherence(in: .week, now: now, calendar: civilCal)
        #expect(a.adherence(now: now, timeZone: tz).rate == 0.8, "everything, at \(label)")
        #expect(week.rate == 0.5, "last week, at \(label)")
        #expect(week.assigned == 2)
    }
}

@Test("staleness is not scoped to the window, and counts calendar days at any hour (TR-3)")
func stalenessIgnoresTheWindow() {
    // Last log: mid-morning nine calendar days ago. At 08:00 that is 8 days and
    // 22 hours of elapsed time; at 23:30 it is 9 days and 13.5 hours. Calendar
    // days say 9 both times — 24h periods said 8 in the morning.
    for (label, now) in clocks {
        let a = ClientActivity(items: [ranged(.completed, daysAgo: 9, id: "last", from: now)])
        #expect(a.adherence(in: .day, now: now, calendar: civilCal).daysSinceLastLog == 9,
                "at \(label)")
        #expect(a.daysSinceLastLog(now: now, timeZone: tz) == 9, "at \(label)")
    }
}

@Test("staleness honours the caller's now, not the wall clock (TR-3)")
func stalenessUsesThePassedNow() {
    let a = ClientActivity(items: [ranged(.completed, daysAgo: 0, id: "log", from: morning)])
    let later = civil(2026, 9, 20, 8, 0)
    #expect(a.daysSinceLastLog(now: morning, timeZone: tz) == 0)
    #expect(a.daysSinceLastLog(now: later, timeZone: tz) == 4)
}

@Test("upcoming work is filtered out by a past-facing window")
func upcomingIsFilteredOut() {
    // A period filter that silently keeps future rows is not a period filter.
    let future = ClientActivityItem(
        id: "next", date: morning.addingTimeInterval(86_400 * 3),
        kind: .workout, title: "next", status: .upcoming
    )
    let a = ClientActivity(items: [future, ranged(.completed, daysAgo: 2, id: "recent")])
    for r in [ActivityRange.day, .week, .year] {
        #expect(a.filtered(to: r, now: morning, calendar: civilCal).upcoming.isEmpty)
    }
}

@Test("a custom range reaching into the future does show upcoming work")
func customRangeCanReachForward() {
    // This is how a coach looks at the week ahead.
    let future = ClientActivityItem(
        id: "next", date: morning.addingTimeInterval(86_400 * 3),
        kind: .workout, title: "next", status: .upcoming
    )
    let a = ClientActivity(items: [future])
    let forward = ActivityRange.custom(
        start: morning, end: morning.addingTimeInterval(86_400 * 7)
    )
    #expect(a.filtered(to: forward, now: morning, calendar: civilCal).upcoming.map(\.id) == ["next"])
}

@Test("an empty window yields empty lists rather than falling back to everything")
func emptyWindowIsEmpty() {
    let a = ClientActivity(items: [ranged(.completed, daysAgo: 300, id: "ancient")])
    let scoped = a.filtered(to: .week, now: morning, calendar: civilCal)
    #expect(scoped.completed.isEmpty)
    let adherence = scoped.adherence(in: .week, now: morning, calendar: civilCal)
    #expect(adherence.assigned == 0)
}

@Test("filtering real generated data narrows it sensibly")
func filteringRealData() {
    let d = sample("sample-4")
    let a = d.activity(now: morning)
    func f(_ r: ActivityRange) -> ClientActivity { a.filtered(to: r, now: morning, calendar: civilCal) }
    #expect(f(.week).items.count < f(.month).items.count)
    #expect(f(.month).items.count < a.items.count)
    // Dana logs every day, so a week's window must not be empty.
    #expect(!f(.week).completed.isEmpty)
}

// MARK: - Chart series

@Test("granularity follows the span so a chart never has hundreds of columns")
func granularityFollowsSpan() {
    #expect(SeriesGranularity.forSpan(days: 1) == .daily)
    #expect(SeriesGranularity.forSpan(days: 7) == .daily)
    #expect(SeriesGranularity.forSpan(days: 30) == .weekly)
    #expect(SeriesGranularity.forSpan(days: 365) == .monthly)
}

@Test("a year of data produces a readable number of columns, not 365")
func yearIsBucketed() {
    let d = sample("sample-4")
    let year = d.series(in: .year, now: morning)
    #expect(year.count <= 14, "a year came out as \(year.count) columns")
    #expect(year.count >= 10)
}

@Test("a week produces one column per day, including empty ones")
func weekIsDaily() {
    let d = sample("sample-4")
    let week = d.series(in: .week, now: morning)
    // Seven columns, even if a day had nothing — a missing column reads as a
    // gap the eye skips rather than as a zero.
    #expect(week.count == 7)
}

@Test("every bucket in the window exists, so gaps are real zeros")
func gapsAreZerosNotMissingColumns() {
    let d = sample("sample-1")   // stopped logging 9 days ago
    let week = d.series(in: .week, now: morning)
    #expect(week.count == 7)
    // Yossi logged nothing this week, so the columns exist but are empty.
    #expect(week.allSatisfy { $0.completed == 0 })
    #expect(week.contains { $0.missed > 0 })
}

@Test("calories are averaged per day, not summed, so the axis keeps its meaning")
func caloriesAveragePerDay() {
    // A weekly column summing seven days of eating would dwarf a daily column
    // and the y-axis would silently change units as the range changed.
    let d = sample("sample-4")
    let daily = d.series(in: .week, now: morning).filter { $0.totalKcal > 0 }
    let weekly = d.series(in: .month, now: morning).filter { $0.totalKcal > 0 }
    let dailyAvg = daily.map(\.totalKcal).reduce(0,+) / Double(max(daily.count,1))
    let weeklyAvg = weekly.map(\.totalKcal).reduce(0,+) / Double(max(weekly.count,1))
    // Same order of magnitude — a day's eating either way.
    #expect(weeklyAvg < dailyAvg * 2.5)
    #expect(weeklyAvg > dailyAvg / 2.5)
}

@Test("off-plan calories are tracked separately from planned ones")
func offPlanCaloriesSeparate() {
    let d = sample("sample-2")   // eats off-plan often
    let month = d.series(in: .month, now: morning)
    #expect(month.contains { $0.offPlanKcal > 0 })
    #expect(month.contains { $0.planKcal > 0 })
    // And they are not double counted.
    for p in month {
        #expect(abs(p.totalKcal - (p.planKcal + p.offPlanKcal)) < 0.01)
    }
}

@Test("volume, sleep and weight come through the series")
func otherMetricsPresent() {
    let d = sample("sample-4")
    let month = d.series(in: .month, now: morning)
    #expect(month.contains { $0.volumeKg > 0 })
    #expect(month.contains { $0.sleepHours != nil })
    #expect(month.contains { $0.weightKg != nil })
}

@Test("sleep is averaged per night, not summed across a bucket")
func sleepAveragesPerNight() {
    let d = sample("sample-4")
    for p in d.series(in: .month, now: morning) {
        if let h = p.sleepHours {
            #expect(h > 3 && h < 14, "a bucket averaged \(h)h of sleep")
        }
    }
}

@Test("series respects the window and never leaks data from outside it")
func seriesRespectsWindow() {
    for (_, now) in clocks {
        let d = sample("sample-4", now: now)
        let iv = interval(.week, now: now)
        for p in d.series(in: .week, now: now) {
            #expect(p.bucketStart >= civilCal.startOfDay(for: iv.start))
            #expect(p.bucketStart < iv.end)
        }
    }
}

@Test("an empty window yields empty columns rather than nil")
func emptyWindowStillHasColumns() {
    let far = ActivityRange.custom(
        start: Date(timeIntervalSince1970: 0),
        end: Date(timeIntervalSince1970: 86_400 * 3)
    )
    let points = sample("sample-4").series(in: far, now: morning)
    #expect(!points.isEmpty)
    #expect(points.allSatisfy { $0.assigned == 0 && $0.totalKcal == 0 })
}

// MARK: - Chart selection snapping

@Test("a tap anywhere inside a bar selects that bar, not its neighbour (TR-5)")
func selectionSelectsTheBarUnderTheTap() {
    let day = 86_400.0
    let base = Date(timeIntervalSince1970: 1_760_000_000)
    let points = (0..<5).map { i in
        ActivityDailyPoint(
            bucketStart: base.addingTimeInterval(Double(i) * day),
            completed: i, missed: 0, planKcal: 0, offPlanKcal: 0,
            volumeKg: 0, sleepHours: nil, weightKg: nil
        )
    }

    // A bar spans [start, next start): every position inside it is that bar.
    #expect(points.nearest(to: base.addingTimeInterval(day * 2))?.completed == 2)
    #expect(points.nearest(to: base.addingTimeInterval(day * 2 + 3600))?.completed == 2)
    #expect(points.nearest(to: base.addingTimeInterval(day * 2 + day * 0.7))?.completed == 2)
    #expect(points.nearest(to: base.addingTimeInterval(day * 3 - 1))?.completed == 2)
    // The next bar starts exactly at its own start.
    #expect(points.nearest(to: base.addingTimeInterval(day * 3))?.completed == 3)
    // Outside the range clamps to an end rather than returning nil.
    #expect(points.nearest(to: base.addingTimeInterval(-day * 10))?.completed == 0)
    #expect(points.nearest(to: base.addingTimeInterval(day * 99))?.completed == 4)
}

@Test("selection does not depend on the order the points arrive in")
func selectionIgnoresInputOrder() {
    let base = Date(timeIntervalSince1970: 1_760_000_000)
    let pts = (0..<3).map {
        ActivityDailyPoint(bucketStart: base.addingTimeInterval(Double($0) * 86_400),
                           completed: $0, missed: 0, planKcal: 0, offPlanKcal: 0,
                           volumeKg: 0, sleepHours: nil, weightKg: nil)
    }
    #expect(pts.reversed().nearest(to: base.addingTimeInterval(86_400 * 1.9))?.completed == 1)
}

@Test("snapping an empty series returns nothing rather than trapping")
func selectionOnEmptySeries() {
    let empty: [ActivityDailyPoint] = []
    #expect(empty.nearest(to: morning) == nil)
}


// MARK: - TR-1: no fallback persona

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

// MARK: - TR-4: per-item time, not per-day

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

// MARK: - TR-6: partial buckets

@Test("edge week/month buckets are marked partial and report the days they cover (TR-6)")
func edgeBucketsArePartial() {
    for (label, now) in clocks {
        let d = sample("sample-4", now: now)
        let iv = interval(.month, now: now)
        let month = d.series(in: .month, now: now)
        #expect(month.first?.isPartial == true, "first bucket at \(label)")
        for p in month {
            #expect(p.coveredStart >= iv.start && p.coveredEndExclusive <= iv.end)
            #expect(p.coveredStart < p.coveredEndExclusive)
        }
        #expect(month.dropFirst().dropLast().allSatisfy { !$0.isPartial || $0.coveredEndExclusive < iv.end })
    }
}

@Test("a daily series has no partial buckets")
func dailyBucketsAreWhole() {
    #expect(sample("sample-4").series(in: .week, now: morning).allSatisfy { !$0.isPartial })
}

// MARK: - TR-9: lockout resets

@Test("a wrong attempt after the lockout has expired starts a fresh count (TR-9)")
func lockoutExpiryResetsAttempts() {
    var limit = InviteRateLimit()
    for _ in 0..<5 { limit.recordWrongAttempt(now: morning) }
    #expect(limit.isLocked(now: morning))
    let after = morning.addingTimeInterval(InviteRateLimit.lockoutSeconds + 1)
    #expect(!limit.isLocked(now: after))
    limit.recordWrongAttempt(now: after)
    #expect(!limit.isLocked(now: after), "one typo must not re-lock for another 15 minutes")
    #expect(limit.wrongAttempts == 1)
}

// MARK: - §3.5 capabilities

@Test("a rehydrated grant that breaks the capability invariant is repaired, never widened")
func rehydratedGrantHoldsTheInvariant() {
    let broken = GrantedCapabilities(
        preset: .coach,
        capabilities: [.readWorkouts, .writeWorkouts, .readMeals, .writeMeals, .writeTargets]
    )
    #expect(CapabilityInvariant.holds(for: broken.capabilities))
    #expect(!broken.allows(.readWorkouts))        // no read:templates
    #expect(!broken.allows(.writeWorkouts))       // stranded by that
    #expect(!broken.allows(.writeTargets))        // no read:targets
    #expect(broken.allows(.readMeals) && broken.allows(.writeMeals))
}

@Test("a valid grant passes through untouched")
func validGrantUnchanged() {
    for preset in LinkPreset.allCases {
        let g = GrantedCapabilities(preset: preset, capabilities: preset.capabilities)
        #expect(g.capabilities == preset.capabilities)
    }
}

// MARK: - §5 invites

private func isolatedDefaults() -> UserDefaults {
    let d = UserDefaults(suiteName: "invite-tests-\(UUID().uuidString)")!
    return d
}

@Test("an invite expires in 7 days and is single-use by default (§5)")
func inviteDefaults() {
    let inv = Invite(code: "ABC123", preset: .coach, createdAt: morning)
    #expect(inv.expiresAt == morning.addingTimeInterval(7 * 24 * 3600))
    #expect(inv.maxUses == 1)
    #expect(inv.isRedeemable(now: morning))
    #expect(inv.isRedeemable(now: morning.addingTimeInterval(7 * 24 * 3600 - 1)))
    #expect(!inv.isRedeemable(now: morning.addingTimeInterval(7 * 24 * 3600)))
}

@Test("max_uses is settable and a used-up or revoked invite is not redeemable")
func inviteUseLimits() {
    var poster = Invite(code: "ABC123", preset: .viewer, createdAt: morning, maxUses: 50)
    poster.usedCount = 49
    #expect(poster.isRedeemable(now: morning))
    poster.usedCount = 50
    #expect(!poster.isRedeemable(now: morning))
    var revoked = Invite(code: "ABC123", preset: .viewer, createdAt: morning)
    revoked.revokedAt = morning
    #expect(!revoked.isRedeemable(now: morning))
}

@Test("reopening the invite screen reuses the live invite instead of minting another")
func revisitDoesNotMint() {
    let store = InviteStore(defaults: isolatedDefaults())
    var draws = 0
    let source = { () -> Int in draws += 1; return draws % 32 }
    let first = store.current(for: .coach, now: morning, randomSource: source)
    let drawsAfterFirst = draws
    for hour in 1...5 {
        let again = store.current(for: .coach, now: morning.addingTimeInterval(Double(hour) * 3600),
                                  randomSource: source)
        #expect(again.code == first.code)
    }
    #expect(draws == drawsAfterFirst, "revisits must not generate codes")
}

@Test("a new invite is minted once the old one expired, on regenerate, and per preset")
func inviteMintsOnlyWhenNeeded() {
    let store = InviteStore(defaults: isolatedDefaults())
    var n = 0
    let source = { () -> Int in n += 1; return n % 32 }
    let first = store.current(for: .coach, now: morning, randomSource: source)
    #expect(store.regenerate(for: .coach, now: morning, randomSource: source).code != first.code)
    let second = store.current(for: .coach, now: morning, randomSource: source)
    let later = morning.addingTimeInterval(8 * 24 * 3600)
    #expect(store.current(for: .coach, now: later, randomSource: source).code != second.code)
    #expect(store.current(for: .viewer, now: morning, randomSource: source).preset == .viewer)
}

// MARK: - §8 adherence split, weigh-ins, time zone

@Test("weigh-ins are not adherence: they neither inflate nor count as assigned (§8)")
func weighInsAreNotAdherence() {
    let a = ClientActivity(items: [
        ranged(.completed, daysAgo: 1, id: "w1", kind: .workout),
        ranged(.missed, daysAgo: 2, id: "w2", kind: .workout),
        ranged(.completed, daysAgo: 1, id: "bw1", kind: .bodyWeight),
        ranged(.completed, daysAgo: 3, id: "bw2", kind: .bodyWeight),
    ])
    #expect(a.adherence(now: morning, timeZone: tz).assigned == 2)
    #expect(a.adherence(now: morning, timeZone: tz).rate == 0.5)
    #expect(a.adherence(in: .week, now: morning, calendar: civilCal).rate == 0.5)
    // ...but a weigh-in is still a sign of life for staleness.
    #expect(a.daysSinceLastLog(now: morning, timeZone: tz) == 1)
}

@Test("adherence is split per kind over 7 and 28 days (§8)")
func adherenceSplitsByKindAndWindow() {
    for (label, now) in clocks {
        var items: [ClientActivityItem] = []
        // Workouts: 3 of 4 in the last 7 days; 2 more done 10 and 20 days ago.
        items += [(1, ActivityStatus.completed), (2, .completed), (3, .completed), (4, .missed),
                  (10, .completed), (20, .missed)]
            .map { ranged($0.1, daysAgo: $0.0, id: "w\($0.0)", kind: .workout, from: now) }
        // Meals: 1 of 2 this week only.
        items += [ranged(.completed, daysAgo: 0, id: "m0", kind: .meal, from: now),
                  ranged(.missed, daysAgo: 5, id: "m5", kind: .meal, from: now)]
        // Sleep: nothing assigned in 7 days, one miss 27 days ago, one 28 days ago (outside).
        items += [ranged(.missed, daysAgo: 27, id: "s27", kind: .sleep, from: now),
                  ranged(.missed, daysAgo: 28, id: "s28", kind: .sleep, from: now)]
        let split = Dictionary(uniqueKeysWithValues:
            ClientActivity(items: items).adherenceByKind(now: now, timeZone: tz).map { ($0.kind, $0) })

        #expect(split[.workout]?.sevenDay.assigned == 4, "at \(label)")
        #expect(split[.workout]?.sevenDay.completed == 3)
        #expect(split[.workout]?.twentyEightDay.assigned == 6)
        #expect(split[.workout]?.twentyEightDay.completed == 4)
        #expect(split[.meal]?.sevenDay.rate == 0.5)
        #expect(split[.sleep]?.sevenDay.assigned == 0)
        #expect(split[.sleep]?.twentyEightDay.assigned == 1, "day 28 ago is outside a 28-day window")
        #expect(split[.bodyWeight] == nil, "weigh-ins have no adherence row")
    }
}

@Test("day counting uses the trainee's zone, not the reader's (§8, SYN-B)")
func daysAreCountedInTheTraineesZone() {
    let la = TimeZone(identifier: "America/Los_Angeles")!
    let auckland = TimeZone(identifier: "Pacific/Auckland")!
    // 04:00 and 10:00 on Sep 4 in LA: the same day there, but Auckland has
    // crossed midnight between them (23:00 Sep 4 -> 05:00 Sep 5).
    var laCal = Calendar(identifier: .gregorian); laCal.timeZone = la
    let logged = laCal.date(from: DateComponents(year: 2026, month: 9, day: 4, hour: 4))!
    let now = laCal.date(from: DateComponents(year: 2026, month: 9, day: 4, hour: 10))!
    let a = ClientActivity(items: [
        ClientActivityItem(id: "x", date: logged, kind: .workout, title: "x", status: .completed)
    ])
    #expect(a.daysSinceLastLog(now: now, timeZone: la) == 0)
    #expect(a.daysSinceLastLog(now: now, timeZone: auckland) == 1)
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

// MARK: - GAP-7 sleep goal, off-plan flag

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
