import Testing
import Foundation
@testable import WellnessServices

@Suite("Label rows (Q5)")
struct LabelRowsTests {
    @Test("pieces at one height join into a row; Hebrew rows read right to left")
    func hebrewRows() {
        let boxes = [
            RecognizedTextBox(text: "3.8", minX: 0.05, midY: 0.70, height: 0.04),
            RecognizedTextBox(text: "חלבונים (גרם)", minX: 0.60, midY: 0.70, height: 0.04),
            RecognizedTextBox(text: "12.5", minX: 0.35, midY: 0.71, height: 0.04),
            RecognizedTextBox(text: "אנרגיה (קלוריות)", minX: 0.55, midY: 0.80, height: 0.04),
            RecognizedTextBox(text: "389", minX: 0.35, midY: 0.80, height: 0.04),
        ]
        #expect(LabelRows.rows(boxes) == ["אנרגיה (קלוריות) 389", "חלבונים (גרם) 12.5 3.8"])
    }

    @Test("English rows read left to right; blank pieces are dropped")
    func englishRows() {
        let boxes = [
            RecognizedTextBox(text: "6.4 g", minX: 0.7, midY: 0.5, height: 0.05),
            RecognizedTextBox(text: "Protein", minX: 0.1, midY: 0.5, height: 0.05),
            RecognizedTextBox(text: " ", minX: 0.4, midY: 0.3, height: 0.05),
        ]
        #expect(LabelRows.rows(boxes) == ["Protein 6.4 g"])
    }
}
