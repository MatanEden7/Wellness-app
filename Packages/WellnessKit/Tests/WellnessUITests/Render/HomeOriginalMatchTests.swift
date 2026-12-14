#if canImport(AppKit)
import AppKit
import SwiftUI
import Testing
import WellnessServices
@testable import WellnessUI

/// Custom Home (F6 §25): the user's rule is that someone who never opens edit mode sees
/// exactly the original Home. So the default layout drawn with the editor on must be
/// pixel for pixel the Home drawn with the editor off (today's Home), in both
/// languages and with and without data — above the floating "+", which only the
/// editor adds, and apart from the Mac's scroll indicator at the right edge (its length
/// follows the content height, which the editor extends to clear the "+"; iOS hides it
/// while not scrolling).
@Suite("Custom Home — default is the original Home", .serialized)
@MainActor
struct HomeOriginalMatchTests {

    /// The floating "+" (56pt, 8pt margin) and its shadow sit at the bottom: compared
    /// above it.
    static let comparedHeight = Int(RenderHarness.size.height) - 100

    @Test("the default Home with the editor on draws exactly like the original Home",
          arguments: RenderLanguage.allCases, RenderDatasetKind.allCases)
    func matches(_ language: RenderLanguage, _ dataset: RenderDatasetKind) async throws {
        // On a busy machine one render can be captured before its stores have loaded
        // (every row then differs). A real difference survives a fresh render; a late
        // load doesn't — so up to three tries, each from fresh stores.
        var last: (differing: [Int], rows: Int) = ([], 0)
        for _ in 0..<3 {
            last = try await compare(language, dataset)
            if last.differing.isEmpty { break }
        }
        #expect(last.rows > 0)
        #expect(last.differing.isEmpty,
                "\(last.differing.count) of \(last.rows) pixel rows differ, first at \(last.differing.first ?? -1)")
    }

    private func compare(_ language: RenderLanguage, _ dataset: RenderDatasetKind) async throws -> (differing: [Int], rows: Int) {
        let h = try await RenderDataset.harness(dataset, language: language)
        var features = LaterFeatures.allOn
        features.homeEditor = false
        let original = await RenderHarness.render(
            DashboardScreen().environment(\.laterFeatures, features), in: h, language: language, capturesPixels: true)
        let editor = await RenderHarness.render(
            DashboardScreen(previewLayout: .standard).environment(\.laterFeatures, .allOn),
            in: h, language: language, capturesPixels: true)
        #expect(original.isDrawn && editor.isDrawn)
        let scale = max(original.pixelRows.count / Int(RenderHarness.size.height), 1)
        let rows = min(Self.comparedHeight * scale, original.pixelRows.count, editor.pixelRows.count)
        let bytesPerPoint = original.pixelRows.first.map { $0.count / Int(RenderHarness.size.width) } ?? 4
        let compared = max((Int(RenderHarness.size.width) - 20) * bytesPerPoint, 0)
        let differing = (0..<rows).filter { original.pixelRows[$0].prefix(compared) != editor.pixelRows[$0].prefix(compared) }
        return (differing, rows)
    }

    /// Edit mode over the original cards at the accessibility text sizes: it lays out
    /// and draws (the badge and jiggle geometry is checked in `HomeWidgetFitTests`; the
    /// Mac host doesn't scale fonts, so glyph growth itself needs a device).
    @Test("edit mode on the original Home draws at accessibility sizes",
          arguments: [DynamicTypeSize.accessibility1, .accessibility3, .accessibility5])
    func editModeAX(_ size: DynamicTypeSize) async throws {
        let h = try await RenderDataset.harness(.populated, language: .hebrew)
        let outcome = await RenderHarness.render(
            DashboardScreen(previewLayout: .standard, editing: true)
                .environment(\.laterFeatures, .allOn)
                .environment(\.dynamicTypeSize, size),
            in: h, language: .hebrew)
        #expect(outcome.isDrawn)
        #expect(outcome.hasFiniteLayout)
    }
}
#endif
