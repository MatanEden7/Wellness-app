import SwiftUI
import WellnessModels
import WidgetKit
import WellnessServices

// Names, icons, colours and words of the Home widgets (F6 §25), in this module's own
// catalog so the WidgetKit extension gets them too.

/// A widget's title, icon and words.
public enum HomeWidgetCopy {
    public static func titleKey(_ kind: HomeCardKind) -> String {
        switch kind {
        case .calories: "widgetCalories"
        case .protein: "widgetProtein"
        case .carbs: "widgetCarbs"
        case .fat: "widgetFat"
        case .water: "widgetWater"
        case .todaySchedule: "widgetTodaySchedule"
        case .nextWorkout: "widgetNextWorkout"
        case .fasting: "widgetFasting"
        case .workoutsStat: "widgetWorkouts"
        case .streak: "widgetStreak"
        case .sleepStat: "widgetSleep"
        case .lastNightSleep: "widgetLastNight"
        case .weightStat: "widgetWeight"
        case .weightTrend: "widgetWeightTrend"
        case .steps: "widgetSteps"
        case .activeEnergy: "widgetActiveEnergy"
        case .heartRate: "widgetHeartRate"
        case .insights: "widgetInsights"
        case .quickLog: "widgetQuickLog"
        case .nutrition: "widgetNutrition"
        case .schedule: "widgetSchedule"
        case .quickStats: "widgetQuickStats"
        case .health: "widgetHealth"
        case .macroRings: "widgetMacroRings"
        case .waterCard: "widgetWaterCard"
        case .fastingCard: "widgetFastingCard"
        case .insightsCard: "widgetInsightsCard"
        }
    }

    public static func title(_ kind: HomeCardKind) -> String {
        String(localized: String.LocalizationValue(titleKey(kind)), bundle: .module)
    }

    public static func icon(_ kind: HomeCardKind) -> String {
        switch kind {
        case .calories: "fork.knife"
        case .protein: "fish.fill"
        case .carbs: "leaf.fill"
        case .fat: "drop.halffull"
        case .water: "drop.fill"
        case .todaySchedule: "checklist"
        case .nextWorkout: "figure.strengthtraining.traditional"
        case .fasting: "timer"
        case .workoutsStat: "dumbbell.fill"
        case .streak: "flame.fill"
        case .sleepStat: "moon.zzz.fill"
        case .lastNightSleep: "bed.double.fill"
        case .weightStat: "scalemass.fill"
        case .weightTrend: "chart.line.uptrend.xyaxis"
        case .steps: "figure.walk"
        case .activeEnergy: "bolt.fill"
        case .heartRate: "heart.fill"
        case .insights: "lightbulb.fill"
        case .quickLog: "plus.circle.fill"
        case .nutrition: "fork.knife.circle"
        case .schedule: "calendar"
        case .quickStats: "square.grid.3x1.below.line.grid.1x2"
        case .health: "heart.text.square"
        case .macroRings: "circle.circle"
        case .waterCard: "drop.circle"
        case .fastingCard: "timer.circle"
        case .insightsCard: "lightbulb.circle"
        }
    }

    /// The unit's label after `value` (singular for one); nil for units shown without one.
    public static func unitKey(_ unit: HomeWidgetUnit, value: Double?) -> String? {
        let one = value == 1
        switch unit {
        case .kcal: return "widgetUnitKcal"
        case .grams: return "widgetUnitGrams"
        case .glasses: return one ? "widgetUnitGlass" : "widgetUnitGlasses"
        case .hours: return one ? "widgetUnitHour" : "widgetUnitHours"
        case .kg: return "widgetUnitKg"
        case .steps: return one ? "widgetUnitStep" : "widgetUnitSteps"
        case .bpm: return "widgetUnitBpm"
        case .sessions: return one ? "widgetUnitSession" : "widgetUnitSessions"
        case .days: return one ? "widgetUnitDay" : "widgetUnitDays"
        case .events, .duration, .none: return nil
        }
    }

    public static func unit(_ unit: HomeWidgetUnit, value: Double?) -> String? {
        unitKey(unit, value: value).map { String(localized: String.LocalizationValue($0), bundle: .module) }
    }

