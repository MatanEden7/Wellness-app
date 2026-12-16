import SwiftUI
import WellnessModels
import WellnessStores

/// What VoiceOver reads for a day of the calendar grid: the date, "today", what the
/// day holds by kind, then how it went — "יום שלישי, 15 בדצמבר, 2 אימונים, אחד הושלם".
/// Planned is the default and isn't said.
struct CalendarDaySpeech {
    var locale: Locale
    /// The catalog to read from: the app's own, or one language's (tests).
    var bundle: Bundle = .module

    /// This module's catalog, for picking one language's from it.
    static var catalog: Bundle { .module }

    func text(_ date: Date, isToday: Bool, summary: CalendarDaySummary) -> String {
        var calendar = Calendar.wellnessGregorian
        calendar.locale = locale
        var style = Date.FormatStyle.dateTime.weekday(.wide).day().month(.wide).locale(locale)
        style.calendar = calendar
        var parts = [date.formatted(style)]
        if isToday { parts.append(string("a11yCalendarToday")) }
        for (kind, key) in [(EventType.workout, "a11yDayWorkouts"), (.meal, "a11yDayMeals"), (.sleep, "a11yDaySleep")] {
            if let n = summary.counts[kind], n > 0 { parts.append(count(key, n)) }
        }
        if summary.done > 0 { parts.append(count("a11yDayDone", summary.done)) }
        if summary.missed > 0 { parts.append(count("a11yDayMissed", summary.missed)) }
        if summary.skipped > 0 { parts.append(count("a11yDaySkipped", summary.skipped)) }
        return parts.joined(separator: ", ")
    }

    private func string(_ key: String) -> String {
        String(localized: String.LocalizationValue(key), bundle: bundle, locale: locale)
    }

    private func count(_ key: String, _ n: Int) -> String {
        switch key {
        case "a11yDayWorkouts": String(localized: "a11yDayWorkouts \(n)", bundle: bundle, locale: locale)
        case "a11yDayMeals": String(localized: "a11yDayMeals \(n)", bundle: bundle, locale: locale)
        case "a11yDaySleep": String(localized: "a11yDaySleep \(n)", bundle: bundle, locale: locale)
        case "a11yDayDone": String(localized: "a11yDayDone \(n)", bundle: bundle, locale: locale)
        case "a11yDayMissed": String(localized: "a11yDayMissed \(n)", bundle: bundle, locale: locale)
        default: String(localized: "a11yDaySkipped \(n)", bundle: bundle, locale: locale)
        }
    }
}

/// A status mark under a day. Shape as well as colour, so it reads without colour
/// (Differentiate Without Color): done ●, missed ■, skipped —, planned ○.
struct CalendarDayMarkGlyph: View {
    let mark: CalendarDayMark

    var body: some View {
        switch mark {
        case .done: Circle().fill(Color.green).frame(width: 6, height: 6)
        case .missed: RoundedRectangle(cornerRadius: 1).fill(Color.red).frame(width: 5.5, height: 5.5)
        case .skipped: Capsule().fill(Color.secondary).frame(width: 7, height: 2).frame(height: 6)
        case .planned: Circle().strokeBorder(Color.accentColor, lineWidth: 1.2).frame(width: 6, height: 6)
        }
    }

    nonisolated static func titleKey(_ mark: CalendarDayMark) -> String {
        switch mark {
        case .done: "calendarLegendDone"
        case .missed: "calendarLegendMissed"
        case .skipped: "calendarLegendSkipped"
        case .planned: "calendarLegendPlanned"
        }
    }
}

/// The marks' key under the month grid. Centered, as a summary (docs/UI_ALIGNMENT.md).
/// Hidden from VoiceOver: each day says its statuses in words.
struct CalendarLegend: View {
    var body: some View {
        HStack(spacing: 14) {
            ForEach(CalendarDayMark.allCases, id: \.self) { mark in
                HStack(spacing: 4) {
                    CalendarDayMarkGlyph(mark: mark)
                    Text(LocalizedStringKey(CalendarDayMarkGlyph.titleKey(mark)), bundle: .module)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }
}
