import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessTrainer

@Suite("ClientActivity")
struct ClientActivityTests {
    @Test("staleness is not scoped to the window, and counts calendar days at any hour (TR-3)", arguments: dayClocks)
    func stalenessIgnoresTheWindow(_ clock: DayClock) {
        // Last log: mid-morning nine calendar days ago. At 08:00 that is 8 days and
        // 22 hours of elapsed time; at 23:30 it is 9 days and 13.5 hours. Calendar
        // days say 9 both times — 24h periods said 8 in the morning.
        let label = clock.label, now = clock.now
        let a = ClientActivity(items: [ranged(.completed, daysAgo: 9, id: "last", from: now)])
        #expect(a.adherence(in: .day, now: now, calendar: civilCal).daysSinceLastLog == 9,
                "at \(label)")
        #expect(a.daysSinceLastLog(now: now, timeZone: tz) == 9, "at \(label)")
    }

    @Test("staleness honours the caller's now, not the wall clock (TR-3)")
    func stalenessUsesThePassedNow() {
        let a = ClientActivity(items: [ranged(.completed, daysAgo: 0, id: "log", from: morning)])
        let later = civil(2026, 9, 20, 8, 0)
        #expect(a.daysSinceLastLog(now: morning, timeZone: tz) == 0)
        #expect(a.daysSinceLastLog(now: later, timeZone: tz) == 4)
    }

    @Test("weigh-ins are not adherence: they neither inflate nor count as assigned (§8)")
    func weighInsAreNotAdherence() {
        let a = ClientActivity(items: [
            ranged(.completed, daysAgo: 1, id: "w1", kind: .workout),
            ranged(.missed, daysAgo: 2, id: "w2", kind: .workout),
            ranged(.completed, daysAgo: 1, id: "bw1", kind: .bodyWeight),
            ranged(.completed, daysAgo: 3, id: "bw2", kind: .bodyWeight),
        ])
        #expect(a.adherence(now: morning, timeZone: tz).assigned == 2)
        #expect(a.adherence(now: morning, timeZone: tz).rate == 0.5)
        #expect(a.adherence(in: .week, now: morning, calendar: civilCal).rate == 0.5)
        // ...but a weigh-in is still a sign of life for staleness.
        #expect(a.daysSinceLastLog(now: morning, timeZone: tz) == 1)
    }

    @Test("adherence is split per kind over 7 and 28 days (§8)", arguments: dayClocks)
    func adherenceSplitsByKindAndWindow(_ clock: DayClock) {
        let label = clock.label, now = clock.now
        var items: [ClientActivityItem] = []
        // Workouts: 3 of 4 in the last 7 days; 2 more done 10 and 20 days ago.
        items += [(1, ActivityStatus.completed), (2, .completed), (3, .completed), (4, .missed),
                  (10, .completed), (20, .missed)]
            .map { ranged($0.1, daysAgo: $0.0, id: "w\($0.0)", kind: .workout, from: now) }
        // Meals: 1 of 2 this week only.
        items += [ranged(.completed, daysAgo: 0, id: "m0", kind: .meal, from: now),
                  ranged(.missed, daysAgo: 5, id: "m5", kind: .meal, from: now)]
        // Sleep: nothing assigned in 7 days, one miss 27 days ago, one 28 days ago (outside).
        items += [ranged(.missed, daysAgo: 27, id: "s27", kind: .sleep, from: now),
                  ranged(.missed, daysAgo: 28, id: "s28", kind: .sleep, from: now)]
        let split = Dictionary(uniqueKeysWithValues:
            ClientActivity(items: items).adherenceByKind(now: now, timeZone: tz).map { ($0.kind, $0) })

        #expect(split[.workout]?.sevenDay.assigned == 4, "at \(label)")
        #expect(split[.workout]?.sevenDay.completed == 3)
        #expect(split[.workout]?.twentyEightDay.assigned == 6)
        #expect(split[.workout]?.twentyEightDay.completed == 4)
        #expect(split[.meal]?.sevenDay.rate == 0.5)
        #expect(split[.sleep]?.sevenDay.assigned == 0)
        #expect(split[.sleep]?.twentyEightDay.assigned == 1, "day 28 ago is outside a 28-day window")
        #expect(split[.bodyWeight] == nil, "weigh-ins have no adherence row")
    }

    @Test("day counting uses the trainee's zone, not the reader's (§8, SYN-B)")
    func daysAreCountedInTheTraineesZone() {
        let la = TimeZone(identifier: "America/Los_Angeles")!
        let auckland = TimeZone(identifier: "Pacific/Auckland")!
        // 04:00 and 10:00 on Sep 4 in LA: the same day there, but Auckland has
        // crossed midnight between them (23:00 Sep 4 -> 05:00 Sep 5).
        var laCal = Calendar(identifier: .gregorian); laCal.timeZone = la
        let logged = laCal.date(from: DateComponents(year: 2026, month: 9, day: 4, hour: 4))!
        let now = laCal.date(from: DateComponents(year: 2026, month: 9, day: 4, hour: 10))!
        let a = ClientActivity(items: [
            ClientActivityItem(id: "x", date: logged, kind: .workout, title: "x", status: .completed)
        ])
        #expect(a.daysSinceLastLog(now: now, timeZone: la) == 0)
        #expect(a.daysSinceLastLog(now: now, timeZone: auckland) == 1)
    }
}
