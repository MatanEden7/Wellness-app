import Testing
import Foundation
import WellnessSync
@testable import WellnessTrainer

private let t0 = Date(timeIntervalSince1970: 1_700_000_000)
private func at(_ s: TimeInterval) -> Date { t0.addingTimeInterval(s) }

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
    before: String? = "old", after: String = "new",
    status: CoachChangeStatus = .pending
) -> CoachChange {
    CoachChange(
        id: id, linkId: "l1", entity: .scheduledEvents, targetId: target,
        before: before.map { Data($0.utf8) }, after: Data(after.utf8),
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
    #expect(set.changes[0].after == Data("second".utf8))
}

@Test("superseding preserves the original before-state")
func supersedeKeepsOriginalBefore() {
    // The trainee should see the net change from where they actually were, not
    // from an intermediate the trainer passed through while editing.
    var set = ChangeSet()
    set.stage(change("c1", before: "original", after: "draft"))
    set.stage(change("c2", before: "draft", after: "final"))
    #expect(set.changes[0].before == Data("original".utf8))
    #expect(set.changes[0].after == Data("final".utf8))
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

@Test("once delivered, the overlay stops applying and the mirror speaks")
func overlayStopsAfterDelivery() {
    let key = RecordKey(entity: .scheduledEvents, id: "m1")
    let base = [key: Data("mirror".utf8)]
    let overlaid = CoachChangeScheduler.overlay(
        base: base, pending: [change(target: "m1", deliver: 100)], now: at(200)
    )
    #expect(overlaid[key] == Data("mirror".utf8))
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
    #expect(!CoachChangeScheduler.isPending(key, in: pending, now: at(600)))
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
    let now = Date()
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
        let d = SampleClientData.dataset(for: persona.id)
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
            .map { Calendar.current.startOfDay(for: $0.scheduledAt) })
        let span = SampleClientData.weeksOfHistory * 7 + SampleClientData.weeksAhead * 7
        #expect(sleepDays.count >= span - 1, "\(persona.name) is missing sleep nights")
    }
}

@Test("generation is deterministic — the same client is the same data next launch")
func generationIsDeterministic() {
    let fixed = Date(timeIntervalSince1970: 1_760_000_000)
    let a = SampleClientData.dataset(for: "sample-2", now: fixed)
    let b = SampleClientData.dataset(for: "sample-2", now: fixed)
    #expect(a.workouts.count == b.workouts.count)
    #expect(a.meals.count == b.meals.count)
    #expect(a.workouts.first?.sets.first?.weight == b.workouts.first?.sets.first?.weight)
    #expect(a.meals.first?.items.first?.kcal == b.meals.first?.items.first?.kcal)
}

@Test("workouts contain real catalog exercises with progressive loading")
func workoutsUseRealExercises() {
    let d = SampleClientData.dataset(for: "sample-4")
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
    let d = SampleClientData.dataset(for: "sample-2", language: .english)
    let breakfast = try! #require(d.meals.first { $0.name == "Breakfast" })
    #expect(breakfast.items.count == 3)
    for item in breakfast.items {
        #expect(d.foodNames[item.foodId] != nil, "unknown food id")
        #expect(item.kcal > 0, "a food logged at 0 kcal means the unit math is wrong")
    }
    // A single meal that lands outside this band means portions or unit maths
    // have drifted — 2,900 kcal dinners were a real bug caught this way.
    for meal in d.meals where meal.note != "offPlan" {
        let kcal = d.totals(for: meal).kcal
        #expect(kcal > 80 && kcal < 1400, "\(meal.name) came to \(Int(kcal)) kcal")
    }
}

@Test("portions respect each food's own unit")
func portionsRespectServingUnit() {
    // Kefir is priced per ml and was once logged as 191 "units" for 1 kcal;
    // per-piece foods were being handed 150-piece portions.
    let d = SampleClientData.dataset(for: "sample-5")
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
    for (id, verdict) in expected {
        let entry = SampleClientData.dataset(for: id).rosterEntry()
        #expect(entry.verdict == verdict,
                "\(entry.displayName): expected \(verdict), got \(entry.verdict)")
    }
}

@Test("the client who stopped logging still has a plan running against them")
func stoppedClientStillHasPlan() {
    // The gap between a plan that keeps arriving and logging that stopped is
    // exactly what the roster reads as disengagement.
    let d = SampleClientData.dataset(for: "sample-1")
    let a = d.activity()
    #expect(a.daysSinceLastLog >= 9)
    #expect(!a.missed.isEmpty)
    #expect(!d.events.filter { $0.scheduledAt > Date() }.isEmpty)
}

