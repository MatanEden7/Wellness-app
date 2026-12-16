#if canImport(AppKit)
import AppKit
import Foundation
import SwiftUI
import Testing
import WellnessModels
import WellnessServices
import WellnessWidgetsUI
@testable import WellnessExtensionUI

/// The widget extension's own layouts (WellnessExtensionUI): favourite meals, StandBy
/// "Today" and a reading, the fasting, workout and sleep Live Activities (Lock Screen and
/// Watch) and their Dynamic Island regions. Hebrew right to left
/// with the extension's real Hebrew strings, default size and xxxLarge, iPhone SE and 16:
/// - nothing draws outside its frame (`HomeWidgetOverflowTests.overflow`);
/// - with ordinary names nothing is cut with "…" (`HomeWidgetTruncationTests.truncated`);
/// - with very long names only the names may be cut (meal, template, exercise and
///   workout names, after shrinking to 85%): every such truncation goes away when the
///   names are short again, and none is in a form that shows no name.
/// The frame shrinks to draw large text (macOS ignores Dynamic Type), so fixed point sizes
/// (big numerals, rings, the 44pt stop button) are scaled back by `metricScale`.
/// Controls (a symbol and a title the system draws) and the island's minimal region (a
/// symbol) are not audited here.
@Suite("Extension views — overflow and '…', Hebrew, long names", .serialized)
@MainActor
struct ExtensionViewAuditTests {
    static let now = Date(timeIntervalSince1970: 1_781_870_400)
    /// Timers (`Text(timerInterval:)`, the fast ring) and the Live Activities' phases read
    /// the real clock: their dates hang off it, or a 15-hour fast draws as 4,000 hours.
    static let clock = Date() // hygiene:allow(wall-clock) timer texts render against the system clock
    static let typeSizes: [DynamicTypeSize] = [.large, .xxxLarge]

    // MARK: Strings: the extension's catalog, built into a bundle

    /// `Widgets/Localizable.xcstrings` compiled to `he.lproj` / `en.lproj` strings files.
    static let strings: Bundle = stringsBundle(catalog: "Widgets/Localizable.xcstrings")

    /// A String Catalog of the repository (`catalog`, from the root) as a bundle of
    /// `he.lproj` / `en.lproj` strings files, for views that take their strings' bundle.
    static func stringsBundle(catalog path: String) -> Bundle {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let catalog = root.appendingPathComponent(path)
        let name = path.replacingOccurrences(of: "/", with: "-")
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(name)-\(ProcessInfo.processInfo.processIdentifier).bundle")
        // swiftlint:disable:next force_try
        let json = try! JSONSerialization.jsonObject(with: Data(contentsOf: catalog)) as! [String: Any]
        let entries = json["strings"] as? [String: Any] ?? [:]
        for language in ["he", "en"] {
            var lines: [String] = []
            for (key, value) in entries {
                let unit = ((value as? [String: Any])?["localizations"] as? [String: Any])?[language] as? [String: Any]
                guard let text = (unit?["stringUnit"] as? [String: Any])?["value"] as? String else { continue }
                lines.append("\"\(escape(key))\" = \"\(escape(text))\";")
            }
            let lproj = dir.appendingPathComponent("\(language).lproj")
            try? FileManager.default.createDirectory(at: lproj, withIntermediateDirectories: true)
            try? lines.joined(separator: "\n").write(to: lproj.appendingPathComponent("Localizable.strings"),
                                                     atomically: true, encoding: .utf8)
        }
        return Bundle(path: dir.path)!
    }

