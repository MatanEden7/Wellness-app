import Foundation
import Testing
import WellnessServices
@testable import WellnessUI
@testable import WellnessWidgetsUI

/// Custom Home (F6): widget titles, units, captions and messages are looked up by a
/// key built at run time, which the source scanner can't see — so every one is
/// checked here, in the widgets' own catalog (`WellnessWidgetsUI`, shared with the
/// iOS widgets).
@Suite("Custom Home — copy")
struct HomeCardCopyTests {
    private static let widgetCatalog = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()   // Logic
        .deletingLastPathComponent()   // WellnessUITests
        .deletingLastPathComponent()   // Tests
        .deletingLastPathComponent()   // WellnessKit
        .appending(path: "Sources/WellnessWidgetsUI/Resources/Localizable.xcstrings")

    private func widgetStrings() throws -> [String: Any] {
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: Self.widgetCatalog)) as? [String: Any]
        return try #require(json?["strings"] as? [String: Any])
    }

    private func texts(_ key: String, _ lang: String, in strings: [String: Any]) -> [String] {
        SourceAudit.localization(strings[key], lang).map(SourceAudit.texts(of:)) ?? []
    }

    /// English and Hebrew both there, not blank, and the Hebrew really translated.
    private func translated(_ key: String, in strings: [String: Any]) -> Bool {
        let en = texts(key, "en", in: strings), he = texts(key, "he", in: strings)
        let filled = [en, he].allSatisfy { !$0.isEmpty && $0.allSatisfy { !$0.trimmingCharacters(in: .whitespaces).isEmpty } }
        return filled && en != he
    }

    private var allKeys: [String] {
        HomeCardKind.allCases.map(HomeWidgetCopy.titleKey)
            + [HomeWidgetUnit.kcal, .grams, .glasses, .hours, .kg, .steps, .bpm, .sessions, .days]
                .flatMap { [HomeWidgetCopy.unitKey($0, value: 1), HomeWidgetCopy.unitKey($0, value: 2)] }
                .compactMap { $0 }
            + [HomeWidgetCaption.today, .thisWeek, .remainingToday, .remainingThisWeek, .lastNight, .weekAverage,
               .latest, .inARow, .doneToday, .elapsed, .nextUp, .change30Days].map(HomeWidgetCopy.captionKey)
            + HomeWidgetEmpty.allCases.flatMap { empty in
                HomeCardKind.allCases.map { HomeWidgetCopy.emptyKey(empty, kind: $0) }
            }
            + ["widgetOfGoal %@", "widgetLeft %@", "widgetGoalReached"]
    }

    @Test("every widget title, unit, caption and message is in the widget catalog in English and Hebrew")
    func widgetCopy() throws {
        let strings = try widgetStrings()
        for key in allKeys { #expect(translated(key, in: strings), "\(key)") }
        for kind in HomeCardKind.allCases { #expect(!HomeWidgetCopy.icon(kind).isEmpty) }
    }

    @Test("the widget catalog has nothing unused, and every format argument matches across languages")
    func noStrays() throws {
        let strings = try widgetStrings()
        #expect(Set(strings.keys) == Set(allKeys))
        for key in strings.keys where key.contains("%") {
            #expect(texts(key, "he", in: strings).allSatisfy { $0.contains("%@") }, "\(key)")
        }
    }

    @Test("titles are distinct, so no two widgets read the same")
    func distinctTitles() {
        let titles = HomeCardKind.allCases.map(HomeWidgetCopy.titleKey)
        #expect(Set(titles).count == titles.count)
        #expect(HomeCardKind.allCases.allSatisfy { HomeCardCopy.title($0) == HomeWidgetCopy.title($0) })
    }

    @Test("units: no label for plain counts and the fast timer; singular for one")
    func units() {
        #expect(HomeWidgetCopy.unitKey(.events, value: 3) == nil)
        #expect(HomeWidgetCopy.unitKey(.duration, value: 3) == nil)
        #expect(HomeWidgetCopy.unitKey(.days, value: 1) == "widgetUnitDay")
        #expect(HomeWidgetCopy.unitKey(.days, value: 4) == "widgetUnitDays")
    }

    @Test("the edit-mode words are in the app catalog in both languages")
    func editCopy() throws {
        let strings = try SourceAudit.catalogStrings()
        for key in ["homeAddWidget", "homeWidgetBig", "homeWidgetRegular", "homeWidgetSize", "homeWidgetSettings",
                    "homeWidgetShowsRemaining", "homeWidgetShowsTrend", "homeGalleryAddHint", "proFeatureCustomHome"] {
            #expect(translated(key, in: strings), "\(key)")
        }
        let icons = ProFeature.allCases.map(ProFeatureCopy.icon)
        #expect(Set(icons).count == icons.count)
    }

    @Test("every VoiceOver action, the edit hint and the undo words are in both languages")
    func accessibilityCopy() throws {
        let strings = try SourceAudit.catalogStrings()
        for key in ["homeMoveUp", "homeMoveDown", "homeJoinRowAbove", "homeOwnRow", "homeRemoveCard",
                    "homeWidgetBig", "homeWidgetRegular", "homeWidgetSettings", "homeMoveToPage %@",
                    "homeEditCardHint", "homeUndo", "homeRemovedWidget %@", "homePages", "homePageOf %lld %lld",
                    "homeOnHome", "homeRenamePage", "homeDeletePage"] {
            #expect(translated(key, in: strings), "\(key)")
        }
    }

    @Test("the trend line spans its box, oldest on the left, and stays flat for a flat series")
    @MainActor func sparkline() {
        let points = HomeWidgetSparkline.points([1, 3, 2], in: CGSize(width: 100, height: 20))
        #expect(points.map(\.x) == [0, 50, 100])
        #expect(points[1].y < points[2].y && points[2].y < points[0].y)
        #expect(HomeWidgetSparkline.points([5, 5], in: CGSize(width: 10, height: 20)).allSatisfy { $0.y == 10 })
        #expect(HomeWidgetSparkline.points([5], in: CGSize(width: 10, height: 20)).isEmpty)
    }

    @Test("a workout's short name: before the dash or the first comma, else the whole name")
    func shortTitle() {
        #expect(HomeWidgetCopy.shortTitle("רגליים, ישבן וגב תחתון — אימון כוח מלא") == "רגליים")
        #expect(HomeWidgetCopy.shortTitle("גב ויד קדמית — כוח") == "גב ויד קדמית")
        #expect(HomeWidgetCopy.shortTitle("Push day – heavy") == "Push day")
        #expect(HomeWidgetCopy.shortTitle("אימון רגליים") == "אימון רגליים")
        #expect(HomeWidgetCopy.shortTitle(", leading comma") == ", leading comma")
    }

    @Test("every live timer in the shared widget views can be frozen (no wall clock in tests)")
    func freezableTimers() throws {
        // A live `style: .timer` ticks between a test's two draws: the truncation probe
        // saw that as a cut in 3 of 300 runs (2026-12-16). Timers go through
        // `homeWidgetElapsed(since:pause:)`, which the tests freeze.
        let folder = Self.widgetCatalog.deletingLastPathComponent().deletingLastPathComponent()
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
        #expect(!files.isEmpty)
        for file in files {
            let source = try String(contentsOf: file, encoding: .utf8)
            let live = source.components(separatedBy: "style: .timer").count - 1
            let allowed = file.lastPathComponent == "HomeWidgetCopy.swift" ? 1 : 0
            #expect(live == allowed, "\(file.lastPathComponent) draws a live timer directly")
        }
    }
}
