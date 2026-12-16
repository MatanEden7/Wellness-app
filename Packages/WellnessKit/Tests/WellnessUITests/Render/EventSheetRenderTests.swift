#if canImport(AppKit)
import SwiftUI
import Testing
import WellnessModels
import WellnessStores
import WellnessTestSupport
@testable import WellnessUI

/// The new-event sheet drawn: new and editing a weekly event that ends, in Hebrew
/// right to left and English, light and dark, with a nearby event to note.
@Suite("Calendar — new-event sheet drawn", .serialized)
@MainActor
struct EventSheetRenderTests {
    static func harness(_ language: RenderLanguage) async throws -> (StoreHarness, ScheduledEvent) {
        let h = try StoreHarness(now: referenceNow, language: language.appLanguage)
        var weekly = Fixture.event(id: "w", title: language == .hebrew ? "רגליים" : "Legs", type: .workout,
                                   scheduledAt: at(2026, 3, 1, 18, 30), recurrence: .weekly)
        weekly.recurrenceDays = [1, 3]
        weekly.recurrenceEndDate = at(2026, 4, 30, 0)
        try await h.calendar.addEvent(weekly)
        try await h.calendar.addEvent(Fixture.event(id: "m", title: language == .hebrew ? "ארוחת ערב" : "Dinner",
                                                    type: .meal, scheduledAt: at(2026, 3, 10, 13)))
        return (h, weekly)
    }

    @Test("new and editing draw in every language and appearance", arguments: RenderLanguage.allCases)
    func drawn(_ language: RenderLanguage) async throws {
        let (h, weekly) = try await Self.harness(language)
        for scheme in [ColorScheme.light, .dark] {
            let sheets: [AnyView] = [
                AnyView(EventSchedulingSheet(date: at(2026, 3, 10, 0))),
                AnyView(EventSchedulingSheet(event: weekly, occurrenceDate: at(2026, 3, 1, 0))),
            ]
            for (i, sheet) in sheets.enumerated() {
                let view = NavigationStack { sheet }
                    .environment(\.homeNow, { referenceNow })
                    .environment(\.colorScheme, scheme)
                let outcome = await RenderHarness.render(view, in: h, language: language,
                                                         size: CGSize(width: 390, height: 900))
                #expect(outcome.isDrawn, "\(language) \(scheme) sheet \(i)")
            }
        }
    }

    @Test("a new event at 12:00 on the 10th has the 13:00 meal nearby")
    func nearbyForDefault() async throws {
        let (h, _) = try await Self.harness(.hebrew)
        let start = EventDraftRules.defaultStart(on: at(2026, 3, 10, 0), now: referenceNow)
        #expect(Calendar.wellnessGregorian.component(.hour, from: start) == 12)
        #expect(h.calendar.nearbyEvents(at: start).map(\.id) == ["m"])
    }
}
#endif
