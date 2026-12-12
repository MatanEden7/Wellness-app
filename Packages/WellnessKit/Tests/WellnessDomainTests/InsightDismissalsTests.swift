import Testing
import Foundation
import WellnessModels
@testable import WellnessDomain

@Suite("Insight dismissals — 7-day cooldown (I-5)")
struct InsightDismissalsTests {
    private let t0 = sundayMorning
    private let day: TimeInterval = 24 * 3600

    private func plateau(_ exercise: String) -> Insight {
        Insight(kind: .plateau, tone: .warning, subjectId: exercise, priority: 74)
    }

    @Test("a dismissed insight stays hidden for seven days, then comes back")
    func cooldown() {
        var d = InsightDismissals()
        d.dismiss(plateau("bench"), now: t0)
        #expect(d.isHidden(plateau("bench"), now: t0))
        #expect(d.isHidden(plateau("bench"), now: t0.addingTimeInterval(7 * day - 1)))
        #expect(!d.isHidden(plateau("bench"), now: t0.addingTimeInterval(7 * day)))
    }

    @Test("same kind with another subject, or another kind, is not hidden")
    func sameKindAndSubjectOnly() {
        var d = InsightDismissals()
        d.dismiss(plateau("bench"), now: t0)
        #expect(!d.isHidden(plateau("squat"), now: t0))
        #expect(!d.isHidden(Insight(kind: .personalBest, tone: .positive, subjectId: "bench"), now: t0))
    }

    @Test("dismissing again restarts the week")
    func redismissRestarts() {
        var d = InsightDismissals()
        d.dismiss(plateau("bench"), now: t0)
        d.dismiss(plateau("bench"), now: t0.addingTimeInterval(5 * day))
        #expect(d.isHidden(plateau("bench"), now: t0.addingTimeInterval(10 * day)))
    }

    @Test("prune forgets only expired dismissals")
    func prune() {
        var d = InsightDismissals()
        d.dismiss(plateau("bench"), now: t0)
        d.dismiss(plateau("squat"), now: t0.addingTimeInterval(3 * day))
        d.prune(now: t0.addingTimeInterval(8 * day))
        #expect(d.dismissedAt.keys.sorted() == [InsightDismissals.key(plateau("squat"))])
    }

    @Test("a dismissed insight leaves the top three and the next one moves up")
    func nextMovesUp() throws {
        let local = localCalendar
        func bench(_ id: String, _ daysAgo: Int, _ kg: Double) -> TrainingSession {
            let d = local.date(byAdding: .day, value: -daysAgo, to: local.startOfDay(for: t0))!
            return TrainingSession(id: id, startedAt: d.addingTimeInterval(36000), duration: 3600,
                                   sets: [TrainingSet(exerciseId: "bench", reps: 5, weightKg: kg)])
        }
        let sessions = [bench("a", 14, 100), bench("b", 7, 100), bench("c", 0, 100)]
        let view = snapshotView(AnalyticsSnapshot(sessions: sessions))
        let before = generateInsights(view, hiding: InsightDismissals(), now: t0)
        let found = try #require(before.first { $0.kind == .plateau })
        var d = InsightDismissals()
        d.dismiss(found, now: t0)
        #expect(!generateInsights(view, hiding: d, now: t0.addingTimeInterval(day)).contains { $0.kind == .plateau })
        #expect(generateInsights(view, hiding: d, now: t0.addingTimeInterval(8 * day)).contains { $0.kind == .plateau })
    }

    @Test("dismissals survive a JSON round trip")
    func codable() throws {
        var d = InsightDismissals()
        d.dismiss(plateau("bench"), now: t0)
        let back = try JSONDecoder().decode(InsightDismissals.self, from: JSONEncoder().encode(d))
        #expect(back == d)
    }
}