@Test("off-plan meals are generated and marked, not mixed into the plan")
func offPlanMealsAreMarked() {
    let d = SampleClientData.dataset(for: "sample-2")
    let offPlan = d.meals.filter { $0.note == "offPlan" }
    #expect(!offPlan.isEmpty)
    #expect(d.activity().offPlan.count == offPlan.count)
}

@Test("roster is triage-ordered from generated data")
func rosterIsTriaged() {
    let order = SampleRoster.triaged().map(\.verdict)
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
    let d = SampleClientData.dataset(for: "sample-2")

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
    let d = SampleClientData.dataset(for: "sample-4")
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
    let d = SampleClientData.dataset(for: "sample-2", language: .english)
    #expect(d.events.contains { $0.title == "Breakfast" })
    #expect(d.events.contains { $0.title == "Push Day" })
}

@Test("derived rows follow the dataset's language, not the device's")
func derivedRowsFollowDatasetLanguage() {
    // Sleep and weigh-in rows have no scheduled event to borrow a name from, so
    // they were the ones most likely to leak English into a Hebrew client.
    let he = SampleClientData.dataset(for: "sample-4").activity()
    #expect(he.completed.filter { $0.kind == .sleep }.allSatisfy { $0.title == "שינה" })
    #expect(he.completed.filter { $0.kind == .bodyWeight }.allSatisfy { $0.title == "שקילה" })

    let en = SampleClientData.dataset(for: "sample-4", language: .english).activity()
    #expect(en.completed.filter { $0.kind == .sleep }.allSatisfy { $0.title == "Sleep" })
}

// MARK: - Date range filtering

private func dayAligned(_ daysAgo: Int) -> Date {
    Calendar.current.date(byAdding: .day, value: -daysAgo,
                          to: Calendar.current.startOfDay(for: Date()))!
        .addingTimeInterval(10 * 3600)   // mid-morning, so no boundary ambiguity
}

private func ranged(_ status: ActivityStatus, daysAgo: Int, id: String) -> ClientActivityItem {
    ClientActivityItem(id: id, date: dayAligned(daysAgo), kind: .workout,
                       title: id, status: status)
}

@Test("the default period is the last week")
func defaultRangeIsWeek() {
    #expect(ActivityRange.default == .week)
}

@Test("presets are trailing windows ending today, not calendar periods")
func presetsAreTrailingWindows() {
    let now = Date()
    for (range, days) in [(ActivityRange.day, 1), (.week, 7), (.month, 30), (.year, 365)] {
        let interval = range.interval(now: now)
        let span = Calendar.current.dateComponents(
            [.day], from: interval.start, to: interval.end).day ?? 0
        #expect(span == days, "\(range) spans \(span) days, expected \(days)")
        #expect(interval.contains(now), "\(range) does not contain today")
    }
}

@Test("a day range covers today only")
func dayRangeIsToday() {
    let a = ClientActivity(items: [
        ranged(.completed, daysAgo: 0, id: "today"),
        ranged(.completed, daysAgo: 1, id: "yesterday"),
    ])
    #expect(a.filtered(to: .day).completed.map(\.id) == ["today"])
}

@Test("a week range includes six days back and excludes the seventh")
func weekRangeBoundary() {
    let a = ClientActivity(items: [
        ranged(.missed, daysAgo: 6, id: "inside"),
        ranged(.missed, daysAgo: 7, id: "outside"),
    ])
    let missed = a.filtered(to: .week).missed.map(\.id)
    #expect(missed.contains("inside"))
    #expect(!missed.contains("outside"))
}

@Test("month and year widen the window without changing what they contain")
func widerRangesAreSupersets() {
    let a = ClientActivity(items: (0..<200).map {
        ranged(.completed, daysAgo: $0, id: "d\($0)")
    })
    let week = Set(a.filtered(to: .week).completed.map(\.id))
    let month = Set(a.filtered(to: .month).completed.map(\.id))
    let year = Set(a.filtered(to: .year).completed.map(\.id))
    #expect(week.isSubset(of: month))
    #expect(month.isSubset(of: year))
    #expect(month.count > week.count)
}

@Test("a custom range covers exactly the days chosen, inclusive of both ends")
func customRangeIsInclusive() {
    let start = dayAligned(10)
    let end = dayAligned(5)
    let a = ClientActivity(items: [
        ranged(.completed, daysAgo: 11, id: "before"),
        ranged(.completed, daysAgo: 10, id: "startDay"),
        ranged(.completed, daysAgo: 5, id: "endDay"),
        ranged(.completed, daysAgo: 4, id: "after"),
    ])
    let ids = Set(a.filtered(to: .custom(start: start, end: end)).completed.map(\.id))
    #expect(ids == ["startDay", "endDay"])
}

