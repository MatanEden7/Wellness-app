import Testing
import Foundation
import WellnessModels
@testable import WellnessDomain

@Suite("WorkoutHistory")
struct WorkoutHistoryTests {
    private let now = sundayMorning
    private var utc: Calendar { utcCalendar }

    private func session(_ id: String, at start: Date, minutes: Double?, sets: [(String, Int, Double?)]) -> WorkoutSession {
        WorkoutSession(
            id: id, startedAt: start,
            endedAt: minutes.map { start.addingTimeInterval($0 * 60) },
            sets: sets.enumerated().map { i, s in
                SetEntry(id: "\(id)-\(i)", sessionId: id, exerciseId: s.0, orderIndex: i, reps: s.1, weight: s.2)
            }
        )
    }

    @Test func weekIntervalIsSundayFirstRegardlessOfLocale() {
        var mondayFirst = utc
        mondayFirst.firstWeekday = 2
        // now is a Sunday: the week starts today, not six days ago.
        let w = WorkoutHistory.weekInterval(containing: now, calendar: mondayFirst)
        #expect(w.start == utc.startOfDay(for: now))
        #expect(w.end == utc.date(byAdding: .day, value: 7, to: w.start))
        let wed = utc.date(byAdding: .day, value: 3, to: now)!
        #expect(WorkoutHistory.weekInterval(containing: wed, calendar: mondayFirst).start == w.start)
        let sat = utc.date(byAdding: .day, value: 6, to: now)!
        #expect(WorkoutHistory.weekInterval(containing: sat, calendar: mondayFirst).start == w.start)
        let nextSun = utc.date(byAdding: .day, value: 7, to: now)!
        #expect(WorkoutHistory.weekInterval(containing: nextSun, calendar: mondayFirst).start == w.end)
    }

    @Test func summaryCountsSessionsSetsVolumeAndTimeHalfOpen() {
        let day = WorkoutHistory.dayInterval(containing: now, calendar: utc)
        let inside = session("a", at: now, minutes: 45, sets: [("1", 10, 50), ("1", 8, 55), ("2", 12, nil)])
        let atEnd = session("b", at: day.end, minutes: 30, sets: [("1", 5, 100)])
        let before = session("c", at: day.start.addingTimeInterval(-1), minutes: 30, sets: [("1", 5, 100)])
        let s = WorkoutHistory.summarize([inside, atEnd, before], in: day)
        #expect(s.sessionCount == 1)
        #expect(s.totalSets == 3)
        #expect(s.totalVolumeKg == 10 * 50 + 8 * 55)
        #expect(s.totalSeconds == 45 * 60)
        #expect(WorkoutHistory.summarize([], in: day) == .empty)
    }

    @Test func unfinishedSessionsAreExcludedFromProgress() {
        let done = session("a", at: now, minutes: 40, sets: [("1", 5, 100)])
        let open = session("b", at: now, minutes: nil, sets: [("1", 5, 200)])
        let summaries = WorkoutHistory.exerciseSummaries(from: [done, open])
        #expect(summaries.count == 1)
        #expect(summaries[0].bestSetWeightKg == 100)
    }
}
