import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessDomain

private typealias SP = SmartProgression

/// Exercises of every kind the rules tell apart.
private let bench = Fixture.exercise(id: "bench", name: "Bench", primaryMuscle: "chest",
                                     movementPattern: .horizontalPush, mechanic: .compound, loadClass: .benchPattern)
private let squat = Fixture.exercise(id: "squat", name: "Squat", primaryMuscle: "quadriceps",
                                     movementPattern: .squat, mechanic: .compound, loadClass: .squatPattern)
private let curl = Fixture.exercise(id: "curl", name: "Curl", primaryMuscle: "biceps",
                                    movementPattern: .isolation, mechanic: .isolation, loadClass: .accessory)
private let pushUp = Fixture.exercise(id: "pushup", name: "Push-up", primaryMuscle: "chest", unit: "bodyweight",
                                      movementPattern: .horizontalPush, mechanic: .compound)
private let bandRow = Fixture.exercise(id: "bandrow", name: "Band row", primaryMuscle: "back", unit: "band",
                                       movementPattern: .horizontalPull, mechanic: .compound)
private let plank = Fixture.exercise(id: "plank", name: "Plank", primaryMuscle: "core", unit: "minutes",
                                     movementPattern: .coreBrace)
private let kneeRehab = Fixture.exercise(id: "rehab", name: "Terminal knee extension", primaryMuscle: "rehab",
                                         rehabFor: [.knee])
private let overhead = Fixture.exercise(id: "ohp", name: "Overhead press", primaryMuscle: "shoulders",
                                        contraindicatedFor: [.shoulder], movementPattern: .verticalPush,
                                        mechanic: .compound, loadClass: .pressPattern)
private let all = [bench, squat, curl, pushUp, bandRow, plank, kneeRehab, overhead]

private var calendar: Calendar {
    var c = Calendar.wellnessGregorian
    c.timeZone = TestZones.utc
    return c
}

private func day(_ d: Int, _ h: Int = 18) -> Date { at(2026, 3, d, h, zone: TestZones.utc) }

private func row(_ ex: Exercise, sets: Int = 3, reps: Int? = 8, kg: Double? = nil, id: String? = nil) -> TemplateExercise {
    Fixture.templateExercise(id: id ?? "row-\(ex.id)", templateId: "t", exerciseId: ex.id, sets: sets, reps: reps, weight: kg)
}

private func template(_ rows: [TemplateExercise], origin: TemplateOrigin = .generated,
                      kind: WorkoutTemplateKind? = nil) -> WorkoutTemplate {
    Fixture.workoutTemplate(id: "t", origin: origin, exercises: rows, kind: kind)
}

/// A finished session of template "t" on day `d` with `reps` sets of `ex` at `kg`.
private func session(_ id: String, day d: Int, _ work: [(Exercise, [Int], Double?)]) -> WorkoutSession {
    var sets: [SetEntry] = []
    for (ex, reps, kg) in work {
        for r in reps {
            sets.append(Fixture.setEntry(id: "\(id)-\(sets.count)", sessionId: id, exerciseId: ex.id,
                                         orderIndex: sets.count, reps: r, weight: kg))
        }
    }
    return Fixture.session(id: id, templateId: "t", startedAt: day(d), endedAt: day(d, 19), sets: sets)
}

private func run(
    _ s: WorkoutSession, _ t: WorkoutTemplate, _ state: SP.State = .init(), injuries: Set<BodyPart> = [],
    lastTrained: Date? = nil, startedLight: Set<String> = [], harder: Exercise? = nil
) -> SP.Outcome {
    SP.afterSession(
        s, template: t, state: state, exercise: { id in all.first { $0.id == id } },
        injuries: injuries, lastTrainedBefore: lastTrained,
        startedLight: { startedLight.contains($0) }, harderVariation: { _ in harder }, calendar: calendar)
}

private func weight(_ outcome: SP.Outcome, _ ex: Exercise) -> Double? {
    outcome.template.exercises.first { $0.exerciseId == ex.id }?.defaultWeight
}

private func reps(_ outcome: SP.Outcome, _ ex: Exercise) -> Int? {
    outcome.template.exercises.first { $0.exerciseId == ex.id }?.defaultReps
}