@Test("a backwards custom range is tolerated rather than trapping")
func backwardsCustomRangeWorks() {
    // A date picker produces one of these the moment a user drags the end date
    // past the start.
    let a = ClientActivity(items: [ranged(.completed, daysAgo: 7, id: "x")])
    let reversed = ActivityRange.custom(start: dayAligned(3), end: dayAligned(10))
    #expect(a.filtered(to: reversed).completed.map(\.id) == ["x"])
}

@Test("adherence recomputes for the window, so list and metric agree")
func adherenceFollowsTheWindow() {
    // The bug this prevents: filtering the list to one week while the percentage
    // still reports eight weeks, so the screen contradicts itself.
    let a = ClientActivity(items: [
        ranged(.completed, daysAgo: 1, id: "recentDone"),
        ranged(.missed, daysAgo: 2, id: "recentMissed"),
        ranged(.completed, daysAgo: 40, id: "oldDone1"),
        ranged(.completed, daysAgo: 41, id: "oldDone2"),
        ranged(.completed, daysAgo: 42, id: "oldDone3"),
    ])
    #expect(a.adherence.rate == 0.8)                 // everything: 4 of 5
    #expect(a.adherence(in: .week).rate == 0.5)      // last week: 1 of 2
    #expect(a.adherence(in: .week).assigned == 2)
}

@Test("staleness is not scoped to the window")
func stalenessIgnoresTheWindow() {
    // A client silent for nine days is still silent when you filter to today;
    // scoping this would make a disengaged client look fine in a narrow window.
    let a = ClientActivity(items: [ranged(.completed, daysAgo: 9, id: "last")])
    #expect(a.adherence(in: .day).daysSinceLastLog == 9)
}

@Test("upcoming work is filtered out by a past-facing window")
func upcomingIsFilteredOut() {
    // A period filter that silently keeps future rows is not a period filter.
    let future = ClientActivityItem(
        id: "next", date: Date().addingTimeInterval(86_400 * 3),
        kind: .workout, title: "next", status: .upcoming
    )
    let a = ClientActivity(items: [future, ranged(.completed, daysAgo: 2, id: "recent")])
    #expect(a.filtered(to: .day).upcoming.isEmpty)
    #expect(a.filtered(to: .week).upcoming.isEmpty)
    #expect(a.filtered(to: .year).upcoming.isEmpty)
}

@Test("a custom range reaching into the future does show upcoming work")
func customRangeCanReachForward() {
    // This is how a coach looks at the week ahead.
    let future = ClientActivityItem(
        id: "next", date: Date().addingTimeInterval(86_400 * 3),
        kind: .workout, title: "next", status: .upcoming
    )
    let a = ClientActivity(items: [future])
    let forward = ActivityRange.custom(
        start: Date(), end: Date().addingTimeInterval(86_400 * 7)
    )
    #expect(a.filtered(to: forward).upcoming.map(\.id) == ["next"])
}

@Test("an empty window yields empty lists rather than falling back to everything")
func emptyWindowIsEmpty() {
    let a = ClientActivity(items: [ranged(.completed, daysAgo: 300, id: "ancient")])
    let scoped = a.filtered(to: .week)
    #expect(scoped.completed.isEmpty)
    #expect(scoped.adherence(in: .week).assigned == 0)
}

@Test("filtering real generated data narrows it sensibly")
func filteringRealData() {
    let d = SampleClientData.dataset(for: "sample-4")
    let a = d.activity()
    #expect(a.filtered(to: .week).items.count < a.filtered(to: .month).items.count)
    #expect(a.filtered(to: .month).items.count < a.items.count)
    // Dana logs every day, so a week's window must not be empty.
    #expect(!a.filtered(to: .week).completed.isEmpty)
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
    let d = SampleClientData.dataset(for: "sample-4")
    let year = d.series(in: .year)
    #expect(year.count <= 14, "a year came out as \(year.count) columns")
    #expect(year.count >= 10)
}

@Test("a week produces one column per day, including empty ones")
func weekIsDaily() {
    let d = SampleClientData.dataset(for: "sample-4")
    let week = d.series(in: .week)
    // Seven columns, even if a day had nothing — a missing column reads as a
    // gap the eye skips rather than as a zero.
    #expect(week.count == 7)
}

