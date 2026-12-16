#if canImport(AppKit)
import AppKit
import SwiftUI
import Testing
import WellnessModels
import WellnessStores
import WellnessTestSupport
@testable import WellnessUI

/// The month grid with done, skipped, missed and planned days: drawn in Hebrew right to
/// left and English, light and dark, inside its frame; and the month as VoiceOver hears
/// it, through the cells' own label over the real store. (An off-screen Mac host builds
/// no accessibility tree, so the labels are read from the function the cell uses.)
@Suite("Calendar — month grid drawn", .serialized)
@MainActor
struct CalendarMonthRenderTests {
    /// Today = 10 March 2026. A daily workout from the 5th: done the 7th, skipped the
    /// 8th, nothing the 9th (missed), today and later planned.
    static func harness(_ language: RenderLanguage) async throws -> StoreHarness {
        let h = try StoreHarness(now: referenceNow, language: language.appLanguage)
        try await h.calendar.addEvent(Fixture.event(id: "w", type: .workout, scheduledAt: at(2026, 3, 5, 18), recurrence: .daily))
        try await h.calendar.completeEvent("w", on: at(2026, 3, 7, 19))
        try await h.calendar.deleteEvent(id: "w", scope: .occurrence, on: at(2026, 3, 8, 12))
        return h
    }

    static func grid(_ h: StoreHarness) -> some View {
        MonthCalendarView(displayedMonth: .constant(referenceNow), selectedDate: .constant(at(2026, 3, 12, 0)),
                          calendarStore: h.calendar)
            .environment(\.homeNow, { referenceNow })
    }

    @Test("drawn inside its frame, every language and appearance", arguments: RenderLanguage.allCases)
    func drawn(_ language: RenderLanguage) async throws {
        let h = try await Self.harness(language)
        for scheme in [ColorScheme.light, .dark] {
            let outcome = await RenderHarness.render(Self.grid(h).environment(\.colorScheme, scheme), in: h,
                                                     language: language, size: CGSize(width: 390, height: 460))
            #expect(outcome.isDrawn, "\(language) \(scheme)")
            // Six rows of 48pt, the header, weekday row and legend: never taller than this.
            #expect(outcome.fittingSize.height <= 460, "\(language) \(scheme): \(outcome.fittingSize)")
        }
    }

    @Test("the month as VoiceOver hears it, in Hebrew")
    func voiceOver() async throws {
        let h = try await Self.harness(.hebrew)
        let he = Bundle(path: CalendarDaySpeech.catalog.path(forResource: "he", ofType: "lproj") ?? "")
            ?? CalendarDaySpeech.catalog
        let speech = CalendarDaySpeech(locale: Locale(identifier: "he"), bundle: he)
        let today = LocalDate(referenceNow, calendar: .wellnessGregorian)
        let said = MonthCalendarView.grid(for: today).compactMap { $0 }.map {
            DayCell.spoken($0, isToday: $0 == today,
                           summary: h.calendar.daySummary(on: $0.startOfDay(calendar: .wellnessGregorian)), speech: speech)
        }
        #expect(said.count == 31)
        #expect(said[6].hasSuffix("אימון אחד, אחד הושלם"), "\(said[6])")
        #expect(said[7].hasSuffix("אחד דולג"), "\(said[7])")
        #expect(said[8].hasSuffix("אימון אחד, אחד פוספס"), "\(said[8])")
        #expect(said[9].contains("היום") && said[9].hasSuffix("אימון אחד"), "\(said[9])")
        #expect(!said[3].contains("אימון"), "\(said[3])")   // the 4th: before the series
        #expect(said.allSatisfy { $0.contains("במרץ") })
    }
}
#endif
