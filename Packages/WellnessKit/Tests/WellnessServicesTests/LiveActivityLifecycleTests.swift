import Testing
import Foundation
import WellnessTestSupport
@testable import WellnessServices

private let now = at(2026, 9, 30, 12, 0)
private let minute: TimeInterval = 60

@Suite("Live Activity lifecycle — update, end, start")
struct LiveActivityLifecycleTests {
    private let fast = now - 10 * 3600
    private func a(_ id: String, _ key: Date, _ phase: LiveActivityLifecycle.Phase = .live) -> LiveActivityLifecycle.Existing {
        .init(id: id, key: key, phase: phase)
    }

    @Test("nothing to show ends every activity, ended ones too (cleared from the Lock Screen)")
    func endAll() {
        let plan = LiveActivityLifecycle.plan(existing: [a("1", fast), a("2", now, .stale), a("3", now, .ended)], want: nil)
        #expect(plan == .init(end: ["1", "2", "3"]))
        #expect(LiveActivityLifecycle.plan(existing: [], want: nil) == .init())
    }

    @Test("the live activity for this fast is updated in place; none starts")
    func update() {
        #expect(LiveActivityLifecycle.plan(existing: [a("1", fast)], want: fast) == .init(update: "1"))
        #expect(LiveActivityLifecycle.plan(existing: [a("1", fast, .stale)], want: fast) == .init(update: "1"))
    }

    @Test("first launch of a fast starts one")
    func start() {
        #expect(LiveActivityLifecycle.plan(existing: [], want: fast) == .init(request: true))
    }

    @Test("a leftover from an earlier session or fast ends; the right one starts")
    func leftover() {
        let plan = LiveActivityLifecycle.plan(existing: [a("old", fast - 86_400)], want: fast)
        #expect(plan == .init(end: ["old"], request: true))
    }

    @Test("duplicates (two starts racing) keep one")
    func duplicates() {
        let plan = LiveActivityLifecycle.plan(existing: [a("1", fast), a("2", fast)], want: fast)
        #expect(plan == .init(update: "1", end: ["2"]))
    }

    @Test("ended by the system (8-hour cap, reboot) while the fast still runs: cleared and started again")
    func systemEnded() {
        let plan = LiveActivityLifecycle.plan(existing: [a("capped", fast, .ended)], want: fast)
        #expect(plan == .init(end: ["capped"], request: true))
        // An ended one next to a live one for the same fast: keep the live one.
        let both = LiveActivityLifecycle.plan(existing: [a("capped", fast, .ended), a("live", fast)], want: fast)
        #expect(both == .init(update: "live", end: ["capped"]))
    }

    @Test("a plan never both updates and starts, and never ends what it updates",
          arguments: [LiveActivityLifecycle.Phase.live, .stale, .ended])
    func consistent(_ phase: LiveActivityLifecycle.Phase) {
        for want in [nil, fast, now] as [Date?] {
            let plan = LiveActivityLifecycle.plan(existing: [a("1", fast, phase), a("2", now), a("3", fast)], want: want)
            #expect(!(plan.request && plan.update != nil))
            if let id = plan.update { #expect(!plan.end.contains(id)) }
            #expect(plan.end.count + (plan.update == nil ? 0 : 1) == 3)
        }
    }

    @Test("stale moments: rest end, an idle hour between sets, the fast's goal")
    func staleDates() {
        #expect(LiveActivityLifecycle.workoutStaleDate(restEnd: now + 90, now: now) == now + 90)
        #expect(LiveActivityLifecycle.workoutStaleDate(restEnd: nil, now: now) == now + 3600)
        #expect(LiveActivityLifecycle.workoutStaleDate(restEnd: now - 5, now: now) == now + 3600)
        #expect(LiveActivityLifecycle.fastStaleDate(targetEnd: now + 6 * 3600) == now + 6 * 3600)
    }
}

@Suite("Live Activity content phases")
struct LiveActivityPhaseTests {
    @Test("rest: counting down, over at its end or when stale; never an inverted timer range")
    func rest() {
        #expect(WorkoutActivityPhase.phase(restEnd: now + 90, isStale: false, now: now) == .resting(now...(now + 90)))
        #expect(WorkoutActivityPhase.phase(restEnd: now, isStale: false, now: now) == .restOver)
        #expect(WorkoutActivityPhase.phase(restEnd: now - minute, isStale: false, now: now) == .restOver)
        #expect(WorkoutActivityPhase.phase(restEnd: now + 90, isStale: true, now: now) == .restOver)
        for offset in stride(from: -120.0, through: 120, by: 7) {
            if case .resting(let range) = WorkoutActivityPhase.phase(restEnd: now + offset, isStale: false, now: now) {
                #expect(range.lowerBound < range.upperBound)
            }
        }
    }

    @Test("between sets: working, idle once stale (killed app, forgotten session)")
    func working() {
        #expect(WorkoutActivityPhase.phase(restEnd: nil, isStale: false, now: now) == .working)
        #expect(WorkoutActivityPhase.phase(restEnd: nil, isStale: true, now: now) == .idle)
    }

    @Test("fast: to the goal, then goal reached (stale or past it); the ring is never empty")
    func fast() {
        #expect(FastActivityPhase.phase(targetEnd: now + minute, isStale: false, now: now) == .toGoal)
        #expect(FastActivityPhase.phase(targetEnd: now, isStale: false, now: now) == .goalReached)
        #expect(FastActivityPhase.phase(targetEnd: now + 3600, isStale: true, now: now) == .goalReached)
        #expect(FastActivityPhase.ring(start: now, targetEnd: now + 3600) == now...(now + 3600))
        #expect(FastActivityPhase.ring(start: now, targetEnd: now) == now...(now + minute))
        #expect(FastActivityPhase.ring(start: now, targetEnd: now - 3600) == now...(now + minute))
    }

    @Test("the fast's stale moment is its goal: the redraw lands exactly on 'Goal reached'")
    func fastRedraw() {
        let goal = now + 16 * 3600
        let stale = LiveActivityLifecycle.fastStaleDate(targetEnd: goal)
        #expect(FastActivityPhase.phase(targetEnd: goal, isStale: true, now: stale) == .goalReached)
        #expect(FastActivityPhase.phase(targetEnd: goal, isStale: false, now: stale - 1) == .toGoal)
    }
}
