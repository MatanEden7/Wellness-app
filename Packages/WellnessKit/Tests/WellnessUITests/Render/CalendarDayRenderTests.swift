#if canImport(AppKit)
import AppKit
import SwiftUI
import Testing
import WellnessModels
import WellnessStores
import WellnessTestSupport
@testable import WellnessUI

/// The calendar's day view drawn: a busy day (done, missed, planned, skipped) and an
/// empty day with its one action, in Hebrew right to left and English, light and dark.
@Suite("Calendar — day view drawn", .serialized)
@MainActor
struct CalendarDayRenderTests {
    /// Today = 10 March 2026. On the 9th: a daily workout missed, a meal done, a
    /// stretch skipped; on the 10th a sleep planned.
    static func harness(_ language: RenderLanguage) async throws -> StoreHarness {
        let h = try StoreHarness(now: referenceNow, language: language.appLanguage)
        let he = language == .hebrew
        try await h.calendar.addEvent(Fixture.event(id: "w", title: he ? "רגליים" : "Legs", type: .workout,
                                                    scheduledAt: at(2026, 3, 1, 18, 30), recurrence: .daily))
        try await h.calendar.addEvent(Fixture.event(id: "m", title: he ? "ארוחת צהריים" : "Lunch", type: .meal,
                                                    scheduledAt: at(2026, 3, 9, 13)))
        try await h.calendar.addEvent(Fixture.event(id: "s", title: he ? "מתיחות" : "Stretch", type: .workout,
                                                    scheduledAt: at(2026, 3, 1, 7), recurrence: .daily))
        try await h.calendar.completeEvent("m", on: at(2026, 3, 9, 13))
        try await h.calendar.skipOccurrence("s", on: at(2026, 3, 9, 0))
        return h
    }

    static func day(_ h: StoreHarness, _ date: Date) -> some View {
        CalendarDayList(store: h.calendar, date: date).environment(\.homeNow, { referenceNow })
    }

    @Test("a busy day and an empty day draw in every language and appearance", arguments: RenderLanguage.allCases)
    func drawn(_ language: RenderLanguage) async throws {
        let h = try await Self.harness(language)
        for scheme in [ColorScheme.light, .dark] {
            for date in [at(2026, 3, 9, 0), at(2025, 3, 9, 0)] {
                let outcome = await RenderHarness.render(Self.day(h, date).environment(\.colorScheme, scheme), in: h,
                                                         language: language, size: CGSize(width: 390, height: 520))
                #expect(outcome.isDrawn, "\(language) \(scheme) \(date)")
            }
        }
    }

    @Test("the busy day lists what the store says, skipped apart")
    func contents() async throws {
        let h = try await Self.harness(.hebrew)
        let day = at(2026, 3, 9, 0)
        let shown = h.calendar.eventsForDate(day)
        #expect(Set(shown.map(\.id)) == ["w", "m"])
        #expect(shown.first { $0.id == "w" }?.status == .missed)
        #expect(shown.first { $0.id == "m" }?.status == .completed)
        #expect(h.calendar.skippedEvents(on: day).map(\.id) == ["s"])
        #expect(h.calendar.eventsForDate(at(2025, 3, 9, 0)).isEmpty)          // the empty day really is empty
        // The busy and the empty day don't draw the same.
        let busy = await RenderHarness.render(Self.day(h, day), in: h, language: .hebrew, capturesPixels: true)
        let empty = await RenderHarness.render(Self.day(h, at(2025, 3, 9, 0)), in: h, language: .hebrew, capturesPixels: true)
        #expect(busy.pixelRows != empty.pixelRows)
    }
}
#endif
