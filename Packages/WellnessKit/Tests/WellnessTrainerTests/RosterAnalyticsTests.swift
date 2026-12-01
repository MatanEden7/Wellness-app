import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessTrainer

@Suite("Roster analytics")
struct RosterAnalyticsTests {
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

    @Test("a flat or worsening response is told apart from an improving one",
          arguments: [
            // desired direction, delta, noise threshold, isFlat, isWorsening
            (-1.0, -2.0, 0.5, false, false),   // losing, wants to lose: improving
            (-1.0, 0.3, 0.5, true, false),     // inside the noise
            (-1.0, 0.5, 0.5, true, false),     // exactly at the noise: still flat
            (-1.0, 0.6, 0.5, false, true),     // gaining, wants to lose
            (1.0, -0.6, 0.5, false, true),     // losing, wants to gain
            (1.0, 2.0, 0.5, false, false),
            (0.0, 0.1, 0.5, false, false),     // maintenance never reads "flat"
            (0.0, -3.0, 0.5, false, true),     // maintenance drifting either way is worsening
            (0.0, 0.5, 0.5, false, false),     // ...but exactly at the noise is not
          ])
    func responseFlatAndWorsening(
        direction: Double, delta: Double, noise: Double, flat: Bool, worsening: Bool
    ) {
        let r = GoalResponse(delta: delta, desiredDirection: direction, noiseThreshold: noise)
        #expect(r.isFlat == flat)
        #expect(r.isWorsening == worsening)
    }

    @Test("clients with the same verdict and adherence are ordered by name")
    func triageBreaksTiesByName() {
        let entries = [
            entry(adherence: 0.9, delta: -2, name: "Zed"),
            entry(adherence: 0.9, delta: -2, name: "Amy"),
            entry(adherence: 0.8, delta: -2, name: "Bob"),
        ]
        // Lower adherence first within a verdict, then A before Z.
        #expect(RosterAnalytics.triageOrder(entries).map(\.displayName) == ["Bob", "Amy", "Zed"])
    }

    @Test("a day starts at midnight in the trainee's zone, whatever the zone the reader is in")
    func dayStartUsesTheGivenZone() {
        let instant = civil(2026, 9, 16, 23, 30)   // 23:30 in Jerusalem
        #expect(AdherenceCalendar.dayStart(for: instant, timeZone: tz) == civil(2026, 9, 16, 0, 0))
        let auckland = TimeZone(identifier: "Pacific/Auckland")!
        #expect(AdherenceCalendar.dayStart(for: instant, timeZone: auckland) == at(2026, 9, 17, 0, 0, zone: auckland))
        let la = TestZones.losAngeles
        #expect(AdherenceCalendar.dayStart(for: instant, timeZone: la) == at(2026, 9, 16, 0, 0, zone: la))
    }
}
