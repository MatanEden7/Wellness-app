#if canImport(AppKit)
import AppKit
import Foundation
import SwiftUI
import Testing
import WellnessModels
import WellnessServices
@testable import WellnessWidgetsUI

/// The in-app Home widgets (§25) from the default text size to the largest accessibility
/// size, in Hebrew: nothing is cut off. It uses `HomeWidgetOverflowTests.overflow`, which
/// simulates iOS text sizes on the Mac by shrinking the room by iOS body ÷ Mac body.
///
/// The widget's own fixed height can't shrink with the frame, so it's probed the way
/// WidgetKit draws it (filling the frame): the same layouts and fallbacks, in the in-app
/// content area (the slot less its padding).
/// - Up to xxxLarge every widget keeps its slot's height, at the narrowest width a row
///   allows at that size (`HomeWidgetMetrics.maxPerRow`).
/// - At the accessibility sizes each widget has a row of its own and grows to show
///   everything, so only the sides can clip: full width, height to spare.
@Suite("Home widgets in the app — every text size, Hebrew", .serialized)
@MainActor
struct HomeWidgetTextSizeTests {
    nonisolated static let kinds = HomeCardKind.allCases.filter { !$0.isCombined }
    static let regularSizes: [DynamicTypeSize] = [.large, .xLarge, .xxLarge, .xxxLarge]
    static let accessibilitySizes: [DynamicTypeSize] = [.accessibility1, .accessibility3, .accessibility5]

    /// The content area of a widget `width` wide in the app (iPhone 16 row, 390pt).
    static func content(_ width: HomeWidgetWidth, height: CGFloat) -> CGSize {
        CGSize(width: HomeWidgetFitTests.width(width) - 2 * HomeWidgetMetrics.padding(width), height: height)
    }

    static func widget(_ kind: HomeCardKind, _ state: HomeWidgetFitTests.State, _ width: HomeWidgetWidth) -> some View {
        HomeWidgetView(kind: kind, reading: HomeWidgetReading.make(kind, HomeWidgetFitTests.inputs(state)), width: width)
            .environment(\.homeWidgetIsWidgetKitHost, true)
    }

    @Test("Up to xxxLarge: the narrowest widget a row allows stays inside its slot", arguments: kinds)
    func regularSizes(_ kind: HomeCardKind) {
        var overflows: [String] = []
        for size in Self.regularSizes {
            let width = HomeWidgetWidth(rawValue: HomeWidgetMetrics.maxPerRow(size)) ?? .full
            let inner = HomeWidgetMetrics.regularHeight - 2 * HomeWidgetMetrics.padding(width)
            for state in HomeWidgetFitTests.State.allCases {
                if let ink = HomeWidgetOverflowTests.overflow(
                    Self.widget(kind, state, width), size: Self.content(width, height: inner), typeSize: size) {
                    overflows.append("\(size) \(width) \(state.rawValue): \(ink)")
                }
            }
        }
        #expect(overflows.isEmpty, "\(kind.rawValue) is cut off:\n\(overflows.joined(separator: "\n"))")
    }

    @Test("The probe sees clipping here: thirds at the largest accessibility size are cut off")
    func probeCatchesClipping() {
        let width = HomeWidgetWidth.third
        let inner = HomeWidgetMetrics.regularHeight - 2 * HomeWidgetMetrics.padding(width)
        let cut = Self.kinds.filter { kind in
            HomeWidgetOverflowTests.overflow(Self.widget(kind, .filled, width),
                                             size: Self.content(width, height: inner), typeSize: .accessibility5) != nil
        }
        // Measured 2026-12-16: 18 of 19 kinds. A probe that saw none would prove nothing.
        #expect(cut.count > Self.kinds.count / 2, "only \(cut.map(\.rawValue))")
    }

    @Test("Accessibility sizes: a widget alone in its row is never cut at the sides", arguments: kinds)
    func accessibilitySizes(_ kind: HomeCardKind) {
        var overflows: [String] = []
        for size in Self.accessibilitySizes {
            #expect(HomeWidgetMetrics.maxPerRow(size) == 1)
            for state in HomeWidgetFitTests.State.allCases {
                if let ink = HomeWidgetOverflowTests.overflow(
                    Self.widget(kind, state, .full), size: Self.content(.full, height: 4000), typeSize: size),
                   ink.contains("left") || ink.contains("right") {
                    overflows.append("\(size) \(state.rawValue): \(ink)")
                }
            }
        }
        #expect(overflows.isEmpty, "\(kind.rawValue) is cut off:\n\(overflows.joined(separator: "\n"))")
    }
}
#endif