@Suite("Smart progression — loaded lifts (W-7)")
struct SmartProgressionLoadedTests {
    @Test("every rep hit: +2.5 kg upper body, +5 kg lower body")
    func stepsByBodyHalf() {
        let t = template([row(bench, kg: 60), row(squat, kg: 80)])
        let out = run(session("s1", day: 2, [(bench, [8, 8, 9], 60), (squat, [8, 8, 8], 80)]), t)
        #expect(weight(out, bench) == 62.5)
        #expect(weight(out, squat) == 85)
        #expect(out.changes.map(\.reason) == [.hitAllReps, .hitAllReps])
        #expect(out.templateChanged)
        #expect(out.state.processedSessionIds == ["s1"])
    }

    @Test("a lower-body step over 10% falls back to 2.5 kg")
    func lowerStepCapped() {
        let out = run(session("s1", day: 2, [(squat, [8, 8, 8], 40)]), template([row(squat, kg: 40)]))
        #expect(weight(out, squat) == 42.5)
    }

    @Test("a light lift earns reps first, then the step with reps back down")
    func repRangeOnLightWeights() {
        var t = template([row(curl, reps: 10, kg: 10)])
        var state = SP.State()
        var expectedReps = 10
        for (i, _) in (0..<SP.repRangeWidth).enumerated() {
            let out = run(session("s\(i)", day: 2 + i, [(curl, Array(repeating: expectedReps, count: 3), 10)]), t, state)
            expectedReps += 1
            #expect(reps(out, curl) == expectedReps)
            #expect(weight(out, curl) == 10)
            #expect(out.changes.first?.reason == .repsUp)
            t = out.template; state = out.state
        }
        let top = run(session("top", day: 10, [(curl, [14, 14, 14], 10)]), t, state)
        #expect(reps(top, curl) == 10)
        #expect(weight(top, curl) == 12.5)
        #expect(top.changes.first?.reason == .topOfRange)
    }

    @Test("a heavier weight than planned becomes the base")
    func heavierThanPlanned() {
        let out = run(session("s1", day: 2, [(bench, [8, 8, 8], 65)]), template([row(bench, kg: 60)]))
        #expect(weight(out, bench) == 67.5)
    }

    @Test("missed reps hold twice, the third miss in a row takes ~7.5% off")
    func missesThenReduce() {
        var t = template([row(bench, kg: 80)])
        var state = SP.State()
        for i in 0..<2 {
            let out = run(session("m\(i)", day: 2 + i * 2, [(bench, [8, 7, 6], 80)]), t, state)
            #expect(weight(out, bench) == 80)
            #expect(out.changes.isEmpty)
            #expect(out.state.rows["row-bench"]?.missStreak == i + 1)
            t = out.template; state = out.state
        }
        let third = run(session("m2", day: 8, [(bench, [7, 6, 6], 80)]), t, state)
        #expect(weight(third, bench) == 72.5)
        #expect(third.changes.first?.reason == .missedThreeTimes)
        #expect(third.state.rows["row-bench"]?.missStreak == 0)
    }

    @Test("a hit in between resets the miss count")
    func hitResetsMisses() {
        var t = template([row(bench, kg: 80)])
        var state = SP.State()
        for (i, r) in [[8, 7, 7], [8, 8, 8], [8, 7, 7], [8, 7, 7]].enumerated() {
            let out = run(session("x\(i)", day: 2 + i, [(bench, r, weight(.init(template: t, changes: [], state: state, startedDeload: false), bench))]), t, state)
            t = out.template; state = out.state
        }
        #expect(weight(.init(template: t, changes: [], state: state, startedDeload: false), bench) == 82.5)
        #expect(state.rows["row-bench"]?.missStreak == 2)
    }

    @Test("reductions land on loadable weights and always go down", arguments: [
        (80.0, 72.5), (100.0, 92.5), (20.0, 17.5), (10.0, 9.0), (2.5, 2.0), (0.5, 0.0),
    ])
    func reducedWeights(from: Double, to: Double) {
        #expect(SP.reduced(from) == to)
    }

    @Test("fewer sets, a lighter weight or blank weights change nothing")
    func noVerdict() {
        let t = template([row(bench, kg: 60)])
        for work in [[(bench, [8, 8], 60.0)], [(bench, [8, 8, 8], 55.0)]] {
            let out = run(session("s", day: 2, work.map { ($0.0, $0.1, Optional($0.2)) }), t)
            #expect(out.changes.isEmpty)
            #expect(out.state.rows["row-bench"]?.missStreak == 0)
        }
        let blank = run(session("b", day: 2, [(bench, [8, 8, 8], nil)]), t)
        #expect(blank.changes.isEmpty)
    }

