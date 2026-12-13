import SwiftUI
import CoreGraphics
import WellnessServices

#if DEBUG
/// DEBUG-only label-photo hooks for the simulator (no camera) and the screenshot
/// tour (Q5).
///
/// `--fake-label`: "Photograph the nutrition label" skips the camera and uses
/// `sampleImage` (a drawn Israeli label), and the reader answers with that label's
/// text (`sampleLines`), so the result never depends on the simulator's OCR.
public enum DebugLabel {
    public static let argument = "--fake-label"

    public static var isOn: Bool { ProcessInfo.processInfo.arguments.contains(argument) }

    /// The sample label's rows, as `VisionLabelTextReader` reads a real one.
    public static let sampleLines = [
        "ערכים תזונתיים",
        "ל-100 גרם למנה (30 גרם)",
        "אנרגיה (קלוריות) 389 117",
        "חלבונים (גרם) 12.5 3.8",
        "פחמימות (גרם) 66 19.8",
        "מתוכן סוכרים (גרם) 21 6.3",
        "שומנים (גרם) 8.2 2.5",
        "מתוכם חומצות שומן רוויות (גרם) 1.4 0.4",
        "נתרן (מ\"ג) 230 69",
    ]

    public struct Reader: LabelTextReader {
        public init() {}
        public func lines(in image: CGImage) async throws -> [String] { DebugLabel.sampleLines }
    }

    /// The sample label drawn as a photo would show it.
    @MainActor public static func sampleImage() -> CGImage? {
        let renderer = ImageRenderer(content: SampleLabel())
        renderer.scale = 2
        return renderer.cgImage
    }

    private struct SampleLabel: View {
        var body: some View {
            VStack(alignment: .trailing, spacing: 6) {
                ForEach(DebugLabel.sampleLines, id: \.self) { line in
                    Text(verbatim: line).font(.system(size: 18, weight: .medium))
                }
            }
            .environment(\.layoutDirection, .rightToLeft)
            .padding(24)
            .background(Color.white)
            .foregroundStyle(Color.black)
        }
    }
}
#endif
