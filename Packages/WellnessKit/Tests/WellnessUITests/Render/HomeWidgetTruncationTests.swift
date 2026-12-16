#if canImport(AppKit)
import AppKit
import Foundation
import SwiftUI
import Testing
import WellnessModels
import WellnessServices
@testable import WellnessWidgetsUI

/// Text cut with "…" inside a Home widget (§25 H7), Hebrew right to left, at the
/// default text size and xxxLarge (the extension's cap), on an iPhone SE and a 16.
///
/// How: each form is drawn twice, once truncating at the tail and once at the head.
/// A `Text` that fits draws the same both ways; one that is cut draws its "…" (and the
/// kept letters) in different places. Any pixel that differs is a truncated text; the
/// probe reports which band of the widget it sits in (top / middle / bottom). Text
/// that shrinks (`minimumScaleFactor`) to fit is not cut and passes. iOS sizes are
/// simulated as in `HomeWidgetOverflowTests` (same text, less room).
///
/// Truncations in the shared `WellnessWidgetsUI` views are known and listed in
/// `known` (custom-home owns those views): the test fails on any new one, and on a
/// listed one that no longer truncates, so the list only shrinks.
@Suite("Home widget truncation — '…' in Hebrew, default and xxxLarge", .serialized)
@MainActor
struct HomeWidgetTruncationTests {
    nonisolated static let kinds = HomeCardKind.allCases.filter { !$0.isCombined }
    static let typeSizes: [DynamicTypeSize] = [.large, .xxxLarge]

    /// "<kind> <phone> <form> <state> <typeSize>": the only cuts allowed, by decision
    /// (custom-home, 2026-12-16). An insight is one sentence with no short form; in a
    /// small widget or on the Lock Screen it shrinks to the smallest type first and only
    /// then ends in "…", and its whole sentence is one tap away. Everything else — empty
    /// messages, workout names, value rows — has a shorter fallback and is never cut.
    /// Was 37 on 2026-12-16 (shared notes); 29 fixed.
    static let known: Set<String> = [
        "insights 16 rectangular filled large",
        "insights 16 rectangular filled xxxLarge",
        "insights 16 small filled xxxLarge",
        "insights SE medium filled xxxLarge",
        "insights SE rectangular filled large",
        "insights SE rectangular filled xxxLarge",
        "insights SE small filled large",
        "insights SE small filled xxxLarge",
    ]

    @Test("Only a filled insight may ever be cut")
    func onlyInsights() {
        for entry in Self.known {
            #expect(entry.hasPrefix("insights ") && entry.contains(" filled "), "\(entry) may not be cut")
        }
    }

