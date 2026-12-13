import Testing
import Foundation
import WellnessDomain
import WellnessModels
import WellnessTestSupport
@testable import WellnessUI

@Suite("Smart progression copy (W-7)")
struct SmartProgressionCopyTests {
    private func change(_ reason: SmartProgression.Reason, from: SmartProgression.Prescription,
                        to: SmartProgression.Prescription, handSet: Bool = false) -> SmartProgression.Change {
        .init(templateId: "t", rowId: "r", exerciseId: "e", sessionId: "s", date: at(2026, 3, 9),
              from: from, to: to, reason: reason, overridesHandSet: handSet)
    }

    @Test("every reason names the exercise and has a reason text")
    func everyReason() {
        for reason in SmartProgression.Reason.allCases {
            let line = SmartProgressionText.line(
                change(reason, from: .init(sets: 3, reps: 8, weight: 60), to: .init(sets: 3, reps: 9, weight: 62.5)),
                exerciseName: "Bench", unit: "kg", suggestedName: reason == .harderVariation ? "Dips" : nil)
            #expect(line.contains("Bench"))
            if reason == .harderVariation {
                #expect(line.contains("Dips"))
            } else {
                #expect(!SmartProgressionText.reason(reason).isEmpty)
            }
        }
    }

    @Test("a weight change shows weights; a reps change shows reps; a hand-set value says so")
    func values() {
        let weight = SmartProgressionText.line(
            change(.hitAllReps, from: .init(sets: 3, reps: 8, weight: 60), to: .init(sets: 3, reps: 8, weight: 62.5),
                   handSet: true),
            exerciseName: "Bench", unit: "kg", suggestedName: nil)
        #expect(weight.contains("62.5") || weight.contains("62,5"))
        #expect(weight.hasSuffix(String(localized: "progressionWasYourValue", bundle: .module)))
        let reps = SmartProgressionText.line(
            change(.repsUp, from: .init(sets: 3, reps: 12, weight: nil), to: .init(sets: 3, reps: 13, weight: nil)),
            exerciseName: "Push-up", unit: "bodyweight", suggestedName: nil)
        #expect(reps.contains("13"))
        let band = SmartProgressionText.line(
            change(.harderVariation, from: .init(sets: 3, reps: 20, weight: nil), to: .init(sets: 3, reps: 20, weight: nil)),
            exerciseName: "Band row", unit: "band", suggestedName: nil)
        #expect(band == String(format: String(localized: "progressionHarderBand", bundle: .module), "Band row", 20))
    }
}