    @Test("a beginner's start-light session sets the plan to the weight found, no jump")
    func startLightAdoptsWeight() {
        let t = template([row(bench, kg: 40)])
        let out = run(session("s1", day: 2, [(bench, [8, 8, 8], 25)]), t, startedLight: ["bench"])
        #expect(weight(out, bench) == 25)
        #expect(out.changes.first?.reason == .foundYourWeight)
        // From then on, normal double progression.
        let next = run(session("s2", day: 4, [(bench, [8, 8, 8], 25)]), out.template, out.state, lastTrained: day(2))
        #expect(weight(next, bench) == 27.5)
    }
}

@Suite("Smart progression — bodyweight, band and safety (W-7)")
struct SmartProgressionUnloadedTests {
    @Test("bodyweight and band work adds a rep when every rep is hit")
    func repsUp() {
        let t = template([row(pushUp, reps: 12), row(bandRow, reps: 15)])
        let out = run(session("s1", day: 2, [(pushUp, [12, 12, 13], nil), (bandRow, [15, 15, 15], nil)]), t)
        #expect(reps(out, pushUp) == 13)
        #expect(reps(out, bandRow) == 16)
        #expect(out.changes.allSatisfy { $0.reason == .repsUp })
    }

    @Test("at the rep cap a harder variation is suggested once")
    func harderVariationOnce() {
        let t = template([row(pushUp, reps: SP.unloadedRepCap)])
        let cap = SP.unloadedRepCap
        let out = run(session("s1", day: 2, [(pushUp, [cap, cap, cap], nil)]), t, harder: bench)
        #expect(out.changes.first?.reason == .harderVariation)
        #expect(out.changes.first?.suggestedExerciseId == "bench")
        #expect(reps(out, pushUp) == cap)
        #expect(!out.templateChanged)
        let again = run(session("s2", day: 4, [(pushUp, [cap, cap, cap], nil)]), out.template, out.state)
        #expect(again.changes.isEmpty)
    }

    @Test("a band at the cap suggests a stronger band, not an exercise")
    func bandAtCap() {
        let cap = SP.unloadedRepCap
        let out = run(session("s1", day: 2, [(bandRow, [cap, cap, cap], nil)]), template([row(bandRow, reps: cap)]),
                      harder: bench)
        #expect(out.changes.first?.reason == .harderVariation)
        #expect(out.changes.first?.suggestedExerciseId == nil)
    }

    @Test("three bodyweight misses in a row take two reps off")
    func bodyweightReduce() {
        var t = template([row(pushUp, reps: 15)])
        var state = SP.State()
        for i in 0..<3 {
            let out = run(session("m\(i)", day: 2 + i, [(pushUp, [15, 12, 10], nil)]), t, state)
            t = out.template; state = out.state
        }
        #expect(t.exercises[0].defaultReps == 13)
        #expect(state.changes.last?.reason == .missedThreeTimes)
    }

    @Test("timed work, rehab, injury-ruled-out lifts and physio templates are left alone")
    func leftAlone() {
        let rows = [row(plank, reps: 1), row(kneeRehab, reps: 12, kg: 2), row(overhead, kg: 30)]
        let work: [(Exercise, [Int], Double?)] = [(plank, [1, 1, 1], nil), (kneeRehab, [12, 12, 12], 2),
                                                 (overhead, [8, 8, 8], 30)]
        let out = run(session("s1", day: 2, work), template(rows), injuries: [.shoulder])
        #expect(out.changes.isEmpty)
        let physio = run(session("s2", day: 2, [(bench, [8, 8, 8], 60)]), template([row(bench, kg: 60)], kind: .physio))
        #expect(physio.changes.isEmpty)
        #expect(physio.state.processedSessionIds == ["s2"])
    }

    @Test("the same session is never applied twice; unfinished or other-template sessions are ignored")
    func idempotent() {
        let t = template([row(bench, kg: 60)])
        let s = session("s1", day: 2, [(bench, [8, 8, 8], 60)])
        let once = run(s, t)
        let twice = run(s, once.template, once.state)
        #expect(weight(twice, bench) == 62.5)
        #expect(twice.changes.isEmpty)
        var open = s; open.endedAt = nil
        #expect(run(open, t).changes.isEmpty)
        var other = s; other.templateId = "elsewhere"
        #expect(run(other, t).changes.isEmpty)
    }

    @Test("an exercise swapped in for the session leaves the plan row alone")
    func swappedOut() {
        let out = run(session("s1", day: 2, [(squat, [8, 8, 8], 60)]), template([row(bench, kg: 60)]))
        #expect(out.changes.isEmpty)
    }
}

