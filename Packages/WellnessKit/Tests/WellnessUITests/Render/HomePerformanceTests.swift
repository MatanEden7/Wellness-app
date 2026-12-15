#if canImport(AppKit)
import AppKit
import SwiftUI
import Testing
import WellnessServices
import WellnessTestSupport
@testable import WellnessUI

/// Custom Home (F6 §25) must cost nothing while it is switched off, and stay smooth
/// when it is on: scrolling never re-runs Home's body (it once wrote scroll offsets
/// into view state every frame), and three full pages start quickly.
@Suite("Custom Home — performance", .serialized)
@MainActor
struct HomePerformanceTests {

    /// Scrolls the page's scroll view through several offsets and returns how many
    /// times Home's body ran meanwhile.
    private func bodyRunsWhileScrolling(_ home: some View) async throws -> (runs: Int, scrolled: Bool) {
        let h = try await RenderDataset.harness(.populated, language: .hebrew)
        let probe = HomeBodyProbe()
        var runs = -1
        var scrolled = false
        _ = await RenderHarness.render(home.environment(\.homeBodyProbe, probe), in: h, language: .hebrew,
                                     size: CGSize(width: 390, height: 360)) { host in
            guard let scroll = RenderHarness.scrollViews(in: host).first(where: {
                ($0.documentView?.frame.height ?? 0) > $0.contentView.bounds.height
            }) else {
                Issue.record("no scrollable page")
                return
            }
            // Loads finishing late (a busy machine) redraw Home once more: wait until
            // the body has stopped running before scrolling.
            var quiet = 0
            for _ in 0..<60 where quiet < 3 {
                let seen = probe.count
                await RenderHarness.settle(host)
                quiet = probe.count == seen ? quiet + 1 : 0
            }
            let before = probe.count
            for y in stride(from: 40.0, through: 400.0, by: 40.0) {
                scroll.contentView.scroll(to: NSPoint(x: 0, y: y))
                scroll.reflectScrolledClipView(scroll.contentView)
                await RenderHarness.settle(host)
            }
            scrolled = scroll.contentView.bounds.origin.y > 0
            runs = probe.count - before
        }
        return (runs, scrolled)
    }

    @Test("scrolling Home with the editor off never re-runs its body")
    func editorOffScroll() async throws {
        var features = LaterFeatures.allOn
        features.homeEditor = false
        let result = try await bodyRunsWhileScrolling(DashboardScreen().environment(\.laterFeatures, features))
        #expect(result.scrolled, "the page never scrolled: the test proves nothing")
        #expect(result.runs == 0)
    }

    @Test("scrolling Home with the editor on never re-runs its body either")
    func editorOnScroll() async throws {
        let result = try await bodyRunsWhileScrolling(
            DashboardScreen(previewLayout: Self.onePage).environment(\.laterFeatures, .allOn)
                .environment(\.proFeatures, .allOn))
        #expect(result.scrolled, "the page never scrolled: the test proves nothing")
        #expect(result.runs == 0)
    }

    /// Every widget and card on one page (the Mac host has no paged scroll views).
    static let onePage = HomeCardKind.allCases.reduce(HomeLayout(pages: [HomePage(rows: [])])) { $0.adding($1) }

    /// Every widget and card, spread over three pages.
    static let threeFullPages: HomeLayout = {
        let kinds = HomeCardKind.allCases
        var layout = HomeLayout(pages: [HomePage(rows: []), HomePage(rows: []), HomePage(rows: [])])
        for (i, kind) in kinds.enumerated() { layout = layout.adding(kind, toPage: i % 3) }
        return layout
    }()

    @Test("three full pages: stored text decoded once, every widget placed, drawn in reasonable time")
    func coldStart() async throws {
        let layout = Self.threeFullPages
        #expect(layout.pages.count == 3)
        #expect(layout.pages.flatMap(\.cards).count == HomeCardKind.allCases.count)
        let text = layout.encoded()

        // Decode + resolve, as a cold start does, many times over.
        let context = HomeContext(areas: .allOn, pro: .allOn, waterBuiltIn: true)
        let logic = TimingBudget.median {
            for _ in 0..<200 { _ = HomeLayout.decoded(text).resolved(context) }
        }
        // Well under a millisecond each in practice; the bound only catches a pathology.
        #expect(logic < TimingBudget.budget(.seconds(2)), "200 decodes + resolves took \(logic)")

        let h = try await RenderDataset.harness(.populated, language: .hebrew)
        var drawn = false
        // One draw (a render is the slow part of the suite); the bound is a pathology
        // catch, scaled under coverage.
        let clock = ContinuousClock()
        let render = await clock.measure {
            drawn = await RenderHarness.render(
                DashboardScreen(previewLayout: layout).environment(\.laterFeatures, .allOn)
                    .environment(\.proFeatures, .allOn),
                in: h, language: .hebrew).isDrawn
        }
        #expect(drawn)
        #expect(render < TimingBudget.budget(.seconds(10)), "first draw of three full pages took \(render)")
        print("HomePerformance: 200 decode+resolve \(logic); first draw of three full pages \(render)")
    }
}
#endif
