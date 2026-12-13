#if canImport(AppKit) && canImport(Vision)
import Testing
import SwiftUI
import WellnessDomain
import WellnessServices
@testable import WellnessUI

/// Q5 end to end on the device's own text recognition: a drawn label goes through
/// `VisionLabelTextReader` and `NutritionLabelParser`. English, because every OS
/// version reads it (Hebrew recognition depends on the OS).
@MainActor
@Suite("Label photo reading (Vision)")
struct LabelReadingTests {
    private struct EnglishLabel: View {
        var body: some View {
            VStack(alignment: .leading, spacing: 10) {
                Text(verbatim: "Nutrition facts per 100 g").font(.system(size: 30, weight: .bold))
                Text(verbatim: "Energy 1569 kJ / 375 kcal")
                Text(verbatim: "Fat 17 g")
                Text(verbatim: "of which saturates 4.1 g")
                Text(verbatim: "Carbohydrate 46 g")
                Text(verbatim: "Protein 6.4 g")
            }
            .font(.system(size: 28))
            .padding(40)
            .background(Color.white)
            .foregroundStyle(Color.black)
        }
    }

    @Test("a drawn English label reads back as per-100 g values")
    func readsDrawnLabel() async throws {
        let renderer = ImageRenderer(content: EnglishLabel())
        renderer.scale = 2
        let image = try #require(renderer.cgImage)
        let lines = try await VisionLabelTextReader().lines(in: image)
        let reading = NutritionLabelParser.parse(lines: lines)
        #expect(reading == NutritionLabelReading(kcal: 375, protein: 6.4, carbs: 46, fat: 17), "\(lines)")
    }

    #if DEBUG   // DebugLabel is DEBUG-only; `tools/test.sh release` builds this target with -c release
    @Test("the DEBUG sample label reads as the tour expects")
    func debugSample() async throws {
        let lines = try await DebugLabel.Reader().lines(in: try #require(DebugLabel.sampleImage()))
        #expect(NutritionLabelParser.parse(lines: lines)
                == NutritionLabelReading(kcal: 389, protein: 12.5, carbs: 66, fat: 8.2))
    }
    #endif
}
#endif