@Suite("Smart progression — hand edits (W-7)")
struct SmartProgressionHandEditTests {
    @Test("a value changed by hand since the last adjustment is kept and said so")
    func handEditKept() {
        let first = run(session("s1", day: 2, [(bench, [8, 8, 8], 60)]), template([row(bench, kg: 60)]))
        var edited = first.template
        edited.exercises[0].defaultWeight = 70   // the user's own number
        let next = run(session("s2", day: 4, [(bench, [8, 8, 8], 70)]), edited, first.state)
        #expect(weight(next, bench) == 70)
        #expect(next.changes.first?.reason == .keptYourValue)
        #expect(next.changes.first?.from.weight == 62.5)
        #expect(next.changes.first?.to.weight == 70)
        // Progress resumes from the user's value.
        let after = run(session("s3", day: 6, [(bench, [8, 8, 8], 70)]), next.template, next.state)
        #expect(weight(after, bench) == 72.5)
    }

    @Test("changing a value on a user-made template the engine never wrote is flagged")
    func overridesFlagged() {
        let mine = run(session("s1", day: 2, [(bench, [8, 8, 8], 60)]), template([row(bench, kg: 60)], origin: .user))
        #expect(mine.changes.first?.overridesHandSet == true)
        let generated = run(session("s1", day: 2, [(bench, [8, 8, 8], 60)]), template([row(bench, kg: 60)]))
        #expect(generated.changes.first?.overridesHandSet == false)
    }

    @Test("sets are never added")
    func neverAddsSets() {
        var t = template([row(bench, sets: 4, kg: 60), row(pushUp, sets: 3, reps: 10)])
        var state = SP.State()
        for i in 0..<10 {
            let w = t.exercises[0].defaultWeight
            let r = t.exercises[1].defaultReps ?? 10
            let out = run(session("s\(i)", day: 1 + i, [(bench, [8, 8, 8, 8], w), (pushUp, [r, r, r], nil)]), t, state,
                          lastTrained: i == 0 ? nil : day(i))
            t = out.template; state = out.state
        }
        #expect(t.exercises.map(\.defaultSets) == [4, 3])
    }
}

@Suite("Smart progression — deload weeks (W-7)")
struct SmartProgressionDeloadTests {
    private let state = SP.State(cycleStart: day(1, 0))

    @Test("the 5th week of each cycle is a deload, when training has been steady")
    func scheduled() {
        // Days 1–28: weeks 1–4. Days 29–35: week 5.
        #expect(SP.deload(at: day(28), state: state, lastTrainedBefore: day(26), calendar: calendar) == nil)
        let deload = SP.deload(at: day(29), state: state, lastTrainedBefore: day(27), calendar: calendar)
        #expect(deload?.reason == .scheduled)
        #expect(deload?.until == at(2026, 4, 5, 0, zone: TestZones.utc))
        #expect(SP.deload(at: at(2026, 4, 5, 9, zone: TestZones.utc), state: state, lastTrainedBefore: day(31),
                          calendar: calendar) == nil)
        // The 10th week too.
        #expect(SP.deload(at: at(2026, 5, 4, 9, zone: TestZones.utc), state: state,
                          lastTrainedBefore: at(2026, 5, 2, 9, zone: TestZones.utc), calendar: calendar)?.reason == .scheduled)
    }

    @Test("no scheduled deload after a week off or on the very first session")
    func breakSkipsDeload() {
        #expect(SP.deload(at: day(29), state: state, lastTrainedBefore: day(20), calendar: calendar) == nil)
        #expect(SP.deload(at: day(29), state: state, lastTrainedBefore: nil, calendar: calendar) == nil)
        #expect(SP.deload(at: day(29), state: SP.State(), lastTrainedBefore: day(27), calendar: calendar) == nil)
    }

    @Test("deload sets are ~60% of the plan's, at least one", arguments: [(1, 1), (2, 1), (3, 2), (4, 2), (5, 3), (6, 4)])
    func deloadSets(plan: Int, deload: Int) {
        #expect(SP.deloadSets(plan) == deload)
    }

    @Test("a deload session changes nothing")
    func deloadSessionIgnored() {
        let t = template([row(bench, kg: 60)])
        let out = run(session("s1", day: 30, [(bench, [8, 8], 60)]), t, state, lastTrained: day(28))
        #expect(out.changes.isEmpty)
        #expect(out.state.processedSessionIds == ["s1"])
    }

    @Test("most lifts missing twice in a row starts a deload now and restarts the cycle")
    func stallDeload() {
        var t = template([row(bench, kg: 80), row(squat, kg: 100), row(curl, reps: 10, kg: 20)])
        var s = SP.State()
        var last: SP.Outcome?
        for i in 0..<2 {
            let out = run(session("m\(i)", day: 2 + i * 2,
                                  [(bench, [8, 6, 6], 80), (squat, [8, 6, 6], 100), (curl, [10, 10, 10], 20)]),
                          t, s, lastTrained: i == 0 ? nil : day(2))
            t = out.template; s = out.state; last = out
        }
        #expect(last?.startedDeload == true)
        #expect(s.cycleStart == day(11, 0))
        #expect(s.rows["row-bench"]?.missStreak == 0)
        let during = SP.deload(at: day(6), state: s, lastTrainedBefore: day(4), calendar: calendar)
        #expect(during?.reason == .stalled)
        #expect(during?.until == day(11, 0))
        #expect(SP.deload(at: day(11), state: s, lastTrainedBefore: day(9), calendar: calendar) == nil)
    }

    @Test("one stalled lift out of three is no deload")
    func minorityStall() {
        var t = template([row(bench, kg: 80), row(squat, kg: 100), row(curl, reps: 10, kg: 20)])
        var s = SP.State()
        var last: SP.Outcome?
        for i in 0..<2 {
            let sq = t.exercises[1].defaultWeight
            let cu = t.exercises[2].defaultWeight
            let cr = t.exercises[2].defaultReps ?? 10
            let out = run(session("m\(i)", day: 2 + i * 2,
                                  [(bench, [8, 6, 6], 80), (squat, [8, 8, 8], sq), (curl, [cr, cr, cr], cu)]),
                          t, s, lastTrained: i == 0 ? nil : day(2))
            t = out.template; s = out.state; last = out
        }
        #expect(last?.startedDeload == false)
        #expect(s.stallDeloadStart == nil)
    }
}

