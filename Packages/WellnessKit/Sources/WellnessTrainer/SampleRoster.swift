import Foundation

/// Sample clients for judging the roster UI before accounts exist.
///
/// Deliberately covers all four verdicts, including the one that matters most —
/// a client with high adherence whose body isn't responding, where the roster
/// must blame the plan rather than the person.
///
/// This is fixture data and the UI labels it as such. It disappears the moment
/// real linking lands; nothing here should ever be mistaken for a real client.
public enum SampleRoster {

    public static let isSampleData = true

    public static func clients() -> [RosterEntry] {
        [
            // Vanished — overrides everything else.
            RosterEntry(
                traineeId: "sample-1", displayName: "Yossi K.",
                adherence: Adherence(assigned: 12, completed: 4, daysSinceLastLog: 9),
                response: GoalResponse(delta: 0.4, desiredDirection: -1, noiseThreshold: 0.5),
                weeksCoached: 6
            ),
            // Doing the work; the body is not responding. The plan is wrong.
            RosterEntry(
                traineeId: "sample-2", displayName: "Maya L.",
                adherence: Adherence(assigned: 32, completed: 29, daysSinceLastLog: 1),
                response: GoalResponse(delta: 0.2, desiredDirection: -1, noiseThreshold: 0.5),
                weeksCoached: 8
            ),
            // Not doing the work.
            RosterEntry(
                traineeId: "sample-3", displayName: "Ron A.",
                adherence: Adherence(assigned: 18, completed: 4, daysSinceLastLog: 2),
                response: GoalResponse(delta: -0.1, desiredDirection: -1, noiseThreshold: 0.5),
                weeksCoached: 4
            ),
            RosterEntry(
                traineeId: "sample-4", displayName: "Dana S.",
                adherence: Adherence(assigned: 16, completed: 16, daysSinceLastLog: 0),
                response: GoalResponse(delta: -2.4, desiredDirection: -1, noiseThreshold: 0.5),
                weeksCoached: 12
            ),
            RosterEntry(
                traineeId: "sample-5", displayName: "Amit B.",
                adherence: Adherence(assigned: 12, completed: 11, daysSinceLastLog: 0),
                response: GoalResponse(delta: -1.8, desiredDirection: -1, noiseThreshold: 0.5),
                weeksCoached: 5
            ),
        ]
    }

    /// Triage-ordered, which is how the roster actually presents them.
    public static func triaged() -> [RosterEntry] {
        RosterAnalytics.triageOrder(clients())
    }

    // MARK: - Per-client history

    private static func day(_ ago: Int) -> Date {
        Calendar(identifier: .gregorian)
            .date(byAdding: .day, value: -ago, to: Date())!
    }

    private static func ahead(_ days: Int) -> Date {
        Calendar(identifier: .gregorian)
            .date(byAdding: .day, value: days, to: Date())!
    }

    /// Recent history for a sample client, covering every status so the detail
    /// screen can be judged properly — including off-plan work, which a plain
    /// adherence figure hides entirely.
    public static func activity(for traineeId: String) -> ClientActivity {
        switch traineeId {
        case "sample-1":   // Yossi — vanished nine days ago
            return ClientActivity(items: [
                .init(id: "y1", date: day(2), kind: .workout, title: "Upper Body A", status: .missed),
                .init(id: "y2", date: day(4), kind: .workout, title: "Lower Body A", status: .missed),
                .init(id: "y3", date: day(5), kind: .meal, title: "Breakfast", status: .missed),
                .init(id: "y4", date: day(6), kind: .workout, title: "Upper Body B", status: .missed),
                .init(id: "y5", date: day(9), kind: .workout, title: "Full Body", status: .completed,
                      detail: "5 exercises · 42 min"),
                .init(id: "y6", date: day(9), kind: .sleep, title: "Sleep", status: .completed,
                      detail: "6h 40m"),
                .init(id: "y7", date: ahead(1), kind: .workout, title: "Upper Body A", status: .upcoming),
                .init(id: "y8", date: ahead(3), kind: .workout, title: "Lower Body A", status: .upcoming),
            ])

        case "sample-2":   // Maya — doing the work, body not responding
            return ClientActivity(items: [
                .init(id: "m1", date: day(0), kind: .workout, title: "Push Day", status: .completed,
                      detail: "6 exercises · 51 min"),
                .init(id: "m2", date: day(0), kind: .meal, title: "Breakfast", status: .completed,
                      detail: "480 kcal · 38g protein"),
                .init(id: "m3", date: day(0), kind: .meal, title: "Late-night snack", status: .offPlan,
                      detail: "620 kcal · added by Maya"),
                .init(id: "m4", date: day(1), kind: .workout, title: "Pull Day", status: .completed,
                      detail: "6 exercises · 47 min"),
                .init(id: "m5", date: day(1), kind: .meal, title: "Dinner", status: .completed,
                      detail: "710 kcal · 45g protein"),
                .init(id: "m6", date: day(2), kind: .meal, title: "Takeaway", status: .offPlan,
                      detail: "1,150 kcal · added by Maya"),
                .init(id: "m7", date: day(3), kind: .workout, title: "Leg Day", status: .completed,
                      detail: "5 exercises · 55 min"),
                .init(id: "m8", date: day(4), kind: .meal, title: "Lunch", status: .missed),
                .init(id: "m9", date: day(5), kind: .bodyWeight, title: "Weigh-in", status: .completed,
                      detail: "68.4 kg"),
                .init(id: "m10", date: ahead(1), kind: .workout, title: "Push Day", status: .upcoming),
                .init(id: "m11", date: ahead(2), kind: .workout, title: "Pull Day", status: .upcoming),
            ])

        case "sample-3":   // Ron — not following
            return ClientActivity(items: [
                .init(id: "r1", date: day(1), kind: .workout, title: "Full Body A", status: .missed),
                .init(id: "r2", date: day(2), kind: .meal, title: "Breakfast", status: .missed),
                .init(id: "r3", date: day(2), kind: .workout, title: "Full Body B", status: .missed),
                .init(id: "r4", date: day(3), kind: .meal, title: "Lunch", status: .missed),
                .init(id: "r5", date: day(2), kind: .workout, title: "Football with friends",
                      status: .offPlan, detail: "90 min · added by Ron"),
                .init(id: "r6", date: day(4), kind: .workout, title: "Full Body A", status: .completed,
                      detail: "4 exercises · 31 min"),
                .init(id: "r7", date: ahead(1), kind: .workout, title: "Full Body A", status: .upcoming),
            ])

        default:           // Dana, Amit — on track
            return ClientActivity(items: [
                .init(id: "d1", date: day(0), kind: .workout, title: "Upper Body", status: .completed,
                      detail: "6 exercises · 48 min"),
                .init(id: "d2", date: day(1), kind: .workout, title: "Lower Body", status: .completed,
                      detail: "5 exercises · 52 min"),
                .init(id: "d3", date: day(1), kind: .meal, title: "Dinner", status: .completed,
                      detail: "690 kcal · 44g protein"),
                .init(id: "d4", date: day(2), kind: .bodyWeight, title: "Weigh-in", status: .completed,
                      detail: "74.1 kg"),
                .init(id: "d5", date: day(3), kind: .workout, title: "Mobility", status: .offPlan,
                      detail: "20 min · added themselves"),
                .init(id: "d6", date: ahead(1), kind: .workout, title: "Upper Body", status: .upcoming),
                .init(id: "d7", date: ahead(2), kind: .workout, title: "Lower Body", status: .upcoming),
            ])
        }
    }
}