    private static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
    }

    @Test("the views read the extension's Hebrew strings")
    func hebrewStrings() {
        let key = Text("Favourite meals", bundle: Self.strings)
        let hebrew = Text(verbatim: "ארוחות מועדפות")
        func width(_ t: Text) -> CGFloat {
            NSHostingView(rootView: t.environment(\.locale, Locale(identifier: "he"))).fittingSize.width
        }
        #expect(abs(width(key) - width(hebrew)) < 0.5)
        #expect(Self.strings.localizedString(forKey: "Rest over", value: nil, table: nil).isEmpty == false)
    }

    // MARK: Cases

    static let shortNames = (meal: "חביתה", template: "רגליים", exercise: "סקוואט", workout: "ריצה")
    static let longNames = (meal: "סלט קינואה עם אבוקדו, עגבניות שרי, גבינת פטה ושמן זית",
                            template: "אימון כוח מלא לפלג גוף עליון ותחתון — שבוע 3",
                            exercise: "לחיצת חזה בשיפוע חיובי עם משקולות יד",
                            workout: "ריצת אינטרוולים בפארק הירקון עם חברים")

    struct Form { let name: String; let size: CGSize; let view: AnyView }

    static func snapshot(meal: String, workout: String, favorites: Int) -> WidgetSnapshot {
        WidgetSnapshot(
            todayKcal: 12_840, kcalGoal: 12_700, updatedAt: now, waterGlasses: 12, waterGoal: 14,
            nextWorkouts: [WidgetEvent(id: "w", title: workout, type: "workout", scheduledAt: now + 3600)],
            fasting: WidgetFasting(active: .init(startedAt: clock - 15 * 3600, targetMinutes: 20 * 60), nextTargetMinutes: 960),
            favoriteMeals: (0..<favorites).map { WidgetFavoriteMeal(id: "f\($0)", name: meal, kcal: 1_240) })
    }

    /// Every form at one phone's sizes, with `names`.
    static func forms(_ phone: HomeWidgetOverflowTests.Phone,
                      names: (meal: String, template: String, exercise: String, workout: String)) -> [Form] {
        var out: [Form] = []
        let full = snapshot(meal: names.meal, workout: names.workout, favorites: 5)
        let plus = { (_: WidgetFavoriteMeal) in Image(systemName: "plus.circle.fill").font(.title3) }
        for (label, snap) in [("favourites", full), ("no favourites", snapshot(meal: "", workout: "", favorites: 0)),
                              ("no snapshot", nil as WidgetSnapshot?)] {
            out.append(Form(name: "favourite meals medium \(label)", size: phone.medium,
                            view: AnyView(FavoriteMealsView(snapshot: snap, large: false, logButton: plus))))
            out.append(Form(name: "favourite meals large \(label)", size: phone.large,
                            view: AnyView(FavoriteMealsView(snapshot: snap, large: true, logButton: plus))))
        }
        // StandBy "Today": the next workout must be today and still ahead.
        out.append(Form(name: "standby today small", size: phone.small,
                        view: AnyView(TodayStandByView(snapshot: full, now: now, medium: false, fastingUnlocked: true))))
        out.append(Form(name: "standby today medium", size: phone.medium,
                        view: AnyView(TodayStandByView(snapshot: full, now: now, medium: true, fastingUnlocked: true))))
        out.append(Form(name: "standby today off", size: phone.small,
                        view: AnyView(TodayStandByView(snapshot: WidgetSnapshot(updatedAt: now, hiddenAreas: ["meals", "workouts"]),
                                                       now: now, medium: false, fastingUnlocked: false))))
        let titles: [HomeCardKind: String] = [.calories: "קלוריות", .water: "מים", .fasting: "טיימר צום",
                                              .weightStat: "משקל", .steps: "צעדים"]
        for kind in [HomeCardKind.calories, .water, .fasting, .weightStat, .steps] {
            var reading = HomeWidgetReading.make(kind, HomeWidgetFitTests.inputs(.filled))
            if reading.isRunningFast { reading.date = clock - 15 * 3600 }
            out.append(Form(name: "standby reading \(kind.rawValue)", size: phone.small,
                            view: AnyView(StandByReadingView(title: Text(verbatim: titles[kind]!), icon: HomeWidgetCopy.icon(kind),
                                                             accent: .orange, reading: reading, stale: true))))
        }
        // Live Activities: the Lock Screen banner (the screen less 12pt a side, up to 160pt
        // tall; the views pad themselves) and the Watch Smart Stack (41 mm).
        let lock = CGSize(width: phone.medium.width + 32 + 32 - 24, height: 160)
        let watch = CGSize(width: 162, height: 70)
        for (label, stale) in [("to goal", false), ("goal reached", true)] {
            let fast = { (small: Bool) in
                FastingActivityLayout(start: clock - 15 * 3600, targetMinutes: 20 * 60,
                                      targetEnd: clock + (stale ? -3600 : 5 * 3600),
                                      isStale: stale, small: small) {
                    StopStandIn()
                }
            }
            out.append(Form(name: "fasting lock \(label)", size: lock, view: AnyView(fast(false))))
            out.append(Form(name: "fasting watch \(label)", size: watch, view: AnyView(fast(true))))
        }
        let values = WorkoutActivityValues(templateName: names.template, startedAt: clock - 1800, exerciseName: names.exercise,
                                           currentSet: 12, totalSets: 24, restEndDate: clock + 95)
        let phases: [(String, WorkoutActivityPhase)] = [("resting", .resting(clock...(clock + 95))), ("working", .working),
                                                         ("rest over", .restOver), ("idle", .idle)]
        for (label, phase) in phases {
            out.append(Form(name: "workout lock \(label)", size: lock,
                            view: AnyView(WorkoutLiveActivityView(values: values, phase: phase).padding())))
            out.append(Form(name: "workout watch \(label)", size: watch,
                            view: AnyView(WorkoutWatchView(values: values, phase: phase))))
        }
        // Sleep: Lock Screen and Watch.
        out.append(Form(name: "sleep lock", size: lock, view: AnyView(SleepActivityLayout(start: clock - 7 * 3600, small: false))))
        out.append(Form(name: "sleep watch", size: watch, view: AnyView(SleepActivityLayout(start: clock - 7 * 3600, small: true))))
        // The Dynamic Island (iPhone 16; the SE has none). Region sizes are estimates of the
        // expanded island (371 wide): leading / trailing 90 × 52, centre 150 × 52, bottom
        // 330 × 56; a compact side 56 × 36.
        if phone.name == "16" {
            let side = CGSize(width: 90, height: 52), center = CGSize(width: 150, height: 52)
            let bottom = CGSize(width: 330, height: 56), compact = CGSize(width: 56, height: 36)
            for (label, reached) in [("to goal", false), ("goal reached", true)] {
                out.append(Form(name: "island fast centre \(label)", size: center,
                                view: AnyView(FastIslandCenter(start: clock - 15 * 3600, reached: reached))))
            }
            out.append(Form(name: "island fast trailing", size: side, view: AnyView(FastIslandTrailing(targetEnd: clock + 5 * 3600))))
            out.append(Form(name: "island fast compact", size: compact,
                            view: AnyView(IslandCompactTimer(range: (clock - 15 * 3600)...Date.distantFuture, countsDown: false, maxWidth: 56))))
            out.append(Form(name: "island workout leading", size: side, view: AnyView(WorkoutIslandLeading(templateName: names.template))))
            out.append(Form(name: "island workout trailing", size: side, view: AnyView(WorkoutIslandTrailing(values: values))))
            for (label, phase) in phases {
                out.append(Form(name: "island workout bottom \(label)", size: bottom,
                                view: AnyView(WorkoutIslandBottom(values: values, phase: phase))))
                out.append(Form(name: "island workout compact \(label)", size: compact,
                                view: AnyView(WorkoutIslandCompactTrailing(values: values, phase: phase))))
            }
            out.append(Form(name: "island sleep leading", size: side, view: AnyView(SleepTitle().font(.caption).lineLimit(1).minimumScaleFactor(0.7))))
            out.append(Form(name: "island sleep trailing", size: side,
                            view: AnyView(IslandCompactTimer(range: (clock - 7 * 3600)...Date.distantFuture, countsDown: false, maxWidth: 90).font(.caption.bold()))))
            out.append(Form(name: "island sleep bottom", size: bottom, view: AnyView(SleepIslandBottom(start: clock - 7 * 3600))))
            out.append(Form(name: "island sleep compact", size: compact,
                            view: AnyView(IslandCompactTimer(range: (clock - 7 * 3600)...Date.distantFuture, countsDown: false, maxWidth: 50))))
        }
        var untitled = values; untitled.templateName = ""
        out.append(Form(name: "workout lock no template", size: lock,
                        view: AnyView(WorkoutLiveActivityView(values: untitled, phase: .working).padding())))
        return out
    }

    /// The extension's Hebrew strings, and fixed point sizes kept at their iOS size while
    /// the frame shrinks for large text (`metricScale`).
    static func hebrew(_ view: AnyView, _ typeSize: DynamicTypeSize) -> some View {
        view.environment(\.extensionStrings, strings)
            .environment(\.metricScale, 1 / HomeWidgetOverflowTests.scale(typeSize))
            .environment(\.timerPause, clock)
    }

    /// The "Stop fast" button: 44 points whatever the text size.
    struct StopStandIn: View {
        @Environment(\.metricScale) private var metric
        var body: some View { Image(systemName: "stop.fill").frame(width: 44 * metric, height: 44 * metric) }
    }

    /// The truncation probe, twice: the two drawings it compares can fall either side of a
    /// running timer's tick, which changes the digits; a real "…" is there both times.
    static func cut(_ view: some View, size: CGSize, typeSize: DynamicTypeSize) -> String? {
        guard HomeWidgetTruncationTests.truncated(view, size: size, typeSize: typeSize) != nil else { return nil }
        return HomeWidgetTruncationTests.truncated(view, size: size, typeSize: typeSize)
    }

    // MARK: Audits

    @Test("nothing draws outside its frame, short or long names")
    func overflow() {
        var found: [String] = []
        for phone in HomeWidgetOverflowTests.phones {
            for names in [Self.shortNames, Self.longNames] {
                for form in Self.forms(phone, names: names) {
                    for typeSize in Self.typeSizes {
                        if let ink = HomeWidgetOverflowTests.overflow(Self.hebrew(form.view, typeSize), size: form.size, typeSize: typeSize) {
                            found.append("\(phone.name) \(form.name) \(typeSize)\(names.meal == Self.longNames.meal ? " long" : ""): \(ink)")
                        }
                    }
                }
            }
        }
        print("EXT-OVERFLOW \(found.count)\n\(found.joined(separator: "\n"))")
        #expect(found.isEmpty, "\(found.joined(separator: "\n"))")
    }

    @Test("ordinary names: no '…' anywhere; long names: only the names are cut")
    func truncation() {
        var fixed: [String] = [], byNames: [String] = []
        for phone in HomeWidgetOverflowTests.phones {
            let short = Self.forms(phone, names: Self.shortNames)
            let long = Self.forms(phone, names: Self.longNames)
            for typeSize in Self.typeSizes {
                for (s, l) in zip(short, long) {
                    let shortCut = Self.cut(Self.hebrew(s.view, typeSize), size: s.size, typeSize: typeSize)
                    if let band = shortCut { fixed.append("\(phone.name) \(s.name) \(typeSize): \(band)") }
                    if shortCut == nil,
                       let band = Self.cut(Self.hebrew(l.view, typeSize), size: l.size, typeSize: typeSize) {
                        byNames.append("\(phone.name) \(l.name) \(typeSize): \(band)")
                    }
                }
            }
        }
        print("EXT-TRUNCATION fixed text \(fixed.count)\n\(fixed.joined(separator: "\n"))\nlong names \(byNames.count)\n\(byNames.joined(separator: "\n"))")
        #expect(fixed.isEmpty, "fixed text cut with '…':\n\(fixed.joined(separator: "\n"))")
        // Only forms that show a name: the fasting forms and StandBy readings show none.
        let nameless = byNames.filter {
            $0.contains("fasting") || $0.contains("standby reading") || $0.contains("sleep") || $0.contains("island fast")
                || $0.contains("compact") || $0.contains("trailing")
        }
        #expect(nameless.isEmpty, "\(nameless)")
        #expect(!byNames.isEmpty, "the long names are long enough to be cut somewhere")
    }
}
#endif