@Suite("Smart progression — notes and history (W-7)")
struct SmartProgressionHistoryTests {
    @Test("the next session's note shows the latest adjusted session's changes, not its own")
    func latestChanges() {
        let t = template([row(bench, kg: 60), row(squat, kg: 80)])
        let first = run(session("s1", day: 2, [(bench, [8, 8, 8], 60), (squat, [8, 8, 8], 80)]), t)
        let second = run(session("s2", day: 4, [(bench, [8, 8, 8], 62.5)]), first.template, first.state)
        #expect(second.state.latestChanges(templateId: "t").map(\.sessionId) == ["s2"])
        #expect(Set(second.state.latestChanges(templateId: "t", excludingSessionId: "s2").map(\.exerciseId)) == ["bench", "squat"])
        #expect(second.state.history(templateId: "t").map(\.sessionId) == ["s2", "s1", "s1"])
        #expect(second.state.history(templateId: "other").isEmpty)
        #expect(second.state.latestChanges(templateId: "other").isEmpty)
    }

    @Test("a change knows its deltas")
    func deltas() {
        let c = SP.Change(templateId: "t", rowId: "r", exerciseId: "e", sessionId: "s", date: day(1),
                          from: .init(sets: 3, reps: 8, weight: 60), to: .init(sets: 3, reps: 9, weight: 62.5),
                          reason: .hitAllReps)
        #expect(c.weightDelta == 2.5)
        #expect(c.repsDelta == 1)
        #expect(c.id == "s#r")
    }

    @Test("state survives a JSON round trip")
    func codable() throws {
        let out = run(session("s1", day: 2, [(bench, [8, 8, 8], 60)]), template([row(bench, kg: 60)]))
        let data = try JSONEncoder().encode(out.state)
        #expect(try JSONDecoder().decode(SP.State.self, from: data) == out.state)
    }

    @Test("lower body is told apart by load class, pattern, then muscle")
    func lowerBody() {
        #expect(SP.isLowerBody(squat))
        #expect(!SP.isLowerBody(bench))
        #expect(SP.isLowerBody(Fixture.exercise(movementPattern: .hinge)))
        #expect(SP.isLowerBody(Fixture.exercise(primaryMuscle: "calves", movementPattern: .isolation)))
        #expect(!SP.isLowerBody(curl))
    }

    @Test("the harder variation is a loaded exercise of the same pattern that fits the profile")
    func harderVariationPick() {
        let pick = SP.harderVariation(for: pushUp, in: all, profile: nil)
        #expect(pick?.id == "bench")
        #expect(SP.harderVariation(for: bandRow, in: all, profile: nil) == nil)
    }
}
