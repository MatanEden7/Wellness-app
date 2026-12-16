#if canImport(AppKit)
import AppKit
import Foundation
import SwiftUI
import Testing
import WellnessModels
import WellnessServices
import WellnessTestSupport
@testable import WellnessWidgetsUI

/// Every Home widget (F6 §25), in every width, filled (the widest numbers), on day one
/// and empty, in Hebrew right-to-left and English, light and dark: it draws and keeps
/// exactly its slot's height (each layout falls back to a shorter form instead of
/// growing or clipping), and at accessibility text sizes it switches to growing (the
/// height is no longer fixed). macOS doesn't enlarge text with Dynamic Type, so whether
/// large text is cut off is `HomeWidgetTextSizeTests`' job, not this suite's.
@Suite("Home widget fit", .serialized)
@MainActor
struct HomeWidgetFitTests {

    enum State: String, CaseIterable, Sendable { case filled, firstDay, empty }

    struct Case: Sendable, CustomTestStringConvertible {
        let kind: HomeCardKind
        let state: State
        let language: RenderLanguage
        let dark: Bool
        var testDescription: String {
            "\(kind.rawValue) · \(state.rawValue) · \(language.testDescription)\(dark ? " · dark" : "")"
        }

        static var all: [Case] {
            HomeCardKind.allCases.filter { !$0.isCombined }.flatMap { kind in
                State.allCases.flatMap { state in
                    RenderLanguage.allCases.flatMap { language in
                        [false, true].map { Case(kind: kind, state: state, language: language, dark: $0) }
                    }
                }
            }
        }
    }

    /// The width of a Home row on a 390pt iPhone, less the screen's 16pt margins.
    static let rowWidth: CGFloat = 390 - 32

    static func width(_ w: HomeWidgetWidth) -> CGFloat {
        let n = CGFloat(w.rawValue)
        return (rowWidth - (n - 1) * HomeWidgetMetrics.rowSpacing) / n
    }