    public static func captionKey(_ caption: HomeWidgetCaption) -> String {
        switch caption {
        case .today: "widgetCaptionToday"
        case .thisWeek: "widgetCaptionThisWeek"
        case .remainingToday: "widgetCaptionRemainingToday"
        case .remainingThisWeek: "widgetCaptionRemainingThisWeek"
        case .lastNight: "widgetCaptionLastNight"
        case .weekAverage: "widgetCaptionWeekAverage"
        case .latest: "widgetCaptionLatest"
        case .inARow: "widgetCaptionInARow"
        case .doneToday: "widgetCaptionDoneToday"
        case .elapsed: "widgetCaptionElapsed"
        case .nextUp: "widgetCaptionNextUp"
        case .change30Days: "widgetCaptionLast30Days"
        }
    }

    public static func caption(_ caption: HomeWidgetCaption) -> String {
        String(localized: String.LocalizationValue(captionKey(caption)), bundle: .module)
    }

    public static func emptyKey(_ empty: HomeWidgetEmpty) -> String {
        switch empty {
        case .noProfile: "widgetEmptyNoProfile"
        case .noData: "widgetEmptyNoData"
        case .connectHealth: "widgetEmptyConnectHealth"
        case .nothingPlanned: "widgetEmptyNothingPlanned"
        case .notFasting: "widgetEmptyNotFasting"
        case .noWeighIns: "widgetEmptyNoWeighIns"
        case .nothingEaten: "widgetEmptyNothingEaten"
        case .noWorkouts: "widgetEmptyNoWorkouts"
        case .noStreak: "widgetEmptyNoStreak"
        }
    }

    /// The message for `kind`'s empty state: the one next action where there is one
    /// ("רשמו את השינה של הלילה"), else why there's nothing to show.
    public static func emptyKey(_ empty: HomeWidgetEmpty, kind: HomeCardKind) -> String {
        switch (kind, empty) {
        case (.nextWorkout, .nothingPlanned): "widgetEmptyPlanWorkout"
        case (.todaySchedule, .nothingPlanned): "widgetEmptyNothingToday"
        case (.sleepStat, .noData), (.lastNightSleep, .noData): "widgetEmptySleep"
        case (.weightStat, .noData): "widgetEmptyWeight"
        case (.water, .noData): "widgetEmptyWater"
        case (.insights, .noData): "widgetEmptyInsights"
        case (.steps, .noData), (.activeEnergy, .noData), (.heartRate, .noData): "widgetEmptyHealthNoData"
        default: emptyKey(empty)
        }
    }

    /// A workout's short name for a small widget: the part before " — " or the first
    /// comma ("רגליים, ישבן וגב תחתון — אימון כוח מלא" → "רגליים"); the whole name when
    /// it has neither, or the part would be empty.
    public static func shortTitle(_ title: String) -> String {
        let cuts = [" — ", " – ", ","].compactMap { title.range(of: $0)?.lowerBound }
        guard let cut = cuts.min() else { return title }
        let head = title[..<cut].trimmingCharacters(in: .whitespaces)
        return head.isEmpty ? title : head
    }

    public static func emptyMessage(_ empty: HomeWidgetEmpty) -> String {
        String(localized: String.LocalizationValue(emptyKey(empty)), bundle: .module)
    }

    public static func emptyMessage(_ empty: HomeWidgetEmpty, kind: HomeCardKind) -> String {
        String(localized: String.LocalizationValue(emptyKey(empty, kind: kind)), bundle: .module)
    }
}

/// The colours of the widgets: the container and one accent per category. The app
/// passes its theme in (`\.homeWidgetPalette`); the WidgetKit extension uses the default.
public struct HomeWidgetPalette {
    public var background: AnyShapeStyle
    public var accents: [HomeWidgetCategory: Color]
    /// The theme's own surface ("RRGGBB", light and dark), when the background is one:
    /// text then takes its colours from it (`ThemeSurfaceText`). nil = the system fill.
    public var surfaceHex: ThemeSurfaceHex?

    public init(background: some ShapeStyle, accents: [HomeWidgetCategory: Color] = [:],
                surfaceHex: ThemeSurfaceHex? = nil) {
        self.background = AnyShapeStyle(background)
        self.accents = accents
        self.surfaceHex = surfaceHex
    }

    public func accent(_ category: HomeWidgetCategory) -> Color {
        accents[category] ?? Self.defaultAccent(category)
    }

    public static func defaultAccent(_ category: HomeWidgetCategory) -> Color {
        switch category {
        case .calories: .green
        case .protein: .blue
        case .carbs: .orange
        case .fat: .yellow
        case .water: .cyan
        case .workouts: .blue
        case .sleep: .purple
        case .weight: .teal
        case .activity: .green
        case .heart: .red
        case .fasting: .orange
        case .schedule: .indigo
        case .insights: .yellow
        case .general: .gray
        }
    }