    @Test("Discover every truncation (Home Screen and Lock Screen)")
    func discover() {
        var found: [String: String] = [:]
        for kind in Self.kinds {
            for state in HomeWidgetFitTests.State.allCases {
                let reading = HomeWidgetReading.make(kind, HomeWidgetFitTests.inputs(state))
                for phone in HomeWidgetOverflowTests.phones {
                    for typeSize in Self.typeSizes {
                        for (form, size, width, big) in [("small", phone.small, HomeWidgetWidth.half, false),
                                                         ("medium", phone.medium, .full, false),
                                                         ("large", phone.large, .full, true)] {
                            let corner = (kind == .water || kind == .fasting) && !big
                            let view = HomeWidgetView(kind: kind, reading: reading, width: width, big: big,
                                                      accessoryInCorner: corner) {
                                if kind == .water || kind == .fasting { Circle().frame(width: 30, height: 30) }
                            }
                            .environment(\.homeWidgetIsWidgetKitHost, true)
                            if let band = Self.truncated(view, size: size, typeSize: typeSize) {
                                found["\(kind.rawValue) \(phone.name) \(form) \(state.rawValue) \(typeSize)"] = band
                            }
                        }
                        let liveFast = kind == .fasting && reading.empty == nil && reading.date != nil
                        let bar = reading.empty == nil && (reading.progress != nil || liveFast)
                        let rect = HomeWidgetAccessoryView(kind: kind, reading: reading, style: .rectangular)
                        if let band = Self.truncated(rect, size: phone.rectangular, typeSize: typeSize,
                                                     macExtra: bar ? 16 : 0) {
                            found["\(kind.rawValue) \(phone.name) rectangular \(state.rawValue) \(typeSize)"] = band
                        }
                    }
                }
            }
        }
        for state in HomeWidgetFitTests.State.allCases {
            let reading = HomeNutritionReading.make(HomeWidgetFitTests.inputs(state))
            for phone in HomeWidgetOverflowTests.phones {
                for typeSize in Self.typeSizes {
                    for (form, size, big) in [("medium", phone.medium, false), ("large", phone.large, true)] {
                        let view = HomeNutritionWidgetView(reading: reading, big: big)
                            .environment(\.homeWidgetIsWidgetKitHost, true)
                        if let band = Self.truncated(view, size: size, typeSize: typeSize) {
                            found["nutrition \(phone.name) \(form) \(state.rawValue) \(typeSize)"] = band
                        }
                    }
                }
            }
        }
        let report = found.keys.sorted().map { "\($0): \(found[$0]!)" }.joined(separator: "\n")
        print("TRUNCATIONS \(found.count)\n\(report)")
        let new = Set(found.keys).subtracting(Self.known)
        let fixed = Self.known.subtracting(found.keys)
        #expect(new.isEmpty, "new truncations:\n\(new.sorted().joined(separator: "\n"))")
        #expect(fixed.isEmpty, "no longer truncated — remove from `known`:\n\(fixed.sorted().joined(separator: "\n"))")
    }

    @Test("The probe sees a cut line and passes a line that fits or shrinks")
    func probe() {
        let long = Text("ארוחת בוקר עם הרבה חלבון וירקות").font(.body).lineLimit(1)
        #expect(Self.truncated(long, size: CGSize(width: 90, height: 30), typeSize: .large) != nil)
        #expect(Self.truncated(Text("ארוחה").font(.body).lineLimit(1),
                               size: CGSize(width: 90, height: 30), typeSize: .large) == nil)
        #expect(Self.truncated(long.minimumScaleFactor(0.1), size: CGSize(width: 90, height: 30), typeSize: .large) == nil)
    }

    // MARK: - Probe

    /// The band ("top", "middle", "bottom", joined) where a text is cut, or nil.
    static func truncated(_ view: some View, size: CGSize, typeSize: DynamicTypeSize,
                          macExtra: CGFloat = 0) -> String? {
        let f = HomeWidgetOverflowTests.scale(typeSize)
        let size = CGSize(width: (size.width / f).rounded(.down), height: (size.height / f).rounded(.down) + macExtra)
        func draw(_ mode: Text.TruncationMode) -> [UInt8]? {
            let framed = view
                .truncationMode(mode)
                .frame(width: size.width, height: size.height)
                .environment(\.locale, Locale(identifier: "he"))
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.dynamicTypeSize, typeSize)
            .environment(\.homeWidgetTimerPause, HomeWidgetFitTests.now)
            let renderer = ImageRenderer(content: framed)
            renderer.scale = 2
            guard let image = renderer.cgImage else { return nil }
            var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
            guard let ctx = CGContext(data: &pixels, width: image.width, height: image.height, bitsPerComponent: 8,
                                      bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return pixels
        }
        guard let tail = draw(.tail), let head = draw(.head), tail.count == head.count else { return "did not render" }
        let w = Int(size.width * 2), h = tail.count / 4 / max(w, 1)
        var bands = Set<String>()
        for i in stride(from: 0, to: tail.count, by: 4) where abs(Int(tail[i + 3]) - Int(head[i + 3])) > 60 {
            let y = (i / 4) / max(w, 1)
            bands.insert(y < h / 3 ? "top" : y < 2 * h / 3 ? "middle" : "bottom")
        }
        return bands.isEmpty ? nil : ["top", "middle", "bottom"].filter(bands.contains).joined(separator: "+")
    }
}
#endif
