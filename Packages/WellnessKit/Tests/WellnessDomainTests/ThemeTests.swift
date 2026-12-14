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

/// Cards and Home widgets on a theme's own surface (Pro theme editor) pick black or
/// white text, and a softer second level, from the surface itself: 4.5:1 on every
/// preset and on any colour a user can pick.
@Suite("Theme — text on a theme's surface")
struct ThemeSurfaceTextTests {
    private func check(_ surface: String, _ note: String) {
        guard let text = ThemeReadability.text(onSurface: surface) else {
            Issue.record("no text colours for \(surface)")
            return
        }
        #expect((ThemeHex.contrast(text.primary, surface) ?? 0) >= ThemeReadability.minimumTextContrast, "\(note) \(surface)")
        #expect((ThemeHex.contrast(text.secondary, surface) ?? 0) >= ThemeReadability.minimumTextContrast, "\(note) \(surface)")
    }

    @Test("every preset's surface, light and dark")
    func presets() {
        var checked = 0
        for preset in ThemePreset.all {
            for (mode, colors) in [("light", preset.palette.light), ("dark", preset.palette.dark)] {
                if let surface = colors[.surface] { check(surface, "\(preset.id) \(mode)"); checked += 1 }
            }
        }
        #expect(checked > 0)
    }

    @Test("any colour: a fixed spread of pseudo-random surfaces and the extremes")
    func anyColour() {
        var seed: UInt64 = 0x5EED
        for _ in 0..<500 {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            let hex = String(format: "%06X", Int((seed >> 33) & 0xFFFFFF))
            check(hex, "random")
        }
        for hex in ["000000", "FFFFFF", "777777", "808080", "FF0000", "00FF00", "0000FF", "FFFF00", "767676"] {
            check(hex, "extreme")
        }
    }

    @Test("dark surfaces get white text, light ones black; the second level is softer")
    func direction() {
        #expect(ThemeReadability.text(onSurface: "1C1C1E")?.primary == "FFFFFF")
        #expect(ThemeReadability.text(onSurface: "F2F2F7")?.primary == "000000")
        let navy = ThemeReadability.text(onSurface: "1A2B4C")
        #expect(navy?.secondary != navy?.primary)
        #expect(ThemeReadability.text(onSurface: "nope") == nil)
    }
}