    public static var standard: HomeWidgetPalette { HomeWidgetPalette(background: .fill.tertiary) }
}

/// The widgets' second text colour (units, "of 2,000", captions, empty reasons). The
/// system's `.secondary` is 60% grey over the widget's own grey fill: about 3.2:1 in
/// light mode, short of the 4.5:1 text needs. These solid greys reach it in both modes
/// over the standard widget fill (`HomeWidgetContrastTests`). Tinted and accented
/// WidgetKit rendering keep the system's own vibrant secondary.
public enum HomeWidgetTextColor {
    public struct RGB: Equatable, Sendable {
        public let red: Double, green: Double, blue: Double
        public var color: Color { Color(red: red / 255, green: green / 255, blue: blue / 255) }
    }
    public static let secondaryLight = RGB(red: 88, green: 88, blue: 94)
    public static let secondaryDark = RGB(red: 174, green: 174, blue: 180)
}

/// `.foregroundStyle` with the widgets' second text colour (see `HomeWidgetTextColor`);
/// on a theme's own surface, the second level `ThemeSurfaceText` set.
struct HomeWidgetSecondaryText: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.homeWidgetPalette) private var palette

    func body(content: Content) -> some View {
        if palette.surfaceHex?.hex(dark: scheme == .dark) != nil {
            content.foregroundStyle(.secondary)
        } else if renderingMode == .fullColor {
            content.foregroundStyle(scheme == .dark ? HomeWidgetTextColor.secondaryDark.color
                                                    : HomeWidgetTextColor.secondaryLight.color)
        } else {
            content.foregroundStyle(.secondary)
        }
    }
}

extension View {
    func homeWidgetSecondaryText() -> some View { modifier(HomeWidgetSecondaryText()) }
}

/// A theme's surface colour as "RRGGBB" for light and dark mode (either may be nil:
/// the other is used, as the theme does).
public struct ThemeSurfaceHex: Equatable, Sendable {
    public var light: String?
    public var dark: String?

    public init(light: String?, dark: String?) {
        self.light = light
        self.dark = dark
    }

    public func hex(dark isDark: Bool) -> String? { isDark ? (dark ?? light) : (light ?? dark) }
}

/// Text on a theme's own surface (Pro theme editor): black or white by the surface's
/// luminance, and a second level that still reads at 4.5:1
/// (`ThemeReadability.text(onSurface:)`), set as the primary / secondary / tertiary
/// styles so every `.primary` and `.secondary` inside follows. No surface: unchanged.
public struct ThemeSurfaceText: ViewModifier {
    let surface: ThemeSurfaceHex?
    @Environment(\.colorScheme) private var scheme

    public init(_ surface: ThemeSurfaceHex?) { self.surface = surface }

    public func body(content: Content) -> some View {
        if let hex = surface?.hex(dark: scheme == .dark), let text = ThemeReadability.text(onSurface: hex) {
            let primary = Color(themeHex: text.primary), secondary = Color(themeHex: text.secondary)
            content.foregroundStyle(primary, secondary, secondary)
        } else {
            content
        }
    }
}

extension Color {
    init(themeHex hex: String) {
        let c = ThemeHex.rgb(hex) ?? (0, 0, 0)
        self.init(red: c.r, green: c.g, blue: c.b)
    }
}

public extension View {
    /// See `ThemeSurfaceText`.
    func themeSurfaceText(_ surface: ThemeSurfaceHex?) -> some View { modifier(ThemeSurfaceText(surface)) }
}

extension EnvironmentValues {
    @Entry public var homeWidgetPalette: HomeWidgetPalette = .standard
    /// Drawn inside a WidgetKit widget: fill the size the system gives (no slot
    /// height), count a running fast live (`homeWidgetElapsed(since:pause:)`), and keep accents
    /// readable in tinted / accented rendering. The app leaves it off.
    @Entry public var homeWidgetIsWidgetKitHost: Bool = false
    /// Freezes a running fast's live timer at this moment (tests: the drawn width must
    /// not depend on the wall clock). nil, live, everywhere else.
    @Entry public var homeWidgetTimerPause: Date? = nil
}

/// A running fast's elapsed time, counting live, or frozen at `pause`.
public func homeWidgetElapsed(since start: Date, pause: Date?) -> Text {
    if let pause {
        // Counting up from `start`; the far end only bounds the interval.
        return Text(timerInterval: start...start.addingTimeInterval(1_000 * 3600), pauseTime: pause, countsDown: false)
    }
    return Text(start, style: .timer)
}
