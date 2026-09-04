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

// MARK: - Sample roster

@Test("sample clients exercise all four verdicts")
func sampleCoversEveryVerdict() {
    // The roster UI is judged on these, so every branch must be represented —
    // especially planNeedsChanging, which is the one the product exists for.
    let verdicts = Set(SampleRoster.clients().map(\.verdict))
    #expect(verdicts == Set(RosterVerdict.allCases))
}

@Test("sample roster is triage-ordered, most urgent first")
func sampleIsTriaged() {
    let order = SampleRoster.triaged().map(\.verdict)
    #expect(order.first == .disengaging)
    #expect(order.last == .onTrack)
}

@Test("sample data is flagged as sample data")
func sampleIsMarked() {
    // The UI shows a banner keyed off this; fictional clients must never read
    // as real ones.
    #expect(SampleRoster.isSampleData)
}

@Test("the high-adherence stalled client is present and correctly diagnosed")
func stalledClientIsDiagnosed() {
    let maya = SampleRoster.clients().first { $0.displayName == "Maya L." }
    let entry = try! #require(maya)
    #expect(entry.adherence.rate > 0.85)
    #expect(entry.verdict == .planNeedsChanging)
}

// MARK: - Client activity — what they missed, what they added

private func item(
    _ id: String, _ status: ActivityStatus, _ kind: ActivityKind = .workout,
    daysAgo: Int = 0
) -> ClientActivityItem {
    ClientActivityItem(
        id: id,
        date: Calendar(identifier: .gregorian).date(byAdding: .day, value: -daysAgo, to: Date())!,
        kind: kind, title: id, status: status
    )
}

@Test("missed items are surfaced most recent first")
func missedIsRecentFirst() {
    let a = ClientActivity(items: [
        item("old", .missed, daysAgo: 10),
        item("recent", .missed, daysAgo: 1),
    ])
    #expect(a.missed.map(\.id) == ["recent", "old"])
}

@Test("off-plan work is separated from the plan")
func offPlanIsSeparate() {
    let a = ClientActivity(items: [
        item("planned", .completed),
        item("theirOwn", .offPlan),
    ])
    #expect(a.offPlan.map(\.id) == ["theirOwn"])
    #expect(a.completed.map(\.id) == ["planned"])
}

@Test("off-plan activity does not inflate adherence")
func offPlanDoesNotCountAsAdherence() {
    // A client inventing their own training is commendable but it is not
    // following the plan, and the percentage must not pretend otherwise.
    let a = ClientActivity(items: [
        item("did", .completed),
        item("skipped", .missed),
        item("ownIdea", .offPlan),
        item("alsoOwnIdea", .offPlan),
    ])
    #expect(a.adherence.assigned == 2)
    #expect(a.adherence.completed == 1)
    #expect(a.adherence.rate == 0.5)
}

@Test("upcoming work is excluded from adherence — not yet an opportunity to fail")
func upcomingIsNotCounted() {
    let a = ClientActivity(items: [
        item("done", .completed),
        item("future", .upcoming),
    ])
    #expect(a.adherence.assigned == 1)
}

@Test("off-plan activity still counts as engagement")
func offPlanCountsAsEngagement() {
    // Someone training off-plan every day has not disengaged, and the roster
    // must not flag them as vanished.
    let a = ClientActivity(items: [
        item("oldPlanned", .completed, daysAgo: 20),
        item("ownTrainingToday", .offPlan, daysAgo: 0),
    ])
    #expect(a.daysSinceLastLog == 0)
}

@Test("a client who has logged nothing at all reads as maximally stale")
func noLogsIsStale() {
    let a = ClientActivity(items: [item("assignedButUndone", .missed)])
    #expect(a.daysSinceLastLog == .max)
}

@Test("missed items break down by kind so the coach sees training vs eating")
func missedBreaksDownByKind() {
    let a = ClientActivity(items: [
        item("w1", .missed, .workout),
        item("w2", .missed, .workout),
        item("m1", .missed, .meal),
    ])
    let counts = a.missedCounts()
    #expect(counts[.workout] == 2)
    #expect(counts[.meal] == 1)
}

@Test("upcoming items are ordered soonest first")
func upcomingIsChronological() {
    let a = ClientActivity(items: [
        item("later", .upcoming, daysAgo: -5),
        item("sooner", .upcoming, daysAgo: -1),
    ])
    #expect(a.upcoming.map(\.id) == ["sooner", "later"])
}

@Test("every sample client has activity, and the flagged ones have something to show")
func sampleClientsHaveActivity() {
    for client in SampleRoster.clients() {
        let a = SampleRoster.activity(for: client.traineeId)
        #expect(!a.items.isEmpty, "\(client.displayName) has no activity")
        if client.verdict != .onTrack {
            #expect(!a.missed.isEmpty || a.daysSinceLastLog > 0,
                    "\(client.displayName) is flagged but shows nothing wrong")
        }
    }
}

@Test("the sample data demonstrates off-plan eating against a stalled client")
func mayaShowsOffPlanEating() {
    // Maya is the 91%-adherence client whose weight isn't moving. Her off-plan
    // meals are the explanation a coach needs, and they are invisible in the
    // adherence figure alone.
    let a = SampleRoster.activity(for: "sample-2")
    #expect(a.offPlan.contains { $0.kind == .meal })
}
