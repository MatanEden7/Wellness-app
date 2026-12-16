#if canImport(AppKit)
import AppKit
import Foundation
import SwiftUI
import Testing
import WellnessModels
@testable import WellnessWatchUI

/// The Watch app (hidden in the first release, `ReleaseScope.showsWatchApp`): its pages and
/// complications (WellnessWatchUI), drawn in Hebrew right to left with the Watch targets'
/// real Hebrew strings, on 41, 45 and 49 mm, ordinary and very long names, timers frozen:
/// - nothing draws outside its frame;
/// - with ordinary names nothing is cut with "…";
/// - with long names only the names may be cut, and only in a form that shows one.
/// Text sizes: watchOS body at the default size, xxxLarge and the largest accessibility
/// size (estimates: 16 / 20 / 30 pt on 41 mm, 17 / 21 / 32 pt on 45 and 49 mm); the
/// complications up to xxxLarge. The calories page scrolls, so it is checked across only.
/// Not drawn: the circular gauges (the Mac draws them at a fixed size) and the corner
/// (curved by watchOS).
@Suite("Watch views — overflow and '…', Hebrew, 41 / 45 / 49 mm", .serialized)
@MainActor
struct WatchViewAuditTests {
    static let clock = Date() // hygiene:allow(wall-clock) timer texts render against the system clock
    static let appStrings = ExtensionViewAuditTests.stringsBundle(catalog: "WellnessWatch/Localizable.xcstrings")
    static let faceStrings = ExtensionViewAuditTests.stringsBundle(catalog: "WellnessWatchWidgets/Localizable.xcstrings")

    struct Watch: Sendable {
        let name: String
        let page: CGSize, rectangular: CGSize, inline: CGSize
        /// watchOS body size at default, xxxLarge, largest.
        let body: [CGFloat]
    }
    /// Page content (the screen less its margins and the clock row) and complication
    /// sizes, in points: estimates from the screens (176 × 215, 198 × 242, 205 × 251).
    static let watches = [
        Watch(name: "41mm", page: CGSize(width: 162, height: 175), rectangular: CGSize(width: 165, height: 50),
              inline: CGSize(width: 120, height: 40), body: [16, 20, 30]),
        Watch(name: "45mm", page: CGSize(width: 184, height: 202), rectangular: CGSize(width: 178, height: 56),
              inline: CGSize(width: 135, height: 40), body: [17, 21, 32]),
        Watch(name: "49mm", page: CGSize(width: 191, height: 211), rectangular: CGSize(width: 187, height: 56),
              inline: CGSize(width: 140, height: 40), body: [17, 21, 32]),
    ]
    static let sizeNames = ["default", "xxxLarge", "largest"]

    static let shortNames = (meal: "חביתה", workout: "ריצה")
    static let longNames = (meal: "סלט קינואה עם אבוקדו, עגבניות שרי, גבינת פטה ושמן זית",
                            workout: "אימון כוח מלא לפלג גוף עליון ותחתון — שבוע 3")

    static func glance(meal: String, workout: String, stale: Bool = false, fasting: Bool = true) -> WatchGlance {
        WatchGlance(kcal: 12_840, kcalGoal: 12_700, water: 12, waterGoal: 14,
                    fastStartedAt: fasting ? clock - 15 * 3600 : nil, fastTargetMinutes: fasting ? 20 * 60 : nil,
                    nextWorkoutTitle: workout, nextWorkoutAt: clock + 3600,
                    updatedAt: stale ? clock - 7 * 3600 : clock - 600, fastNextTargetMinutes: 960,
                    favorites: (0..<3).map { WatchGlance.Favorite(id: "f\($0)", name: meal, kcal: 1_240) })
    }

    struct Form {
        let name: String
        let size: CGSize
        let view: AnyView
        let strings: Bundle
        var sizes = 3
        var macExtra: CGFloat = 0
        var scrolls = false
    }

