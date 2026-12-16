#if canImport(AppKit)
import AppKit
import Foundation
import SwiftUI
import Testing
import WellnessModels
import WellnessServices
@testable import WellnessWidgetsUI

/// The Home Screen and Lock Screen forms of every Home widget (§25 H7), in Hebrew
/// right-to-left, at the system's sizes on the smallest and a regular iPhone, from the
/// default text size up to the largest accessibility size: nothing draws outside the
/// widget. WidgetKit clips there, so ink past the edge is a cut-off value or title.
///
/// How: each form is drawn in its exact frame with a transparent margin around it;
/// any pixel in the margin is overflow.
///
/// macOS ignores `dynamicTypeSize` (a `.body` line is the same size at `.large` and
/// `.accessibility5`) and its text styles are smaller than iOS's (body 13pt, not 17pt).
/// So iOS text sizes are simulated by shrinking the frame by iOS's body size over the
/// Mac's: the same text in less room. Fixed-size parts (bars, icons, buttons) then take
/// relatively more room than on the phone, so the probe errs on the strict side.
///
/// Two Mac controls differ from iOS and are allowed for: a linear `ProgressView` is 20pt
/// tall on the Mac and 4pt on iOS (the rectangular form gets the difference back), and
/// the circular capacity gauge / timer ring is a fixed 58pt on the Mac where iOS draws
/// it to the family's size (only the plain circular form is probed).
///
/// WidgetKit can't grow a widget, so the extension caps Dynamic Type at the largest
/// size that still fits (`WidgetTypeCap`, mirrored here). Above the cap the text stays
/// at the cap; the in-app widgets grow instead (`HomeWidgetFitTests`).
@Suite("Home widget overflow — Home Screen and Lock Screen, Hebrew, large text", .serialized)
@MainActor
struct HomeWidgetOverflowTests {

    /// Content areas (the family's size less WidgetKit's 16pt margins).
    struct Phone: Sendable {
        let name: String
        let small: CGSize, medium: CGSize, large: CGSize
        let circular: CGSize, rectangular: CGSize, inline: CGSize
    }
    static let phones = [
        // iPhone SE (375 × 667): small 148, medium 321 × 148, large 321 × 324.
        Phone(name: "SE", small: CGSize(width: 116, height: 116), medium: CGSize(width: 289, height: 116),
              large: CGSize(width: 289, height: 292),
              circular: CGSize(width: 68, height: 68), rectangular: CGSize(width: 156, height: 68),
              inline: CGSize(width: 240, height: 20)),
        // iPhone 16 (393 × 852): small 170, medium 364 × 170, large 364 × 382.
        Phone(name: "16", small: CGSize(width: 138, height: 138), medium: CGSize(width: 332, height: 138),
              large: CGSize(width: 332, height: 350),
              circular: CGSize(width: 76, height: 76), rectangular: CGSize(width: 172, height: 76),
              inline: CGSize(width: 260, height: 20)),
    ]

    /// iOS body point size at each Dynamic Type size (Apple's HIG table).
    static let iosBody: [(DynamicTypeSize, CGFloat)] = [
        (.large, 17), (.xLarge, 19), (.xxLarge, 21), (.xxxLarge, 23), (.accessibility1, 28), (.accessibility3, 40), (.accessibility5, 53),
    ]
    static let macBody: CGFloat = 13
    /// The extension's caps (Widgets/HomeScreenWidgets.swift `WidgetTypeCap`).
    static let homeScreenCap = DynamicTypeSize.xxxLarge
    static let lockScreenCap = DynamicTypeSize.xxxLarge
    static func capped(_ sizes: [DynamicTypeSize], at cap: DynamicTypeSize) -> [DynamicTypeSize] {
        sizes.filter { $0 <= cap }
    }
    static func scale(_ t: DynamicTypeSize) -> CGFloat {
        (iosBody.first { $0.0 == t }?.1 ?? 17) / macBody
    }
    nonisolated static let kinds = HomeCardKind.allCases.filter { !$0.isCombined }

    @Test("Home Screen: small, medium and large stay inside the widget", arguments: kinds)
    func homeScreen(_ kind: HomeCardKind) {
        var overflows: [String] = []
        for state in HomeWidgetFitTests.State.allCases {
            let reading = HomeWidgetReading.make(kind, HomeWidgetFitTests.inputs(state))
            for phone in Self.phones {
                for (family, size, width, big) in [("small", phone.small, HomeWidgetWidth.half, false),
                                                   ("medium", phone.medium, .full, false),
                                                   ("large", phone.large, .full, true)] {
                    for typeSize in Self.capped(Self.iosBody.map(\.0), at: Self.homeScreenCap) {
                        let corner = (kind == .water || kind == .fasting) && !big
                        let view = HomeWidgetView(kind: kind, reading: reading, width: width, big: big,
                                                  accessoryInCorner: corner) {
                            if kind == .water || kind == .fasting { Circle().frame(width: 30, height: 30) }
                        }
                        .environment(\.homeWidgetIsWidgetKitHost, true)
                        if let ink = Self.overflow(view, size: size, typeSize: typeSize) {
                            overflows.append("\(phone.name) \(family) \(state.rawValue) \(typeSize): \(ink)")
                        }
                    }
                }
            }
        }
        #expect(overflows.isEmpty, "\(kind.rawValue) draws outside:\n\(overflows.joined(separator: "\n"))")
    }

