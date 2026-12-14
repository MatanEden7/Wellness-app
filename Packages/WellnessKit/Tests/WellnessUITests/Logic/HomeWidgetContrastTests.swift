import Foundation
import Testing
@testable import WellnessWidgetsUI

/// Home widget text (§25) reads at WCAG AA (4.5:1) in light and dark mode over the
/// standard widget fill (`.fill.tertiary`) on every page background Home uses. Colours
/// are iOS's documented values: tertiarySystemFill is (118, 118, 128) at 12% light /
/// 24% dark; label is black / white.
@Suite("Home widgets — text contrast")
struct HomeWidgetContrastTests {
    typealias RGB = (Double, Double, Double)

    static func luminance(_ c: RGB) -> Double {
        func lin(_ v: Double) -> Double {
            let s = v / 255
            return s <= 0.03928 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * lin(c.0) + 0.7152 * lin(c.1) + 0.0722 * lin(c.2)
    }

    static func contrast(_ a: RGB, _ b: RGB) -> Double {
        let (la, lb) = (luminance(a), luminance(b))
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    static func over(_ fg: RGB, alpha: Double, _ bg: RGB) -> RGB {
        (alpha * fg.0 + (1 - alpha) * bg.0, alpha * fg.1 + (1 - alpha) * bg.1, alpha * fg.2 + (1 - alpha) * bg.2)
    }

    static func rgb(_ c: HomeWidgetTextColor.RGB) -> RGB { (c.red, c.green, c.blue) }

    static let fill: RGB = (118, 118, 128)
    /// systemBackground and systemGroupedBackground.
    static let lightPages: [RGB] = [(255, 255, 255), (242, 242, 247)]
    /// systemBackground, secondary and tertiary system backgrounds.
    static let darkPages: [RGB] = [(0, 0, 0), (28, 28, 30), (44, 44, 46)]

    @Test("light mode: values and second text over the widget fill reach 4.5:1")
    func light() {
        for page in Self.lightPages {
            let background = Self.over(Self.fill, alpha: 0.12, page)
            #expect(Self.contrast((0, 0, 0), background) >= 4.5)
            #expect(Self.contrast(Self.rgb(HomeWidgetTextColor.secondaryLight), background) >= 4.5, "\(page)")
        }
    }

    @Test("dark mode: values and second text over the widget fill reach 4.5:1")
    func dark() {
        for page in Self.darkPages {
            let background = Self.over(Self.fill, alpha: 0.24, page)
            #expect(Self.contrast((255, 255, 255), background) >= 4.5)
            #expect(Self.contrast(Self.rgb(HomeWidgetTextColor.secondaryDark), background) >= 4.5, "\(page)")
        }
    }

    @Test("the system's 60% secondary would not: why the widgets have their own")
    func systemSecondaryFails() {
        let background = Self.over(Self.fill, alpha: 0.12, (242, 242, 247))
        let systemSecondary = Self.over((60, 60, 67), alpha: 0.6, background)
        #expect(Self.contrast(systemSecondary, background) < 4.5)
    }
}
