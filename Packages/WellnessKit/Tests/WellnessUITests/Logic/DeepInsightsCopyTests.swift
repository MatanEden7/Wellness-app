import Testing
import Foundation
import WellnessModels
import WellnessDomain
import WellnessServices
@testable import WellnessUI

// I-7 copy and routing. Runs in the test process language; the Hebrew side is
// checked by the localization audits.

@Suite("Deep insights — copy and routing")
struct DeepInsightsCopyTests {
    private let samples: [Insight] = [
        Insight(kind: .sleepPerformance, tone: .neutral, values: ["hours": 7, "lift": 0.12]),
        Insight(kind: .proteinStrength, tone: .positive, subjectId: "met",
                values: ["share": 0.8, "change": 0.06, "weeks": 12]),
        Insight(kind: .proteinStrength, tone: .neutral, subjectId: "short",
                values: ["actual": 90, "goal": 150, "weeks": 12]),
        Insight(kind: .consistencyWeight, tone: .positive, values: ["days": 3, "rate": 0.4]),
        Insight(kind: .bestTrainingTime, tone: .neutral, subjectId: "evening", values: ["lift": 0.08]),
        Insight(kind: .bestTrainingDay, tone: .neutral, values: ["lift": 0.07, "weekday": 2]),
    ]

    @Test("every deep insight reads as a full sentence with its numbers filled in")
    func sentences() {
        for insight in samples {
            let text = insightText(insight, exerciseName: nil)
            #expect(!text.isEmpty)
            #expect(!text.contains("%@") && !text.contains("$@"), "unfilled: \(text)")
        }
        #expect(insightText(samples[0], exerciseName: nil).contains("12"))
        #expect(insightText(samples[2], exerciseName: nil).contains("90"))
    }

    @Test("the protein insight's two sides use different sentences")
    func proteinSides() {
        #expect(insightText(samples[1], exerciseName: nil) != insightText(samples[2], exerciseName: nil))
    }

    @Test("best day names the weekday; best time names the slot")
    func slotAndDay() {
        var calendar = Calendar.wellnessGregorian
        calendar.locale = Bundle.module.preferredLocalizations.first.map(Locale.init(identifier:)) ?? .current
        #expect(insightText(samples[5], exerciseName: nil).contains(calendar.weekdaySymbols[1]))
        #expect(insightText(samples[4], exerciseName: nil)
            .contains(String(localized: "trainingSlotEvening", bundle: .module)))
    }

    @Test("tapping a deep insight goes where it can be acted on")
    func destinations() {
        #expect(InsightDestination(.sleepPerformance) == .link(.sleep))
        #expect(InsightDestination(.proteinStrength) == .link(.meals))
        #expect(InsightDestination(.consistencyWeight) == .link(.workouts))
        #expect(InsightDestination(.bestTrainingTime) == .link(.workouts))
        #expect(InsightDestination(.bestTrainingDay) == .link(.workouts))
    }

    @Test("monthly highlights read as sentences with their numbers")
    func highlights() {
        let all: [MonthlyHighlight] = [.moreWorkouts(3), .records(2), .moreCompleteDays(5),
                                       .moreSleep(0.5), .weightTowardGoal(-1.5), .weightSteady]
        for h in all {
            let text = monthlyHighlightText(h)
            #expect(!text.isEmpty && !text.contains("%"), "\(h): \(text)")
        }
        #expect(monthlyHighlightText(.moreWorkouts(3)).contains("3"))
        // The amount toward the goal is shown without a minus sign.
        #expect(monthlyHighlightText(.weightTowardGoal(-1.5)).contains(1.5.formatted()))
        #expect(!monthlyHighlightText(.weightTowardGoal(-1.5)).contains("-"))
    }
}
