#if canImport(AppKit)
import AppKit
import SwiftUI
import Testing
import WellnessServices
@testable import WellnessWidgetsUI

/// On a dark theme surface in light mode, a Home widget's `.primary` and `.secondary`
/// text actually draw light (the three-level foreground style reaches them).
@Suite("Theme surface text — drawn")
@MainActor
struct ThemeSurfaceTextRenderTests {
    /// The brightest pixel drawn, 0...255.
    private func brightest(_ view: some View) -> Int {
        let host = NSHostingView(rootView: view.environment(\.colorScheme, .light))
        host.frame = NSRect(x: 0, y: 0, width: 200, height: 60)
        host.layoutSubtreeIfNeeded()
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return -1 }
        host.cacheDisplay(in: host.bounds, to: rep)
        var best = 0
        for x in stride(from: 0, to: rep.pixelsWide, by: 1) {
            for y in stride(from: 0, to: rep.pixelsHigh, by: 1) {
                guard let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                best = max(best, Int(min(c.redComponent, c.greenComponent, c.blueComponent) * 255))
            }
        }
        return best
    }

    private func sample(_ style: HierarchicalShapeStyle, surface: ThemeSurfaceHex?) -> some View {
        Text(verbatim: "███████").font(.system(size: 30)).foregroundStyle(style)
            .themeSurfaceText(surface)
            .frame(width: 200, height: 60)
            .background(Color(red: 0.08, green: 0.1, blue: 0.2))
    }

    @Test("light text on a dark surface; unchanged without a theme surface")
    func drawn() {
        let navy = ThemeSurfaceHex(light: "141A33", dark: nil)
        #expect(brightest(sample(.primary, surface: navy)) > 230)
        #expect(brightest(sample(.secondary, surface: navy)) > 150)
        // Classic (no surface): the system's black label, so nothing light is drawn.
        #expect(brightest(sample(.primary, surface: nil)) < 120)
    }
}
#endif
