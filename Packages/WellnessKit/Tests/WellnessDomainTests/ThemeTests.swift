import Foundation
import Testing
import WellnessModels

@Suite("Advanced theme")
struct ThemeTests {
    @Test("every preset is readable in light and dark", arguments: ThemePreset.all)
    func presetsAreReadable(_ preset: ThemePreset) {
        for dark in [false, true] {
            let issues = ThemeReadability.issues(in: preset.palette.colors(dark: dark), dark: dark)
            #expect(issues.isEmpty, "\(preset.id) \(dark ? "dark" : "light"): \(issues)")
        }
    }

    // Classic uses system colours and has no surface token; `presetShape` pins that.
    @Test("category and macro colours stand out on the cards they're drawn on",
          arguments: ThemePreset.all.filter { $0.id != ThemePreset.classicId })
    func categoryColoursContrastWithSurface(_ preset: ThemePreset) throws {
        for dark in [false, true] {
            let colors = preset.palette.colors(dark: dark)
            let surface = try #require(colors[.surface], "\(preset.id) has no surface colour")
            for token in ThemeToken.allCases where token.group != .base {
                let c = ThemeHex.contrast(colors[token]!, surface)!
                #expect(c >= ThemeReadability.minimumAccentContrast,
                        "\(preset.id) \(dark ? "dark" : "light") \(token): \(c)")
            }
        }
    }

    @Test("presets are complete, ids unique, classic is all-default")
    func presetShape() {
        #expect(Set(ThemePreset.all.map(\.id)).count == ThemePreset.all.count)
        #expect(ThemePreset.classic.palette == .systemDefault)
        for preset in ThemePreset.all where preset.id != ThemePreset.classicId {
            for token in ThemeToken.allCases {
                #expect(preset.palette.light[token] != nil && preset.palette.dark[token] != nil, "\(preset.id) \(token)")
            }
        }
        #expect(Set(ThemePreset.all.map(\.style)) == Set(ThemePreset.Style.allCases))
    }

    @Test("palette round-trips through its stored form")
    func codable() {
        var palette = ThemePreset.all[1].palette
        palette.dark[.accent] = "#abcdef"
        #expect(palette.dark[.accent] == "ABCDEF")
        #expect(ThemePalette.decoded(palette.encoded()) == palette)
        #expect(ThemePalette.decoded("not json") == nil)
    }

    @Test("hex parsing and WCAG contrast")
    func contrastMath() {
        #expect(ThemeHex.normalized("#00ff00") == "00FF00")
        #expect(ThemeHex.normalized("12345") == nil)
        #expect(abs(ThemeHex.contrast("000000", "FFFFFF")! - 21) < 0.01)
        #expect(ThemeHex.hex(r: 1, g: 0.5, b: 0) == "FF8000")
        let bad = ThemeColors([.background: "333333", .accent: "3A3A3A"])
        #expect(ThemeReadability.issues(in: bad, dark: false).count == 2)
    }
}
