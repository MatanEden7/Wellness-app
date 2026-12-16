import Foundation
import Testing
import WellnessServices
@testable import WellnessWidgetsUI

/// VoiceOver on Home widgets (§25) reads value, goal and unit as one phrase — the same
/// phrase the iOS Home Screen, Lock Screen and Watch widgets read.
@Suite("Home widgets — VoiceOver phrase")
@MainActor
struct HomeWidgetSpeechTests {
    static let he = HomeWidgetSpeech(locale: Locale(identifier: "he"), timeZone: TimeZone(identifier: "Asia/Jerusalem")!)
    static let en = HomeWidgetSpeech(locale: Locale(identifier: "en"), timeZone: TimeZone(identifier: "Asia/Jerusalem")!)

    nonisolated static let singleKinds = HomeCardKind.allCases.filter { !$0.isCombined }

    @Test("each widget reads its title, then the shared phrase when there is one", arguments: singleKinds)
    func perKind(_ kind: HomeCardKind) {
        for state in HomeWidgetFitTests.State.allCases {
            let reading = HomeWidgetReading.make(kind, HomeWidgetFitTests.inputs(state))
            for speech in [Self.he, Self.en] {
                let summary = speech.summary(kind, reading)
                #expect(summary.hasPrefix(HomeWidgetCopy.title(kind)), "\(kind) \(state)")
                if reading.empty != nil {
                    #expect(summary == HomeWidgetCopy.title(kind) + ", " + HomeWidgetCopy.emptyMessage(reading.empty!, kind: kind))
                } else if let phrase = kind.spokenValue(reading, locale: speech.locale, timeZone: speech.timeZone) {
                    #expect(summary.hasPrefix(HomeWidgetCopy.title(kind) + ", " + phrase), "\(kind) \(state)")
                    // The goal is part of the phrase, never a separate "of 2,000" (a fast's
                    // goal is read as the time it ends).
                    if kind != .fasting, reading.goal != nil, reading.progress != nil {
                        #expect(phrase.contains(speech.locale.identifier == "he" ? "מתוך" : " of "), "\(kind): \(phrase)")
                    }
                }
            }
        }
    }

    @Test("calories read as the iOS widget does: \"1,200 מתוך 2,670 קלוריות\"")
    func calories() {
        let reading = HomeWidgetReading.make(.calories, HomeWidgetInputs(
            now: Date(timeIntervalSince1970: 1_781_870_400), hasProfile: true, kcal: 1200, kcalGoal: 2670))
        #expect(Self.he.summary(.calories, reading).contains("1,200 מתוך 2,670 קלוריות"))
        #expect(Self.en.summary(.calories, reading).contains("1,200 of 2,670 calories"))
    }

    @Test("the calories & macros widget reads each line as the shared phrase")
    func nutrition() {
        let reading = HomeNutritionReading.make(HomeWidgetFitTests.inputs(.filled))
        let summary = Self.he.nutritionSummary(reading)
        #expect(summary.hasPrefix(HomeWidgetCopy.title(.nutrition)))
        for (kind, r) in [(HomeCardKind.calories, reading.calories)] + reading.macros {
            let phrase = kind.spokenValue(r, locale: Self.he.locale, timeZone: Self.he.timeZone)
            #expect(phrase.map(summary.contains) == true, "\(kind)")
        }
    }
}
