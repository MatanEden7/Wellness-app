import Foundation
import Testing
import WellnessModels
import WellnessTestSupport
@testable import WellnessUI

/// The new-event sheet's rules with a fixed clock: default start, the repeat in
/// plain Hebrew (and English), and what blocks a save.
@Suite("Calendar — new-event rules")
struct EventDraftRulesTests {
    static let cal = Calendar.wellnessGregorian
    static var hebrew: Bundle {
        Bundle(path: CalendarDaySpeech.catalog.path(forResource: "he", ofType: "lproj") ?? "") ?? CalendarDaySpeech.catalog
    }
    static var english: Bundle {
        Bundle(path: CalendarDaySpeech.catalog.path(forResource: "en", ofType: "lproj") ?? "") ?? CalendarDaySpeech.catalog
    }
    static let he = RecurrenceSentence(locale: Locale(identifier: "he"), bundle: hebrew)
    static let en = RecurrenceSentence(locale: Locale(identifier: "en"), bundle: english)
    /// Tuesday 10 March 2026, 18:30.
    static let start = at(2026, 3, 10, 18, 30)

    static func time(_ d: Date) -> String {
        let c = cal.dateComponents([.day, .hour, .minute], from: d)
        return "\(c.day!) \(c.hour!):\(c.minute!)"
    }

    @Test("default start is the next round half hour, on the chosen day, never past 23:30",
          arguments: [((14, 10, 0), "12 14:30"), ((14, 30, 0), "12 15:0"), ((14, 30, 5), "12 15:0"),
                      ((14, 0, 0), "12 14:30"), ((23, 10, 0), "12 23:30"), ((23, 50, 0), "12 23:30"), ((0, 0, 0), "12 0:30")])
    func defaultStart(_ now: (Int, Int, Int), _ expected: String) {
        let clock = Self.cal.date(from: DateComponents(year: 2026, month: 3, day: 10, hour: now.0, minute: now.1, second: now.2))!
        #expect(Self.time(EventDraftRules.defaultStart(on: at(2026, 3, 12, 0), now: clock)) == expected)
        // Today: same rule, same day.
        #expect(Self.time(EventDraftRules.defaultStart(on: clock, now: clock)).hasPrefix("10 "))
    }

    @Test("the repeat in plain Hebrew")
    func hebrewSentences() {
        let s = Self.he
        #expect(s.text(type: .none, days: [], interval: 2, start: Self.start, until: nil) == "פעם אחת")
        #expect(s.text(type: .daily, days: [], interval: 2, start: Self.start, until: nil) == "כל יום")
        #expect(s.text(type: .weekly, days: [1, 3], interval: 2, start: Self.start, until: nil) == "כל יום ראשון ושלישי")
        #expect(s.text(type: .weekly, days: [1, 3, 5], interval: 2, start: Self.start, until: nil) == "כל יום ראשון, שלישי וחמישי")
        #expect(s.text(type: .weekly, days: [], interval: 2, start: Self.start, until: nil) == "כל יום שלישי")
        #expect(s.text(type: .weekly, days: Set(1...7), interval: 2, start: Self.start, until: nil) == "כל יום")
        #expect(s.text(type: .monthly, days: [], interval: 2, start: Self.start, until: nil) == "כל חודש ב־10 בחודש")
        #expect(s.text(type: .custom, days: [], interval: 1, start: Self.start, until: nil) == "כל יום")
        #expect(s.text(type: .custom, days: [], interval: 2, start: Self.start, until: nil) == "כל יומיים")
        #expect(s.text(type: .custom, days: [], interval: 3, start: Self.start, until: nil) == "כל 3 ימים")
        let until = s.text(type: .weekly, days: [1, 3], interval: 2, start: Self.start, until: at(2026, 4, 30, 0))
        #expect(until.hasPrefix("כל יום ראשון ושלישי, עד "))
        #expect(until.contains("30") && until.contains("אפריל") && until.contains("2026"))
    }

    @Test("the repeat in English")
    func englishSentences() {
        let s = Self.en
        #expect(s.text(type: .weekly, days: [1, 3], interval: 2, start: Self.start, until: nil) == "Every Sunday and Tuesday")
        #expect(s.text(type: .custom, days: [], interval: 3, start: Self.start, until: nil) == "Every 3 days")
        #expect(s.text(type: .monthly, days: [], interval: 2, start: Self.start, until: nil) == "Every month on day 10")
        #expect(s.text(type: .none, days: [], interval: 2, start: Self.start, until: nil) == "Once")
    }

    @Test("a save needs a name, and a repeat can't end before its first day")
    func problems() {
        let p = EventDraftRules.problems
        #expect(p("רגליים", Self.start, true, at(2026, 3, 10, 0), .wellnessGregorian).isEmpty)   // ends the same day: fine
        #expect(p("רגליים", Self.start, true, at(2026, 3, 9, 23, 59), .wellnessGregorian) == [.endBeforeStart])
        #expect(p("רגליים", Self.start, false, at(2026, 3, 9, 0), .wellnessGregorian).isEmpty)   // no repeat: ignored
        #expect(p("  ", Self.start, true, nil, .wellnessGregorian) == [.emptyTitle])
        #expect(p("", Self.start, true, at(2026, 1, 1, 0), .wellnessGregorian) == [.emptyTitle, .endBeforeStart])
    }

    @Test("Hebrew weekday names lose their 'יום' prefix; others are kept")
    func dayNames() {
        #expect(RecurrenceSentence.dayName("יום ראשון") == "ראשון")
        #expect(RecurrenceSentence.dayName("Sunday") == "Sunday")
    }
}