    @Test("Home Screen: calories & macros stays inside medium and large")
    func nutrition() {
        var overflows: [String] = []
        for state in HomeWidgetFitTests.State.allCases {
            let reading = HomeNutritionReading.make(HomeWidgetFitTests.inputs(state))
            for phone in Self.phones {
                for (family, size, big) in [("medium", phone.medium, false), ("large", phone.large, true)] {
                    for typeSize in Self.capped(Self.iosBody.map(\.0), at: Self.homeScreenCap) {
                        let view = HomeNutritionWidgetView(reading: reading, big: big)
                            .environment(\.homeWidgetIsWidgetKitHost, true)
                        if let ink = Self.overflow(view, size: size, typeSize: typeSize) {
                            overflows.append("\(phone.name) \(family) \(state.rawValue) \(typeSize): \(ink)")
                        }
                    }
                }
            }
        }
        #expect(overflows.isEmpty, "calories & macros draws outside:\n\(overflows.joined(separator: "\n"))")
    }

    @Test("Lock Screen: circular and rectangular stay inside (inline is one system line)", arguments: kinds)
    func lockScreen(_ kind: HomeCardKind) {
        var overflows: [String] = []
        for state in HomeWidgetFitTests.State.allCases {
            let reading = HomeWidgetReading.make(kind, HomeWidgetFitTests.inputs(state))
            let liveFast = kind == .fasting && reading.empty == nil && reading.date != nil
            let systemRing = (reading.progress != nil && reading.empty == nil) || liveFast
            let bar = reading.empty == nil && (reading.progress != nil || liveFast)
            for phone in Self.phones {
                var forms: [(HomeWidgetAccessoryStyle, CGSize, CGFloat)] = []
                if !systemRing { forms.append((.circular, phone.circular, 0)) }
                forms.append((.rectangular, phone.rectangular, bar ? 16 : 0))
                for (style, size, macExtra) in forms {
                    for typeSize in Self.capped(Self.iosBody.map(\.0), at: Self.lockScreenCap) {
                        let view = HomeWidgetAccessoryView(kind: kind, reading: reading, style: style)
                        if let ink = Self.overflow(view, size: size, typeSize: typeSize, macExtra: macExtra) {
                            overflows.append("\(phone.name) \(style) \(state.rawValue) \(typeSize): \(ink)")
                        }
                    }
                }
            }
        }
        #expect(overflows.isEmpty, "\(kind.rawValue) draws outside:\n\(overflows.joined(separator: "\n"))")
    }

    @Test("The first-day state the audit draws holds the new first-day texts (nothing eaten, no workouts, no streak)")
    func firstDayTextsAreAudited() {
        let day = HomeWidgetFitTests.inputs(.firstDay)
        #expect(HomeWidgetReading.make(.calories, day).empty == .nothingEaten)
        #expect(HomeWidgetReading.make(.protein, day).empty == .nothingEaten)
        #expect(HomeWidgetReading.make(.workoutsStat, day).empty == .noWorkouts)
        #expect(HomeWidgetReading.make(.streak, day).empty == .noStreak)
        #expect(HomeNutritionReading.make(day).empty == .nothingEaten)
    }

    @Test("The probe catches a view that draws past its frame, and passes one that doesn't")
    func probe() {
        let tall = Text("שורה ארוכה מאוד שלא נכנסת בשום אופן ברוחב הצר הזה של הווידג׳ט")
            .font(.largeTitle).fixedSize()
        #expect(Self.overflow(tall, size: CGSize(width: 80, height: 26), typeSize: .large) != nil)
        let fits = Text("12").font(.caption)
        #expect(Self.overflow(fits, size: CGSize(width: 80, height: 26), typeSize: .large) == nil)
        // Larger simulated text overflows where the default size fits.
        let line = Text("קלוריות 1,240").font(.body).fixedSize()
        #expect(Self.overflow(line, size: CGSize(width: 120, height: 24), typeSize: .large) == nil)
        #expect(Self.overflow(line, size: CGSize(width: 120, height: 24), typeSize: .accessibility5) != nil)
    }

    // MARK: - Probe

    private static let margin = 40

    /// Draws `view` in exactly `size` (Hebrew, right to left) with a transparent margin;
    /// returns where ink falls in the margin, or nil when it stays inside.
    /// `macExtra`: height a Mac-only taller control needs on top (see the suite's note).
    static func overflow(_ view: some View, size: CGSize, typeSize: DynamicTypeSize,
                         macExtra: CGFloat = 0) -> String? {
        let m = CGFloat(margin)
        let f = scale(typeSize)
        let size = CGSize(width: (size.width / f).rounded(.down),
                          height: (size.height / f).rounded(.down) + macExtra)
        let framed = view
            .frame(width: size.width, height: size.height)
            .environment(\.locale, Locale(identifier: "he"))
            .environment(\.layoutDirection, .rightToLeft)
            .environment(\.dynamicTypeSize, typeSize)
            .environment(\.homeWidgetTimerPause, HomeWidgetFitTests.now)
            .padding(m)
        let renderer = ImageRenderer(content: framed)
        renderer.scale = 1
        guard let image = renderer.cgImage else { return "did not render" }
        let w = image.width, h = image.height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return "no context" }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        // One pixel of slack for anti-aliasing at the frame's edge.
        let inside = CGRect(x: margin - 1, y: margin - 1,
                            width: Int(size.width.rounded(.up)) + 2, height: Int(size.height.rounded(.up)) + 2)
        var sides = Set<String>()
        for y in 0..<h {
            for x in 0..<w where pixels[(y * w + x) * 4 + 3] > 40 {
                // Rows run top-down in memory after drawing into a bitmap context.
                let p = CGPoint(x: x, y: y)
                if inside.contains(p) { continue }
                if x < Int(inside.minX) { sides.insert("left") }
                if x >= Int(inside.maxX) { sides.insert("right") }
                if y < Int(inside.minY) { sides.insert("top") }
                if y >= Int(inside.maxY) { sides.insert("bottom") }
            }
        }
        return sides.isEmpty ? nil : sides.sorted().joined(separator: "+")
    }
}
#endif
