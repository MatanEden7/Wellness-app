#if canImport(AppKit)
import AppKit
import SwiftData
import SwiftUI
import Testing
import WellnessModels
import WellnessServices
import WellnessStores
import WellnessTestSupport
@testable import WellnessUI

/// The two languages the app ships, with the layout direction each implies.
enum RenderLanguage: String, CaseIterable, Sendable, CustomTestStringConvertible {
    case hebrew, english

    var locale: Locale { Locale(identifier: self == .hebrew ? "he" : "en") }
    var layoutDirection: LayoutDirection { self == .hebrew ? .rightToLeft : .leftToRight }
    var appLanguage: AppLanguage { self == .hebrew ? .hebrew : .english }
    var testDescription: String { self == .hebrew ? "Hebrew RTL" : "English LTR" }
}

/// What hosting a view produced. The render tests assert on this and nothing else:
/// what a screen shows belongs to a store test or an end-to-end test.
struct RenderOutcome {
    /// `NSHostingView.fittingSize` after layout.
    let fittingSize: CGSize
    /// Pixels in the off-screen bitmap that differ from the first one: zero for a blank view.
    let distinctColors: Int
    /// Rows of the drawn bitmap (top first), when the caller asked for them.
    var pixelRows: [[UInt8]] = []

    var hasFiniteLayout: Bool {
        fittingSize.width.isFinite && fittingSize.height.isFinite
            && fittingSize.width >= 0 && fittingSize.height >= 0
    }
    /// Something was drawn: more than one colour in the bitmap.
    var isDrawn: Bool { distinctColors > 1 }
    /// From hosting to the first layout (the first frame), and to a settled layout (its
    /// `.task` loads included).
    var firstLayout: Duration = .zero
    var settled: Duration = .zero
}

/// Every environment value the screens read, in one place. A screen whose
/// `@Environment(SomeStore.self)` is missing here is a fatal error at render time, so a
/// new environment dependency in `WellnessUI` fails the render suite until it is added.
private struct RenderRoot<Content: View>: View {
    let content: Content
    let harness: StoreHarness
    let router: AppRouter
    let language: RenderLanguage
    let container: ModelContainer

    var body: some View {
        NavigationStack {
            content
        }
        .environment(harness.profile)
        .environment(harness.meals)
        .environment(harness.workouts)
        .environment(harness.sleep)
        .environment(harness.calendar)
        .environment(harness.analytics)
        .environment(harness.health)
        .environment(harness.bodyWeight)
        .environment(harness.water)
        .environment(harness.fasting)
        .environment(harness.measurements)
        .environment(router)
        .environment(\.contentRegenerator, ContentRegenerator(
            profileChanged: { _ in true }, switchLanguage: { _ in true }))
        .environment(\.wellnessTheme, WellnessTheme())
        // The system notification center traps without an app bundle.
        .environment(\.restNotificationScheduler, NotificationScheduler(center: RecordingNotificationCenter()))
        .environment(\.locale, language.locale)
        .environment(\.layoutDirection, language.layoutDirection)
        .modelContainer(container)
    }
}

@MainActor
enum RenderHarness {
    static let size = CGSize(width: 390, height: 844)

    /// Hosts `content` off-screen with the harness's real stores, lays it out, lets pending
    /// main-actor work (`.task`, `.onAppear` loads) run, lays out again, and tears down.
    static func render<Content: View>(
        _ content: Content, in harness: StoreHarness, language: RenderLanguage,
        router: AppRouter = AppRouter(), capturesPixels: Bool = false, size: CGSize = size,
        whileShown: (@MainActor (NSView) async -> Void)? = nil
    ) async -> RenderOutcome {
        let clock = ContinuousClock()
        let start = clock.now
        let root = RenderRoot(
            content: content, harness: harness, router: router, language: language,
            container: harness.data.modelContainer)
        let host = NSHostingView(rootView: root)
        host.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        let firstLayout = clock.now - start

        // Settled = two consecutive polls with the same fitting size. `eventually` yields
        // to the main actor between polls, which is what lets `.task` bodies run.
        var last: CGSize?
        var stable = 0
        _ = await eventually(timeout: .seconds(3)) {
            RunLoop.main.run(mode: .default, before: .distantPast)
            host.layoutSubtreeIfNeeded()
            let now = host.fittingSize
            stable = (now == last) ? stable + 1 : 0
            last = now
            return stable >= 1
        }
        host.layoutSubtreeIfNeeded()
        let settled = clock.now - start
        if let whileShown { await whileShown(host) }

        var outcome = RenderOutcome(fittingSize: host.fittingSize, distinctColors: distinctColors(in: host))
        outcome.firstLayout = firstLayout
        outcome.settled = settled
        if capturesPixels { outcome.pixelRows = pixelRows(of: host) }
        window.contentView = nil
        window.close()
        return outcome
    }

    /// Lets pending main-actor work run and lays out again, a few times.
    static func settle(_ host: NSView) async {
        for _ in 0..<5 {
            spin(host)
            await Task.yield()
        }
    }

    private static func spin(_ host: NSView) {
        RunLoop.main.run(mode: .default, before: .distantPast)
        host.layoutSubtreeIfNeeded()
    }

    /// The scroll views under `view`, outermost first.
    static func scrollViews(in view: NSView) -> [NSScrollView] {
        (view as? NSScrollView).map { [$0] } ?? [] + view.subviews.flatMap(scrollViews(in:))
    }

    /// The hosting view drawn into a bitmap, row by row.
    private static func pixelRows(of host: NSView) -> [[UInt8]] {
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return [] }
        host.cacheDisplay(in: host.bounds, to: rep)
        guard let data = rep.bitmapData else { return [] }
        return (0..<rep.pixelsHigh).map { y in
            Array(UnsafeBufferPointer(start: data + y * rep.bytesPerRow, count: rep.bytesPerRow))
        }
    }

    /// Draws the hosting view into a bitmap and counts how many distinct colours it holds
    /// (sampled), so a blank or collapsed view is told apart from a drawn one.
    private static func distinctColors(in host: NSView) -> Int {
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return 0 }
        host.cacheDisplay(in: host.bounds, to: rep)
        guard let data = rep.bitmapData else { return 0 }
        let bytesPerPixel = max(rep.bitsPerPixel / 8, 1)
        var seen = Set<UInt32>()
        var offset = 0
        let total = rep.bytesPerRow * rep.pixelsHigh
        while offset + bytesPerPixel <= total, seen.count < 8 {
            var pixel: UInt32 = 0
            for k in 0..<min(bytesPerPixel, 4) { pixel = (pixel << 8) | UInt32(data[offset + k]) }
            seen.insert(pixel)
            offset += bytesPerPixel * 5
        }
        return seen.count
    }
}
#endif
