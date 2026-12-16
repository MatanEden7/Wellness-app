#if canImport(AppKit) && DEBUG
import AppKit
import SwiftUI
import Testing
import WellnessModels
import WellnessServices
import WellnessStores
import WellnessTestSupport
@testable import WellnessUI

/// Home from a cold launch with a realistic history: the demo user's meals, workouts,
/// sleep, weights and plan, as the app's own demo seed writes them, with Home dated to
/// the seed's last day (`homeNow`).
///
/// Measured on an M-series Mac (2026-12-16), median, Custom Home on:
///
/// | history | launch loads (`loadAll`) | Home first frame | settled (its loads) |
/// |---|---|---|---|
/// | none | 1 ms | 40 ms | 51 ms |
/// | 90 days | 20 ms | 38 ms | 63 ms |
/// | 365 days | 55 ms | 40 ms | 65 ms |
///
/// Home's own first frame doesn't depend on the history; its loads are windowed (today,
/// the week, 120 days of sessions). What grows is `CalendarStore.load`, which reads
/// every occurrence ever recorded (12 ms at 90 days, 45 ms at 365).
///
/// Budget: at 90 days, launch loads plus Home's first frame within 3× an empty store's
/// (measured ~1.5×). Run alone, 60 ms here is ~150 ms on a phone ~2.5× slower than this
/// Mac, well inside Apple's 400 ms to the first frame.
@Suite("Custom Home — cold start with a realistic history", .serialized)
@MainActor
struct HomeColdStartTests {
    static func seeded(days: Int) async throws -> StoreHarness {
        let h = try StoreHarness(now: referenceNow, language: .hebrew)
        let d = h.data
        if days > 0 {
            try await DemoSeedService(
                food: d, meal: d, mealTemplate: d, exercise: d, workoutTemplate: d, workoutSession: d,
                sleep: d, bodyWeight: d, event: d, profile: d, occurrence: d,
                prefs: Preferences(defaults: TestDefaults.make())
            ).seed(language: .hebrew, now: referenceNow, historyDays: days)
        } else {
            try await d.saveProfile(Fixture.profile())
        }
        return h
    }

    static func home(custom: Bool = true, now: Date = referenceNow) -> some View {
        var features = LaterFeatures.allOn
        features.homeEditor = custom
        return DashboardScreen()
            .environment(\.laterFeatures, features)
            .environment(\.homeNow, { now })
    }

    /// The app's launch loads (`WellnessApp.loadAll`) then Home's first frame.
    static func coldPath(_ h: StoreHarness) async -> Duration {
        let clock = ContinuousClock()
        let start = clock.now
        await h.profile.load()
        await h.meals.load()
        await h.workouts.load()
        await h.sleep.load()
        await h.calendar.load()
        let loads = clock.now - start
        let outcome = await RenderHarness.render(home(), in: h, language: .hebrew)
        #expect(outcome.isDrawn)
        return loads + outcome.firstLayout
    }

    /// SwiftUI's one-time cost (the first view of the process), so it's not counted.
    static func warmUp() async throws {
        _ = await RenderHarness.render(home(), in: try await seeded(days: 0), language: .hebrew)
    }

    @Test("90 days: launch loads and Home's first frame against an empty store's")
    func ninetyDays() async throws {
        try await Self.warmUp()
        let year = try await Self.seeded(days: 90)
        let empty = try await Self.seeded(days: 0)
        // Rounds back to back, so both see the same load: the median ratio is the
        // regression signal (measured ~1.5). No absolute bound: in the full suite other
        // suites' main-actor renders run between this test's awaits (1.9 s measured
        // there for a 60 ms path), so wall time measures the suite, not Home.
        var ratios: [Double] = []
        for _ in 0..<5 {
            let t = await Self.coldPath(year)
            let e = await Self.coldPath(empty)
            ratios.append(t / e)
        }
        let ratio = ratios.sorted()[2]
        #expect(ratio < 3, "90 days of history make the cold path \(ratio)× slower than none")
    }

    @Test("Home's first frame doesn't grow with history: a year draws as fast as nothing")
    func firstFrameIsFlat() async throws {
        try await Self.warmUp()
        let empty = try await Self.seeded(days: 0)
        let year = try await Self.seeded(days: 365)
        await year.calendar.load()
        // Rounds back to back, so both see the same machine load; the median ratio.
        var ratios: [Double] = []
        for _ in 0..<5 {
            let y = await RenderHarness.render(Self.home(), in: year, language: .hebrew).firstLayout
            let e = await RenderHarness.render(Self.home(), in: empty, language: .hebrew).firstLayout
            ratios.append(y / e)
        }
        let ratio = ratios.sorted()[2]
        // Measured ~1.0.
        #expect(ratio < 1.6, "a year of history draws Home's first frame \(ratio)× slower")
    }

    @Test("Home shows the day its clock says: the seeded day differs from an empty one")
    func clockDrivesHome() async throws {
        let h = try await Self.seeded(days: 90)
        await h.calendar.load()
        let seededDay = await RenderHarness.render(Self.home(), in: h, language: .hebrew, capturesPixels: true)
        let later = referenceNow.addingTimeInterval(400 * 86_400)
        let emptyDay = await RenderHarness.render(Self.home(now: later), in: h, language: .hebrew,
                                                  capturesPixels: true)
        #expect(seededDay.isDrawn && emptyDay.isDrawn)
        #expect(seededDay.pixelRows != emptyDay.pixelRows, "Home ignored homeNow")
    }
}
#endif
