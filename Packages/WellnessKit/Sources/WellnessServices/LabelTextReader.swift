import Foundation
import CoreGraphics

/// On-device text reading of a nutrition-label photo (Q5). Behind a protocol so the
/// food editor, tests and the DEBUG tour never need Vision or a camera. Nothing
/// leaves the device: no network.
public protocol LabelTextReader: Sendable {
    /// The label's text as table rows, top to bottom, each row in reading order.
    func lines(in image: CGImage) async throws -> [String]
}

/// One piece of recognized text with its box, in Vision's normalized coordinates
/// (0…1, origin bottom-left).
public struct RecognizedTextBox: Equatable, Sendable {
    public var text: String
    public var minX: Double
    public var midY: Double
    public var height: Double

    public init(text: String, minX: Double, midY: Double, height: Double) {
        self.text = text; self.minX = minX; self.midY = midY; self.height = height
    }
}

/// Rebuilds table rows from recognized pieces. Vision often reads a label's name
/// column and its number columns as separate pieces; pieces at the same height
/// are one row. A row with Hebrew reads right to left, so its label comes first
/// and the per-100 g column (next to the label) comes before the serving column.
public enum LabelRows {
    public static func rows(_ boxes: [RecognizedTextBox]) -> [String] {
        let sorted = boxes.filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }
            .sorted { $0.midY > $1.midY }
        var rows: [[RecognizedTextBox]] = []
        for box in sorted {
            if let last = rows.last, let anchor = last.first,
               abs(anchor.midY - box.midY) < max(min(anchor.height, box.height), 0.001) * 0.5 {
                rows[rows.count - 1].append(box)
            } else {
                rows.append([box])
            }
        }
        return rows.map { row in
            let rightToLeft = row.contains { $0.text.unicodeScalars.contains(where: isHebrew) }
            let ordered = row.sorted { rightToLeft ? $0.minX > $1.minX : $0.minX < $1.minX }
            return ordered.map(\.text).joined(separator: " ")
        }
    }

    private static func isHebrew(_ s: Unicode.Scalar) -> Bool { (0x0590...0x05FF).contains(s.value) }
}

#if canImport(Vision)
import Vision

/// The real reader: Vision text recognition, Hebrew and English, on the device.
public struct VisionLabelTextReader: LabelTextReader {
    public init() {}

    /// Hebrew first where this OS reads it; English always (numbers, units, imports).
    static let wantedLanguages = ["he-IL", "he", "en-US"]

    public func lines(in image: CGImage) async throws -> [String] {
        try await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            // Numbers and unit abbreviations: autocorrect would "fix" them.
            request.usesLanguageCorrection = false
            let supported = (try? request.supportedRecognitionLanguages()) ?? []
            let languages = Self.wantedLanguages.filter(supported.contains)
            if !languages.isEmpty { request.recognitionLanguages = languages }
            try VNImageRequestHandler(cgImage: image).perform([request])
            let boxes = (request.results ?? []).compactMap { o -> RecognizedTextBox? in
                guard let text = o.topCandidates(1).first?.string else { return nil }
                return RecognizedTextBox(text: text, minX: o.boundingBox.minX,
                                         midY: o.boundingBox.midY, height: o.boundingBox.height)
            }
            return LabelRows.rows(boxes)
        }.value
    }
}
#endif
