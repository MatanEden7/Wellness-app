import Foundation
import Testing
import WellnessModels
import WellnessStores
import WellnessTestSupport
@testable import WellnessUI

/// The calendar's day view: which actions each event offers (menu and VoiceOver
/// share the list), how a row is read aloud in Hebrew, and its copy.
@Suite("Calendar — day view")
struct CalendarDayViewTests {
    static var hebrew: Bundle {
        Bundle(path: CalendarDaySpeech.catalog.path(forResource: "he", ofType: "lproj") ?? "") ?? CalendarDaySpeech.catalog
    }

    @Test("planned and missed offer done, skip and move; done offers only undo, edit and delete")
    func actions() {
        let planned = Fixture.event(status: .planned)
        let missed = Fixture.event(status: .missed)
        let done = Fixture.event(status: .completed)
        #expect(CalendarDayAction.available(for: planned) == [.markDone, .skip, .move, .edit, .delete])
        #expect(CalendarDayAction.available(for: missed) == CalendarDayAction.available(for: planned))
        #expect(CalendarDayAction.available(for: done) == [.markNotDone, .edit, .delete])
        #expect(Set(CalendarDayAction.allCases.map(\.titleKey)).count == CalendarDayAction.allCases.count)
    }

    @Test("a row is read as title, time, status — in Hebrew, with the app's word for missed")
    func speech() {
        let speech = CalendarEventSpeech(locale: Locale(identifier: "he"), bundle: Self.hebrew)
        let event = Fixture.event(title: "רגליים", type: .workout, scheduledAt: at(2026, 3, 9, 18, 30), status: .missed)
        #expect(speech.text(event) == "רגליים, 18:30, פוספס")
        var done = event
        done.status = .completed
        #expect(speech.text(done).hasSuffix(", הושלם"))
        #expect(speech.text(event, skipped: true).hasSuffix(", דולג"))
        var planned = event
        planned.status = .planned
        #expect(speech.text(planned).hasSuffix(", מתוכנן"))
    }

    @Test("every day-view string is in both languages, plural address in Hebrew")
    func copy() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Sources/WellnessUI/Resources/Localizable.xcstrings")
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        let strings = try #require(json?["strings"] as? [String: Any])
        let keys = CalendarDayAction.allCases.map(\.titleKey)
            + ["calendarRestoreDay", "calendarMoveConfirm", "calendarSkippedHeader", "calendarEmptyDay",
               "calendarEmptyAdd", "calendarMovedTo %@", "homeUndo"]
        for key in keys {
            let langs = (strings[key] as? [String: Any])?["localizations"] as? [String: Any]
            let he = ((langs?["he"] as? [String: Any])?["stringUnit"] as? [String: Any])?["value"] as? String
            #expect(he != nil && langs?["en"] != nil, "\(key)")
        }
        // Plural address: the actions are verbs ending in "ו" (סמנו, דלגו, העבירו, ערכו, מחקו).
        for key in CalendarDayAction.allCases.map(\.titleKey) {
            let langs = (strings[key] as? [String: Any])?["localizations"] as? [String: Any]
            let he = ((langs?["he"] as? [String: Any])?["stringUnit"] as? [String: Any])?["value"] as? String ?? ""
            #expect(he.split(separator: " ").first?.hasSuffix("ו") == true, "\(key): \(he)")
        }
    }
}
