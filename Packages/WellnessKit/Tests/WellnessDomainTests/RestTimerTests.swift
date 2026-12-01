import Testing
import Foundation
import WellnessModels
@testable import WellnessDomain

@Suite("RestTimer (WO-3)")
struct RestTimerTests {
    private let now = sundayMorning

    @Test func restTimerCountsDownFromAnEndDate() {
        let t = RestTimer(startingAt: now, seconds: 90)
        #expect(t.remainingSeconds(at: now) == 90)
        #expect(t.remainingSeconds(at: now.addingTimeInterval(30)) == 60)
        #expect(t.remainingSeconds(at: now.addingTimeInterval(30.4)) == 60) // rounds up
        #expect(!t.isFinished(at: now.addingTimeInterval(89)))
        #expect(t.isFinished(at: now.addingTimeInterval(90)))
        #expect(t.remainingSeconds(at: now.addingTimeInterval(500)) == 0)
    }

    @Test func restTimerSurvivesBeingAwayForAWhile() {
        // The old tick counter froze on tab switches/backgrounding; an end date can't.
        let t = RestTimer(startingAt: now, seconds: 120)
        let later = now.addingTimeInterval(45 * 60)
        #expect(t.isFinished(at: later))
        let mid = RestTimer(startingAt: now, seconds: 120)
        #expect(mid.remainingSeconds(at: now.addingTimeInterval(100)) == 20)
    }

    @Test func restTimerAdjustKeepsElapsedAndNeverGoesNegative() {
        var t = RestTimer(startingAt: now, seconds: 60)
        let at = now.addingTimeInterval(20)
        t.adjust(by: 15, at: at)
        #expect(t.remainingSeconds(at: at) == 55)
        #expect(t.totalSeconds == 75)
        #expect(abs(t.progress(at: at) - 20.0 / 75.0) < 0.001)
        t.adjust(by: -15, at: at)
        #expect(t.remainingSeconds(at: at) == 40)
        t.adjust(by: -600, at: at)
        #expect(t.remainingSeconds(at: at) == 0)
        #expect(t.isFinished(at: at))
    }

    @Test func restTimerProgressIsBounded() {
        let t = RestTimer(startingAt: now, seconds: 60)
        #expect(t.progress(at: now) == 0)
        #expect(t.progress(at: now.addingTimeInterval(1000)) == 1)
        #expect(RestTimer(startingAt: now, seconds: 0).progress(at: now) == 1)
    }
}
