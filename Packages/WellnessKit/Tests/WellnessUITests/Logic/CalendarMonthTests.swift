import Foundation
import Testing
import WellnessModels
import WellnessStores
import WellnessTestSupport
@testable import WellnessUI

/// The calendar's month grid in Hebrew (CAL): the week starts on Sunday, each day is
/// counted for its status marks, and VoiceOver says the day in a sentence.
@Suite("Calendar — month grid")
struct CalendarMonthTests {
    static let cal = Calendar.wellnessGregorian

    @Test("the week starts on Sunday: December 2026 opens with two blanks before Tuesday the 1st")
    func sundayFirst() {
        let grid = MonthCalendarView.grid(for: LocalDate(year: 2026, month: 12, day: 15))
        #expect(grid.prefix(2).allSatisfy { $0 == nil })
        #expect(grid[2] == LocalDate(year: 2026, month: 12, day: 1))
        #expect(grid.count % 7 == 0)
        for row in stride(from: 0, to: grid.count, by: 7) {
            if let sunday = grid[row] { #expect(sunday.weekday(calendar: Self.cal) == 1, "\(sunday)") }
        }
        #expect(grid.compactMap { $0 }.count == 31)
        // A month that starts on Sunday has no blank.
        #expect(MonthCalendarView.grid(for: LocalDate(year: 2026, month: 3, day: 10)).first == LocalDate(year: 2026, month: 3, day: 1))
    }

    /// Today = 10 March 2026. A daily workout from the 5th: done the 7th, skipped the
    /// 8th, nothing the 9th (missed), today planned; a one-off meal done on the 7th.
    @MainActor
    static func store() async throws -> CalendarFeatureStore {
        let h = try StoreHarness(now: referenceNow)
        try await h.calendar.addEvent(Fixture.event(id: "w", type: .workout, scheduledAt: at(2026, 3, 5, 18), recurrence: .daily))
        try await h.calendar.addEvent(Fixture.event(id: "m", type: .meal, scheduledAt: at(2026, 3, 7, 13)))
        try await h.calendar.completeEvent("w", on: at(2026, 3, 7, 19))
        try await h.calendar.completeEvent("m", on: at(2026, 3, 7, 13))
        try await h.calendar.deleteEvent(id: "w", scope: .occurrence, on: at(2026, 3, 8, 12))
        return h.calendar
    }

    @Test("each day is counted: done, missed, skipped, planned, by kind")
    @MainActor func summaries() async throws {
        let store = try await Self.store()
        let done = store.daySummary(on: at(2026, 3, 7, 0))
        #expect(done == CalendarDaySummary(counts: [.workout: 1, .meal: 1], done: 2))
        #expect(done.marks == [.done])
        let skipped = store.daySummary(on: at(2026, 3, 8, 0))
        #expect(skipped.skipped == 1 && skipped.counts.isEmpty)
        #expect(skipped.marks == [.skipped])
        #expect(store.daySummary(on: at(2026, 3, 9, 0)).marks == [.missed])
        #expect(store.daySummary(on: at(2026, 3, 10, 0)).marks == [.planned])
        #expect(store.daySummary(on: at(2026, 3, 4, 0)) == CalendarDaySummary())
    }

    static var hebrew: Bundle {
        Bundle(path: CalendarDaySpeech.catalog.path(forResource: "he", ofType: "lproj") ?? "") ?? CalendarDaySpeech.catalog
    }

    @Test("VoiceOver reads the day in Hebrew: date, what it holds, how it went")
    func hebrewSpeech() {
        let speech = CalendarDaySpeech(locale: Locale(identifier: "he"), bundle: Self.hebrew)
        let tuesday = at(2026, 12, 15, 0)
        let text = speech.text(tuesday, isToday: false,
                               summary: CalendarDaySummary(counts: [.workout: 2], done: 1, planned: 1))
        #expect(text.hasSuffix("2 אימונים, אחד הושלם"), "\(text)")
        #expect(text.contains("שלישי") && text.contains("15") && text.contains("בדצמבר"), "\(text)")
        let busy = speech.text(tuesday, isToday: true,
                               summary: CalendarDaySummary(counts: [.workout: 1, .meal: 3, .sleep: 1],
                                                           done: 2, missed: 1, skipped: 2))
        #expect(busy.hasSuffix("היום, אימון אחד, 3 ארוחות, לילה אחד, 2 הושלמו, אחד פוספס, 2 דולגו"), "\(busy)")
        // An empty day is just its date.
        #expect(!speech.text(tuesday, isToday: false, summary: CalendarDaySummary()).contains(", 0"))
    }

    @Test("every mark has a legend title in both languages")
    func legendCopy() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Sources/WellnessUI/Resources/Localizable.xcstrings")
        let strings = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])["strings"] as? [String: Any]
        let keys = CalendarDayMark.allCases.map(CalendarDayMarkGlyph.titleKey)
            + ["a11yDayWorkouts %lld", "a11yDayMeals %lld", "a11yDaySleep %lld",
               "a11yDayDone %lld", "a11yDayMissed %lld", "a11yDaySkipped %lld"]
        for key in keys {
            let entry = try #require(strings?[key] as? [String: Any], "\(key) missing")
            let langs = entry["localizations"] as? [String: Any]
            #expect(langs?["he"] != nil && langs?["en"] != nil, "\(key)")
        }
    }
}