    @Test("Every widget fits its height at every width", arguments: Case.all)
    func fits(_ c: Case) {
        let reading = HomeWidgetReading.make(c.kind, Self.inputs(c.state))
        for (width, big) in [(HomeWidgetWidth.third, false), (.half, false), (.full, false), (.full, true)] {
            let view = HomeWidgetView(kind: c.kind, reading: reading, width: width, big: big)
                .frame(width: Self.width(width))
                .fixedSize(horizontal: false, vertical: true)
                .environment(\.locale, c.language.locale)
                .environment(\.layoutDirection, c.language.layoutDirection)
                .environment(\.colorScheme, c.dark ? .dark : .light)
            let (size, colors) = Self.host(view)
            let expected = big ? HomeWidgetMetrics.bigHeight : HomeWidgetMetrics.regularHeight
            #expect(abs(size.height - expected) < 0.5,
                    "\(width) \(big ? "big" : "") is \(size.height)pt tall, not \(expected)pt")
            #expect(colors > 1, "\(width) \(big ? "big" : "") drew nothing")
            // Only the switch to growing: the Mac draws the same text size here.
            let (grown, _) = Self.host(view.dynamicTypeSize(.accessibility2))
            #expect(grown.height >= expected - 0.5, "\(width) shrank at accessibility sizes")
        }
    }

    @Test("Every widget's Lock Screen forms draw, filled and empty", arguments: HomeCardKind.allCases.filter { !$0.isCombined })
    func accessory(_ kind: HomeCardKind) {
        for state in State.allCases {
            let reading = HomeWidgetReading.make(kind, Self.inputs(state))
            for (style, size) in [(HomeWidgetAccessoryStyle.circular, CGSize(width: 72, height: 72)),
                                  (.rectangular, CGSize(width: 172, height: 76)), (.inline, CGSize(width: 260, height: 20))] {
                let view = HomeWidgetAccessoryView(kind: kind, reading: reading, style: style)
                    .frame(width: size.width, height: size.height)
                    .environment(\.locale, Locale(identifier: "he"))
                    .environment(\.layoutDirection, .rightToLeft)
                let (_, colors) = Self.host(view)
                #expect(colors > 1, "\(style) \(state) drew nothing")
            }
            #expect(!HomeWidgetAccessoryView(kind: kind, reading: reading, style: .inline).inlineText.isEmpty)
        }
    }

    @Test("Inside WidgetKit a widget fills the system's size (small, medium, large)", arguments: HomeCardKind.allCases.filter { !$0.isCombined })
    func widgetKitHost(_ kind: HomeCardKind) {
        let reading = HomeWidgetReading.make(kind, Self.inputs(.filled))
        for (width, big, size) in [(HomeWidgetWidth.half, false, CGSize(width: 170, height: 170)),
                                   (.full, false, CGSize(width: 364, height: 170)),
                                   (.full, true, CGSize(width: 364, height: 382))] {
            let view = HomeWidgetView(kind: kind, reading: reading, width: width, big: big)
                .environment(\.homeWidgetIsWidgetKitHost, true)
                .frame(width: size.width, height: size.height)
                .environment(\.locale, Locale(identifier: "he"))
                .environment(\.layoutDirection, .rightToLeft)
            let (hosted, colors) = Self.host(view)
            #expect(hosted == size)
            #expect(colors > 1, "\(width) drew nothing")
        }
    }

    @Test("The calories & macros widget fits regular and big, in the app and in WidgetKit", arguments: State.allCases)
    func nutrition(_ state: State) {
        let reading = HomeNutritionReading.make(Self.inputs(state))
        // A first day (nothing eaten all week) is a prompt too, not "0 of 2,100".
        #expect((reading.empty != nil) == (state != .filled))
        for language in RenderLanguage.allCases {
            for big in [false, true] {
                let slot = HomeNutritionWidgetView(reading: reading, big: big)
                    .frame(width: Self.rowWidth)
                    .fixedSize(horizontal: false, vertical: true)
                    .environment(\.locale, language.locale)
                    .environment(\.layoutDirection, language.layoutDirection)
                let (size, colors) = Self.host(slot)
                let expected = big ? HomeWidgetMetrics.bigHeight : HomeWidgetMetrics.regularHeight
                #expect(abs(size.height - expected) < 0.5, "\(big) is \(size.height)pt")
                #expect(colors > 1)
                let widget = CGSize(width: 364, height: big ? 382 : 170)
                let hosted = HomeNutritionWidgetView(reading: reading, big: big)
                    .environment(\.homeWidgetIsWidgetKitHost, true)
                    .frame(width: widget.width, height: widget.height)
                    .environment(\.locale, language.locale)
                    .environment(\.layoutDirection, language.layoutDirection)
                #expect(Self.host(hosted).0 == widget)
            }
        }
    }

    @Test("Edit mode's remove badge reaches only into the padding of widgets and original cards")
    func removeBadge() {
        let originalCardPadding: CGFloat = 16   // `.padding()` around every original card
        let tightest = min(HomeWidgetWidth.allCases.map(HomeWidgetMetrics.padding).min() ?? 0, originalCardPadding)
        #expect(HomeWidgetMetrics.removeBadgeReach <= tightest)
    }

    @Test("The jiggle never swings a tall card's corner more than its reach", arguments: [60.0, 112, 236, 400, 900, 2_000])
    func jiggle(_ height: Double) {
        let degrees = HomeWidgetMetrics.jiggleDegrees(height: height)
        #expect(degrees > 0 && degrees <= HomeWidgetMetrics.jiggleDegrees)
        let swing = height / 2 * sin(degrees * .pi / 180)
        #expect(swing <= HomeWidgetMetrics.jiggleReach + 0.001)
        if height <= 236 { #expect(degrees == HomeWidgetMetrics.jiggleDegrees) }   // widgets keep the full jiggle
    }

    @Test("A widget's button in the corner never pushes its value out: still the slot's height")
    func cornerButton() {
        for kind in [HomeCardKind.water, .fasting] {
            for state in State.allCases {
                let reading = HomeWidgetReading.make(kind, Self.inputs(state))
                for width in HomeWidgetWidth.allCases {
                    let view = HomeWidgetView(kind: kind, reading: reading, width: width, accessoryInCorner: true) {
                        Circle().frame(width: 30, height: 30)
                    }
                    .frame(width: Self.width(width))
                    .fixedSize(horizontal: false, vertical: true)
                    .environment(\.locale, Locale(identifier: "he"))
                    .environment(\.layoutDirection, .rightToLeft)
                    #expect(abs(Self.host(view).0.height - HomeWidgetMetrics.regularHeight) < 0.5, "\(kind) \(width) \(state)")
                }
            }
        }
    }

    @Test("Empty number widgets keep their dash; text widgets only say why")
    func emptyDash() {
        #expect(HomeWidgetView<EmptyView>.showsDash(.calories))
        #expect(HomeWidgetView<EmptyView>.showsDash(.steps))
        #expect(!HomeWidgetView<EmptyView>.showsDash(.insights))
        #expect(!HomeWidgetView<EmptyView>.showsDash(.nextWorkout))
    }

    // MARK: - Inputs

    /// The inputs' moment; a running fast's timer is frozen here when drawn, so what
    /// the tests measure never depends on the wall clock.
    static let now = Date(timeIntervalSince1970: 1_781_870_400)

    /// `filled`: large numbers (the widest Hebrew a widget meets); `firstDay`: a
    /// profile and goals, nothing logged; `empty`: no profile at all.
    static func inputs(_ state: State) -> HomeWidgetInputs {
        switch state {
        case .empty:
            return HomeWidgetInputs(now: now)
        case .firstDay:
            return HomeWidgetInputs(
                now: now, hasProfile: true, kcalGoal: 2100, proteinGoal: 130, carbsGoal: 230, fatGoal: 65,
                waterGlasses: 0, waterGoal: 8, healthConnected: true)
        case .filled:
            return HomeWidgetInputs(
                now: now, isWeek: true, hasProfile: true, kcal: 14_872, protein: 1_082, carbs: 1_651, fat: 438,
                kcalGoal: 14_700, proteinGoal: 910, carbsGoal: 1_610, fatGoal: 455,
                dailyKcal: [1850, 2240, 1990, 2050, 1720, 2130, 2892],
                dailyProtein: [110, 125, 98, 132, 101, 120, 396],
                dailyCarbs: [210, 240, 190, 220, 170, 230, 391], dailyFat: [60, 72, 55, 64, 50, 66, 71],
                waterGlasses: 12, waterGoal: 12, dailyWater: [6, 8, 7, 8, 5, 7, 12],
                nextWorkout: WidgetEvent(id: "w", title: "רגליים, ישבן וגב תחתון — אימון כוח מלא",
                                         type: "workout", scheduledAt: now.addingTimeInterval(5 * 3600)),
                todayDone: 12, todayPlanned: 14,
                fastStartedAt: now.addingTimeInterval(-(23 * 3600 + 59 * 60)), fastTargetMinutes: 72 * 60,
                sessions: 14, dailySessions: [2, 2, 2, 2, 2, 2, 2], streak: 365,
                sleepHours: 10.9, dailySleep: [6.8, 7.2, 7.9, 6.5, 7.1, 8.2, 10.9], sleepGoalHours: 8,
                lastNightStart: now.addingTimeInterval(-14 * 3600), lastNightEnd: now.addingTimeInterval(-3.1 * 3600),
                weightKg: 148.8, weightSeries: [152.6, 151.3, 150.4, 150.0, 149.8, 149.6, 148.8],
                healthConnected: true, steps: 123_456, activeKcal: 2_412, heartRate: 188,
                insight: "בשבועות שבהם ישנתם יותר משבע שעות בממוצע, אכלתם פחות מתוקים בערב ושקלתם פחות בסוף השבוע")
        }
    }

    // MARK: - Hosting

    private static func host(_ view: some View) -> (CGSize, Int) {
        let host = NSHostingView(rootView: view.environment(\.homeWidgetTimerPause, now))
        host.frame = NSRect(origin: .zero, size: host.fittingSize)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        let size = host.fittingSize
        var colors = Set<UInt32>()
        if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
            host.cacheDisplay(in: host.bounds, to: rep)
            if let data = rep.bitmapData {
                let step = max(rep.bitsPerPixel / 8, 1) * 7
                var offset = 0
                while offset + 4 <= rep.bytesPerRow * rep.pixelsHigh, colors.count < 4 {
                    colors.insert(data.advanced(by: offset).withMemoryRebound(to: UInt32.self, capacity: 1) { $0.pointee })
                    offset += step
                }
            }
        }
        window.contentView = nil
        window.close()
        return (size, colors.count)
    }
}
#endif
