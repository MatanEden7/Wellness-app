#if canImport(AppKit)
import Foundation
import SwiftUI
import Testing
import WellnessModels
import WellnessStores
import WellnessTestSupport
import WellnessTrainer
@testable import WellnessUI

/// Layer 6. Hosts every screen with real feature stores on in-memory SwiftData and checks
/// that its body builds, lays out and draws, in Hebrew right-to-left and English
/// left-to-right, against an empty and a populated dataset. It asserts nothing about what
/// a screen says: a missing environment object or a force-unwrap on valid data is a fatal
/// error, and that is what this suite exists to catch.
@Suite("Screen rendering", .serialized)
@MainActor
struct ScreenRenderTests {

    // MARK: - Routes

    @Test("Every route builds and draws", arguments: RenderRoutes.cases)
    func routeRenders(_ c: RouteCase) async throws {
        let h = try await RenderDataset.harness(c.dataset, language: c.language)
        let before = try await RenderDataset.fingerprint(h)
        let outcome = await RenderHarness.render(routeView(c.route), in: h, language: c.language)
        #expect(try await RenderDataset.fingerprint(h) == before, "rendering wrote to the store")
        #expect(outcome.hasFiniteLayout, "fitting size \(outcome.fittingSize)")
        #expect(outcome.isDrawn, "nothing was drawn")
    }

    // MARK: - Screens that are not routes

    @Test("Every shell, trainer screen and sheet builds and draws", arguments: DirectCase.all)
    func directScreenRenders(_ c: DirectCase) async throws {
        let h = try await RenderDataset.harness(c.dataset, language: c.language)
        let before = try await RenderDataset.fingerprint(h)
        let outcome = await RenderHarness.render(c.screen.view(h), in: h, language: c.language)
        #expect(try await RenderDataset.fingerprint(h) == before, "rendering wrote to the store")
        #expect(outcome.hasFiniteLayout, "fitting size \(outcome.fittingSize)")
        if c.screen.drawsContent { #expect(outcome.isDrawn, "nothing was drawn") }
    }

    @Test("The routes the suite cannot host are exactly the expected set")
    func unhostableIsAnExplicitDecision() {
        // Adding to either table is a decision: change the expectation with it.
        let expectedUnhostable: Set<AppRoute> = []
        #expect(Set(RenderRoutes.unhostable.keys) == expectedUnhostable)
        #expect(Set(RenderRoutes.knownCrashes.keys) == [])
        #expect(Set(RenderRoutes.unhostable.keys).isSubset(of: RenderRoutes.all))
        #expect(RenderRoutes.unhostable.values.allSatisfy { !$0.isEmpty })
    }

    @Test("The route list has no duplicates and every route is hosted or excused")
    func routeListIsWellFormed() {
        #expect(Set(RenderRoutes.all).count == RenderRoutes.all.count)
        #expect(RenderRoutes.hosted.count + RenderRoutes.unhostable.count + RenderRoutes.knownCrashes.count == RenderRoutes.all.count)
    }
}
#endif
