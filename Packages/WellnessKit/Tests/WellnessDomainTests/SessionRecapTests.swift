import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessDomain

@Suite("Session recap")
struct SessionRecapTests {
    private func set(_ i: Int, _ ex: String, reps: Int, kg: Double?, session: String = "now") -> SetEntry {
        Fixture.setEntry(id: "\(session)\(ex)\(i)", sessionId: session, exerciseId: ex, orderIndex: i, reps: reps, weight: kg)
    }

    @Test("volume counts weighted sets only; total sets counts all")
    func volume() {
        let s = Fixture.session(id: "now", startedAt: at(2026, 5, 2, 18), endedAt: at(2026, 5, 2, 19), sets: [
            set(0, "squat", reps: 5, kg: 100), set(1, "squat", reps: 5, kg: 100), set(2, "pushup", reps: 20, kg: nil),
        ])
        let recap = SessionRecap.of(s, history: [s])
        #expect(recap.totalSets == 3)
        #expect(recap.volumeKg == 1000)
    }

    @Test("a record beats every earlier finished session; a first time is not a record")
    func records() {
        let old = Fixture.session(id: "old", startedAt: at(2026, 5, 1, 18), endedAt: at(2026, 5, 1, 19), sets: [
            set(0, "squat", reps: 5, kg: 100, session: "old"), set(1, "bench", reps: 8, kg: 60, session: "old"),
        ])
        let unfinished = Fixture.session(id: "open", startedAt: at(2026, 5, 1, 20), sets: [
            set(0, "bench", reps: 8, kg: 200, session: "open"),
        ])
        let later = Fixture.session(id: "later", startedAt: at(2026, 5, 3, 18), endedAt: at(2026, 5, 3, 19), sets: [
            set(0, "squat", reps: 5, kg: 200, session: "later"),
        ])
        let now = Fixture.session(id: "now", startedAt: at(2026, 5, 2, 18), endedAt: at(2026, 5, 2, 19), sets: [
            set(0, "bench", reps: 8, kg: 62.5), set(1, "squat", reps: 5, kg: 100), set(2, "row", reps: 10, kg: 50),
        ])
        let recap = SessionRecap.of(now, history: [old, unfinished, later, now])
        // bench beats 60 (the unfinished 200 doesn't count); squat only ties; row is new; later doesn't count.
        #expect(recap.personalBests == ["bench"])
    }

    @Test("more reps at the same weight is a record")
    func repsRecord() {
        let old = Fixture.session(id: "old", startedAt: at(2026, 5, 1, 18), endedAt: at(2026, 5, 1, 19), sets: [
            set(0, "bench", reps: 8, kg: 60, session: "old"),
        ])
        let now = Fixture.session(id: "now", startedAt: at(2026, 5, 2, 18), endedAt: at(2026, 5, 2, 19), sets: [
            set(0, "bench", reps: 10, kg: 60),
        ])
        #expect(SessionRecap.of(now, history: [old]).personalBests == ["bench"])
    }
}