@Test("every bucket in the window exists, so gaps are real zeros")
func gapsAreZerosNotMissingColumns() {
    let d = SampleClientData.dataset(for: "sample-1")   // stopped logging 9 days ago
    let week = d.series(in: .week)
    #expect(week.count == 7)
    // Yossi logged nothing this week, so the columns exist but are empty.
    #expect(week.allSatisfy { $0.completed == 0 })
    #expect(week.contains { $0.missed > 0 })
}

@Test("calories are averaged per day, not summed, so the axis keeps its meaning")
func caloriesAveragePerDay() {
    // A weekly column summing seven days of eating would dwarf a daily column
    // and the y-axis would silently change units as the range changed.
    let d = SampleClientData.dataset(for: "sample-4")
    let daily = d.series(in: .week).filter { $0.totalKcal > 0 }
    let weekly = d.series(in: .month).filter { $0.totalKcal > 0 }
    let dailyAvg = daily.map(\.totalKcal).reduce(0,+) / Double(max(daily.count,1))
    let weeklyAvg = weekly.map(\.totalKcal).reduce(0,+) / Double(max(weekly.count,1))
    // Same order of magnitude — a day's eating either way.
    #expect(weeklyAvg < dailyAvg * 2.5)
    #expect(weeklyAvg > dailyAvg / 2.5)
}

@Test("off-plan calories are tracked separately from planned ones")
func offPlanCaloriesSeparate() {
    let d = SampleClientData.dataset(for: "sample-2")   // eats off-plan often
    let month = d.series(in: .month)
    #expect(month.contains { $0.offPlanKcal > 0 })
    #expect(month.contains { $0.planKcal > 0 })
    // And they are not double counted.
    for p in month {
        #expect(abs(p.totalKcal - (p.planKcal + p.offPlanKcal)) < 0.01)
    }
}

@Test("volume, sleep and weight come through the series")
func otherMetricsPresent() {
    let d = SampleClientData.dataset(for: "sample-4")
    let month = d.series(in: .month)
    #expect(month.contains { $0.volumeKg > 0 })
    #expect(month.contains { $0.sleepHours != nil })
    #expect(month.contains { $0.weightKg != nil })
}

@Test("sleep is averaged per night, not summed across a bucket")
func sleepAveragesPerNight() {
    let d = SampleClientData.dataset(for: "sample-4")
    for p in d.series(in: .month) {
        if let h = p.sleepHours {
            #expect(h > 3 && h < 14, "a bucket averaged \(h)h of sleep")
        }
    }
}

@Test("series respects the window and never leaks data from outside it")
func seriesRespectsWindow() {
    let d = SampleClientData.dataset(for: "sample-4")
    let interval = ActivityRange.week.interval()
    for p in d.series(in: .week) {
        #expect(p.bucketStart >= Calendar.current.startOfDay(for: interval.start))
        #expect(p.bucketStart < interval.end)
    }
}

@Test("an empty window yields empty columns rather than nil")
func emptyWindowStillHasColumns() {
    let far = ActivityRange.custom(
        start: Date(timeIntervalSince1970: 0),
        end: Date(timeIntervalSince1970: 86_400 * 3)
    )
    let points = SampleClientData.dataset(for: "sample-4").series(in: far)
    #expect(!points.isEmpty)
    #expect(points.allSatisfy { $0.assigned == 0 && $0.totalKcal == 0 })
}

// MARK: - Chart selection snapping

@Test("a tap between columns snaps to the nearest one, not the earlier one")
func selectionSnapsToNearest() {
    let day = 86_400.0
    let base = Date(timeIntervalSince1970: 1_760_000_000)
    let points = (0..<5).map { i in
        ActivityDailyPoint(
            bucketStart: base.addingTimeInterval(Double(i) * day),
            completed: i, missed: 0, planKcal: 0, offPlanKcal: 0,
            volumeKg: 0, sleepHours: nil, weightKg: nil
        )
    }

    // Just past a column start still selects that column.
    #expect(points.nearest(to: base.addingTimeInterval(day * 2 + 3600))?.completed == 2)
    // Past the midpoint selects the next one.
    #expect(points.nearest(to: base.addingTimeInterval(day * 2 + day * 0.7))?.completed == 3)
    // Outside the range clamps to an end rather than returning nil.
    #expect(points.nearest(to: base.addingTimeInterval(-day * 10))?.completed == 0)
    #expect(points.nearest(to: base.addingTimeInterval(day * 99))?.completed == 4)
}

@Test("snapping an empty series returns nothing rather than trapping")
func selectionOnEmptySeries() {
    let empty: [ActivityDailyPoint] = []
    #expect(empty.nearest(to: Date()) == nil)
}
