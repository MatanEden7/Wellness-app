import Foundation
import Testing
import WellnessDomain
import WellnessModels
import WellnessTestSupport

@Suite("Intermittent fasting — presets, session math, summary")
struct FastingTests {
    private let cal = Calendar.wellnessGregorian

    private func fast(
        _ start: Date, hours: Int = 16, endedAfter minutes: Int? = nil, preset: FastingPreset = .sixteenEight
    ) -> FastingSession {
        FastingSession(
            startedAt: start, targetMinutes: hours * 60, preset: preset,
            endedAt: minutes.map { start.addingTimeInterval(TimeInterval($0 * 60)) }, updatedAt: start)
    }

    @Test("presets are 16, 18 and 20 hours; custom is clamped to 12–24")
    func presets() {
        #expect(FastingPreset.sixteenEight.targetMinutes() == 960)
        #expect(FastingPreset.eighteenSix.targetMinutes() == 1080)
        #expect(FastingPreset.twentyFour.targetMinutes() == 1200)
        #expect(FastingPreset.custom.targetMinutes(customHours: 14) == 840)
        #expect(FastingPreset.custom.targetMinutes(customHours: 3) == 720)
        #expect(FastingPreset.custom.targetMinutes(customHours: 72) == 1440)
        #expect(FastingPreset.sixteenEight.targetMinutes(customHours: 72) == 960, "a fixed preset ignores custom hours")
        #expect(FastingPreset.allCases.map(\.rawValue) == ["16:8", "18:6", "20:4", "custom"])
    }

    @Test("a running fast: elapsed, remaining, progress and target end")
    func runningMath() {
        let start = at(2026, 3, 10, 20)
        let s = fast(start)
        let now = start.addingTimeInterval(4 * 3600)
        #expect(s.isActive)
        #expect(s.targetEnd == at(2026, 3, 11, 12))
        #expect(s.elapsed(at: now) == 4 * 3600)
        #expect(s.remaining(at: now) == 12 * 3600)
        #expect(s.progress(at: now) == 0.25)
        #expect(!s.reachedTarget(at: now))
        let late = start.addingTimeInterval(17 * 3600)
        #expect(s.progress(at: late) == 1, "progress is capped")
        #expect(s.remaining(at: late) == 0)
        #expect(s.reachedTarget(at: late))
        #expect(s.elapsed(at: start.addingTimeInterval(-60)) == 0, "never negative")
    }

    @Test("an ended fast stops counting at its end")
    func endedFast() {
        let start = at(2026, 3, 10, 20)
        let s = fast(start, endedAfter: 10 * 60)
        let muchLater = at(2026, 3, 20)
        #expect(!s.isActive)
        #expect(s.elapsed(at: muchLater) == 10 * 3600)
        #expect(!s.reachedTarget(at: muchLater))
    }

    @Test("summary counts finished fasts only: completed, average, longest")
    func summaryNumbers() {
        let now = at(2026, 3, 12, 12)
        let sessions = [
            fast(at(2026, 3, 9, 20), endedAfter: 16 * 60),        // reached
            fast(at(2026, 3, 10, 20), endedAfter: 12 * 60),       // short
            fast(at(2026, 3, 11, 20), hours: 18, endedAfter: 20 * 60), // reached, longest
            fast(at(2026, 3, 12, 8)),                             // running: not counted
        ]
        let s = FastingSummary.build(sessions, now: now, calendar: cal)
        #expect(s.finished == 3)
        #expect(s.completed == 2)
        #expect(s.averageHours == 16)
        #expect(s.longestHours == 20)
        #expect(FastingSummary.build([], now: now, calendar: cal) == .empty)
        #expect(FastingSummary.build([fast(at(2026, 3, 12, 8))], now: now, calendar: cal) == .empty)
    }

    @Test("the streak counts days in a row with a completed fast, through yesterday")
    func streak() {
        // Completed fasts ending on 9, 10 and 11 March; one short fast ending on 8 March.
        let sessions = [
            fast(at(2026, 3, 7, 20), endedAfter: 10 * 60),
            fast(at(2026, 3, 8, 20), endedAfter: 16 * 60),
            fast(at(2026, 3, 9, 20), endedAfter: 16 * 60),
            fast(at(2026, 3, 10, 18), endedAfter: 17 * 60),
        ]
        // On the 11th the last one ended today: 3 days.
        #expect(FastingSummary.build(sessions, now: at(2026, 3, 11, 18), calendar: cal).streakDays == 3)
        // On the 12th nothing yet today: the streak still holds through yesterday.
        #expect(FastingSummary.build(sessions, now: at(2026, 3, 12, 9), calendar: cal).streakDays == 3)
        // On the 13th it has lapsed.
        #expect(FastingSummary.build(sessions, now: at(2026, 3, 13, 9), calendar: cal).streakDays == 0)
    }

    @Test("history is finished fasts, newest first")
    func historyOrder() {
        let a = fast(at(2026, 3, 8, 20), endedAfter: 60)
        let b = fast(at(2026, 3, 9, 20), endedAfter: 60)
        let running = fast(at(2026, 3, 10, 20))
        #expect(FastingHistory.finished([a, running, b]) == [b, a])
    }
}
