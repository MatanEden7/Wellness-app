import Foundation

/// What VoiceOver reads on a Lock Screen widget, a Live Activity or a Watch
/// complication (§25): the value with its goal and unit in one natural phrase —
/// "1,200 מתוך 2,670 קלוריות", "1,200 of 2,670 calories". Hebrew and English are
/// written here (no catalog), so the Watch — which links only this module — reads the
/// same words, and the phrases are unit-tested.
public enum WidgetSpeech {
    public enum Unit: Sendable, Equatable {
        case calories, protein, carbs, fat, waterGlasses, steps, sleepHours, kg, bpm
        case workouts, streakDays, tasks, activeCalories
        /// A number with no unit.
        case plain
    }

    // MARK: Values

    /// "1,200 מתוך 2,670 קלוריות" / "1,200 of 2,670 calories"; without a goal "1,200 קלוריות".
    public static func value(_ value: Double, goal: Double? = nil, unit: Unit, decimals: Int = 0,
                             locale: Locale) -> String {
        let he = isHebrew(locale)
        let v = number(value, decimals: decimals, locale: locale)
        let words = unitWords(unit, he: he)
        let amount: String
        if let goal, goal > 0 {
            amount = he ? "\(v) מתוך \(number(goal, decimals: decimals, locale: locale))"
                        : "\(v) of \(number(goal, decimals: decimals, locale: locale))"
        } else {
            amount = v
        }
        return words.isEmpty ? amount : "\(amount) \(words)"
    }

    // MARK: Moments (live clocks are read as times, so the label never goes stale)

    /// "צום מ־08:00, היעד ב־00:00" / "Fasting since 8:00 AM, goal at 12:00 AM".
    public static func fasting(since start: Date, goalAt end: Date?, locale: Locale,
                               timeZone: TimeZone = .current) -> String {
        let he = isHebrew(locale)
        let s = time(start, locale: locale, timeZone: timeZone)
        guard let end else { return he ? "צום מ־\(s)" : "Fasting since \(s)" }
        let e = time(end, locale: locale, timeZone: timeZone)
        return he ? "צום מ־\(s), היעד ב־\(e)" : "Fasting since \(s), goal at \(e)"
    }

    /// "סקוואט, סט 2 מתוך 4, מנוחה עד 10:42" / "Squat, set 2 of 4, resting until 10:42 AM".
    public static func workout(exercise: String, set: Int, of total: Int, restUntil: Date?, locale: Locale,
                               timeZone: TimeZone = .current) -> String {
        let he = isHebrew(locale)
        var parts: [String] = []
        if !exercise.isEmpty { parts.append(exercise) }
        parts.append(he ? "סט \(set) מתוך \(total)" : "set \(set) of \(total)")
        if let rest = restUntil {
            let t = time(rest, locale: locale, timeZone: timeZone)
            parts.append(he ? "מנוחה עד \(t)" : "resting until \(t)")
        }
        return parts.joined(separator: ", ")
    }

    /// "שינה מאז 23:10" / "Sleeping since 11:10 PM".
    public static func sleeping(since start: Date, locale: Locale, timeZone: TimeZone = .current) -> String {
        let t = time(start, locale: locale, timeZone: timeZone)
        return isHebrew(locale) ? "שינה מאז \(t)" : "Sleeping since \(t)"
    }

    /// "האימון הבא: רגליים ב־18:00" / "Next workout: Legs at 6:00 PM"; nil title = nothing planned.
    public static func nextWorkout(_ title: String?, at date: Date?, locale: Locale,
                                   timeZone: TimeZone = .current) -> String {
        let he = isHebrew(locale)
        guard let title, let date else { return he ? "אין אימון מתוכנן" : "No workout planned" }
        let t = time(date, locale: locale, timeZone: timeZone)
        return he ? "האימון הבא: \(title) ב־\(t)" : "Next workout: \(title) at \(t)"
    }

    // MARK: Pieces

    static func isHebrew(_ locale: Locale) -> Bool { locale.language.languageCode?.identifier == "he" }

    static func number(_ value: Double, decimals: Int, locale: Locale) -> String {
        value.formatted(.number.precision(.fractionLength(0...decimals)).locale(locale))
    }

    static func time(_ date: Date, locale: Locale, timeZone: TimeZone) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale)
        style.timeZone = timeZone
        return date.formatted(style)
    }

    static func unitWords(_ unit: Unit, he: Bool) -> String {
        switch unit {
        case .calories: he ? "קלוריות" : "calories"
        case .activeCalories: he ? "קלוריות פעילות" : "active calories"
        case .protein: he ? "גרם חלבון" : "grams of protein"
        case .carbs: he ? "גרם פחמימות" : "grams of carbs"
        case .fat: he ? "גרם שומן" : "grams of fat"
        case .waterGlasses: he ? "כוסות מים" : "glasses of water"
        case .steps: he ? "צעדים" : "steps"
        case .sleepHours: he ? "שעות שינה" : "hours of sleep"
        case .kg: he ? "ק״ג" : "kg"
        case .bpm: he ? "פעימות לדקה" : "beats per minute"
        case .workouts: he ? "אימונים" : "workouts"
        case .streakDays: he ? "ימים ברצף" : "days in a row"
        case .tasks: he ? "משימות" : "tasks"
        case .plain: ""
        }
    }
}
