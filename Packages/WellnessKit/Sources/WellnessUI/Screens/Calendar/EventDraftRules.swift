import Foundation
import WellnessDomain
import WellnessModels

/// The new-event sheet's rules, pure so they're tested with a fixed clock: the
/// default start, the repeat said in plain words, and what blocks a save.
enum EventDraftRules {
    /// The next round half hour after `now`, on `day`: today at 14:10 → 14:30,
    /// another day → that day at the same next half hour. Never past 23:30, so the
    /// event stays on the chosen day.
    static func defaultStart(on day: Date, now: Date, calendar cal: Calendar = .wellnessGregorian) -> Date {
        let t = cal.dateComponents([.hour, .minute, .second], from: now)
        var minutes = (t.hour ?? 8) * 60 + (t.minute ?? 0)
        if (t.second ?? 0) > 0 || minutes % 30 != 0 { minutes += 30 - minutes % 30 } else { minutes += 30 }
        minutes = min(minutes, 23 * 60 + 30)
        return cal.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: cal.startOfDay(for: day)) ?? day
    }

    /// Why the draft can't be saved, if anything does stop it.
    enum Problem: Equatable {
        case emptyTitle
        /// "Repeat until" is before the first day.
        case endBeforeStart
    }

    static func problems(title: String, start: Date, repeats: Bool, until: Date?,
                         calendar cal: Calendar = .wellnessGregorian) -> [Problem] {
        var found: [Problem] = []
        if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { found.append(.emptyTitle) }
        if repeats, let until, LocalDate(until, calendar: cal) < LocalDate(start, calendar: cal) {
            found.append(.endBeforeStart)
        }
        return found
    }
}

/// The repeat in plain words: "כל יום ראשון ושלישי", "כל חודש ב־15 בחודש",
/// "כל 3 ימים", "פעם אחת", with "עד …" when it ends.
struct RecurrenceSentence {
    var locale: Locale
    var bundle: Bundle = .module

    /// The formatter wraps each argument in direction isolates (U+2068…U+2069); the
    /// arguments here are the same language as the sentence, so they're dropped.
    func text(type: RecurrenceType, days: Set<Int>, interval: Int, start: Date, until: Date?) -> String {
        raw(type: type, days: days, interval: interval, start: start, until: until)
            .filter { $0 != "\u{2068}" && $0 != "\u{2069}" }
    }

    private func raw(type: RecurrenceType, days: Set<Int>, interval: Int, start: Date, until: Date?) -> String {
        var cal = Calendar.wellnessGregorian
        cal.locale = locale
        let base: String
        switch type {
        case .none:
            return string("recurrenceOnce")
        case .daily:
            base = string("recurrenceDaily")
        case .weekly:
            let chosen = days.isEmpty ? [cal.component(.weekday, from: start)] : days.sorted()
            if chosen.count == 7 {
                base = string("recurrenceDaily")
            } else {
                let names = chosen.map { Self.dayName(cal.weekdaySymbols[$0 - 1]) }
                let list = names.formatted(.list(type: .and).locale(locale))
                base = String(format: string("recurrenceWeekly %@"), locale: locale, list)
            }
        case .monthly:
            base = String(format: string("recurrenceMonthly %lld"), locale: locale, cal.component(.day, from: start))
        case .custom:
            base = String(format: string("recurrenceEveryNDays %lld"), locale: locale, max(interval, 1))
        }
        guard let until else { return base }
        var style = Date.FormatStyle().day().month(.wide).year().locale(locale)
        style.calendar = cal
        return String(format: string("recurrenceUntil %@ %@"), locale: locale, base, until.formatted(style))
    }

    /// Hebrew weekday names are "יום ראשון"; the sentence already says "כל יום", so
    /// the list is "ראשון ושלישי".
    static func dayName(_ symbol: String) -> String {
        symbol.hasPrefix("יום ") ? String(symbol.dropFirst(4)) : symbol
    }

    private func string(_ key: String) -> String {
        String(localized: String.LocalizationValue(key), bundle: bundle, locale: locale)
    }
}