    static func forms(_ watch: Watch, names: (meal: String, workout: String)) -> [Form] {
        var out: [Form] = []
        let send: (WatchAction.Kind) -> Void = { _ in }
        for (label, g) in [("fresh", glance(meal: names.meal, workout: names.workout)),
                           ("stale", glance(meal: names.meal, workout: names.workout, stale: true)),
                           ("not fasting", glance(meal: names.meal, workout: names.workout, fasting: false))] {
            out.append(Form(name: "page calories \(label)", size: CGSize(width: watch.page.width, height: 900),
                            view: AnyView(CaloriesPageContent(glance: g, now: clock, send: send)), strings: appStrings,
                            scrolls: true))
            out.append(Form(name: "page water \(label)", size: watch.page, view: AnyView(WaterPage(glance: g, send: send)),
                            strings: appStrings, macExtra: 16))
            out.append(Form(name: "page fast \(label)", size: watch.page, view: AnyView(FastPage(glance: g, send: send)),
                            strings: appStrings))
            out.append(Form(name: "page workout \(label)", size: watch.page, view: AnyView(WorkoutPage(glance: g)),
                            strings: appStrings))
            for kind in WatchGlanceKind.allCases {
                let extra: CGFloat = kind == .nextWorkout || (kind == .fast && label == "not fasting") ? 0 : 16
                out.append(Form(name: "rectangular \(kind.rawValue) \(label)", size: watch.rectangular,
                                view: AnyView(WatchGlanceView(kind: kind, glance: g, face: .rectangular, now: clock)),
                                strings: faceStrings, sizes: 2, macExtra: extra))
                out.append(Form(name: "inline \(kind.rawValue) \(label)", size: watch.inline,
                                view: AnyView(WatchGlanceView(kind: kind, glance: g, face: .inline, now: clock)),
                                strings: faceStrings, sizes: 2))
            }
        }
        for kind in WatchGlanceKind.allCases {
            out.append(Form(name: "rectangular \(kind.rawValue) no glance", size: watch.rectangular,
                            view: AnyView(WatchGlanceView(kind: kind, glance: nil, face: .rectangular, now: clock)),
                            strings: faceStrings, sizes: 2))
        }
        return out
    }

    /// The frame for `size` at body size `body` (macOS draws text at 13 pt and ignores
    /// Dynamic Type: the frame shrinks instead), passed through the iOS probes, which
    /// shrink by the iOS default (17 / 13) themselves.
    static func probeSize(_ size: CGSize, body: CGFloat) -> CGSize {
        CGSize(width: size.width * 17 / body, height: size.height * 17 / body)
    }

    static func hebrew(_ form: Form, body: CGFloat) -> some View {
        form.view
            .environment(\.watchStrings, form.strings)
            .environment(\.watchTimerPause, clock)
            .environment(\.watchMetricScale, body > 0 ? 13 / body : 1)
    }

    @Test("the views read the Watch targets' Hebrew strings")
    func hebrewStrings() {
        #expect(Self.appStrings.localizedString(forKey: "Stop fast", value: nil, table: nil).isEmpty == false)
        let face = WatchGlanceView(kind: .calories, glance: nil, face: .inline, now: Self.clock)
            .environment(\.watchStrings, Self.faceStrings)
        _ = face
        let he = Bundle(path: Self.faceStrings.path(forResource: "he", ofType: "lproj")!)!
        #expect(he.localizedString(forKey: "Not fasting", value: nil, table: nil) != "Not fasting")
    }

    @Test("nothing draws outside its frame")
    func overflow() {
        var found: [String] = []
        for watch in Self.watches {
            for names in [Self.shortNames, Self.longNames] {
                for form in Self.forms(watch, names: names) {
                    for i in 0..<form.sizes {
                        let size = Self.probeSize(form.size, body: watch.body[i])
                        if let ink = HomeWidgetOverflowTests.overflow(Self.hebrew(form, body: watch.body[i]), size: size, typeSize: .large,
                                                                       macExtra: form.macExtra),
                           !(form.scrolls && !ink.contains("left") && !ink.contains("right")) {
                            found.append("\(watch.name) \(form.name) \(Self.sizeNames[i])\(names.meal == Self.longNames.meal ? " long" : ""): \(ink)")
                        }
                    }
                }
            }
        }
        print("WATCH-OVERFLOW \(found.count)\n\(found.joined(separator: "\n"))")
        #expect(found.isEmpty, "\(found.joined(separator: "\n"))")
    }

    @Test("ordinary names: no '…'; long names: only the names are cut")
    func truncation() {
        var fixed: [String] = [], byNames: [String] = []
        for watch in Self.watches {
            for (s, l) in zip(Self.forms(watch, names: Self.shortNames), Self.forms(watch, names: Self.longNames)) {
                for i in 0..<s.sizes {
                    let size = Self.probeSize(s.size, body: watch.body[i])
                    let shortCut = HomeWidgetTruncationTests.truncated(Self.hebrew(s, body: watch.body[i]), size: size, typeSize: .large,
                                                                       macExtra: s.macExtra)
                    if let band = shortCut { fixed.append("\(watch.name) \(s.name) \(Self.sizeNames[i]): \(band)") }
                    if shortCut == nil, let band = HomeWidgetTruncationTests.truncated(
                        Self.hebrew(l, body: watch.body[i]), size: size, typeSize: .large, macExtra: l.macExtra) {
                        byNames.append("\(watch.name) \(l.name) \(Self.sizeNames[i]): \(band)")
                    }
                }
            }
        }
        print("WATCH-TRUNCATION fixed \(fixed.count)\n\(fixed.joined(separator: "\n"))\nlong names \(byNames.count)\n\(byNames.joined(separator: "\n"))")
        #expect(fixed.isEmpty, "fixed text cut with '…':\n\(fixed.joined(separator: "\n"))")
        let nameless = byNames.filter { !$0.contains("calories") && !$0.contains("workout") && !$0.contains("nextWorkout") }
        #expect(nameless.isEmpty, "\(nameless)")
    }
}
#endif
