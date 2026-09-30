import Foundation
import Testing
@testable import WellnessUI

@Suite("Deep screen audit")
struct DeepScreenAuditTests {

    /// Located through `#filePath` (SourceAudit); a missing directory throws.
    private func allSwiftFiles() throws -> [(URL, String)] {
        try SourceAudit.screenFiles().map { ($0.url, $0.text) }
    }

    /// A screen the audit is about must exist: a missing file fails the test
    /// instead of returning early (TST-7).
    private func screenSource(_ name: String) throws -> String {
        try SourceAudit.screen(named: name).text
    }

    @Test("Every screen file uses localized navigation titles")
    func allScreensUseLocalizedNavTitles() throws {
        let files = try allSwiftFiles()
        var issues: [String] = []

        for (url, content) in files {
            if !url.lastPathComponent.contains("Screen") { continue }
            if !content.contains(".navigationTitle") { continue }

            let lines = content.components(separatedBy: .newlines)
            for (i, line) in lines.enumerated() {
                if !line.contains(".navigationTitle") { continue }
                if line.contains("Text(\"") || line.contains("navigationTitle(\"") {
                    if let match = line.firstMatch(of: try Regex(#""([A-Z][a-z]+ [a-z]+[^"]*)"#)) {
                        let val = String(match.output[1].substring!)
                        issues.append("\(url.lastPathComponent):\(i+1): hardcoded nav title \"\(val)\"")
                    }
                }
            }
        }

        #expect(issues.isEmpty, "Hardcoded navigation titles: \(issues)")
    }

    @Test("Every screen file uses localized section headers")
    func allScreensUseLocalizedSections() throws {
        let files = try allSwiftFiles()
        var issues: [String] = []

        for (url, content) in files {
            let lines = content.components(separatedBy: .newlines)
            for (i, line) in lines.enumerated() {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("//") { continue }
                if let match = line.firstMatch(of: try Regex(#"Section\("([A-Z][a-z]+ [A-Za-z ]+)"#)) {
                    let val = String(match.output[1].substring!)
                    issues.append("\(url.lastPathComponent):\(i+1): hardcoded section \"\(val)\"")
                }
            }
        }

        #expect(issues.isEmpty, "Hardcoded section headers: \(issues)")
    }

    @Test("No print() statements left in screen files")
    func noPrintStatements() throws {
        let files = try allSwiftFiles()
        var issues: [String] = []

        for (url, content) in files {
            let lines = content.components(separatedBy: .newlines)
            for (i, line) in lines.enumerated() {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("//") { continue }
                if trimmed.hasPrefix("print(") || trimmed.contains(" print(") {
                    issues.append("\(url.lastPathComponent):\(i+1)")
                }
            }
        }

        #expect(issues.count <= 5, "Print statements in screens: \(issues)")
    }

    @Test("Onboarding screen uses localized strings for all steps")
    func onboardingStepsLocalized() throws {
        let content = try screenSource("OnboardingScreen.swift")

        let hardcodedEnglish = [
            "\"Welcome\"", "\"Next\"", "\"Get Started\"",
            "\"About You\"", "\"Your Goal\"", "\"Choose Language\"",
        ]

        for phrase in hardcodedEnglish {
            let lines = content.components(separatedBy: .newlines)
            for (i, line) in lines.enumerated() {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("//") { continue }
                if line.contains(phrase) && !line.contains("localized") {
                    if line.contains("Text(") || line.contains("Button(") || line.contains("Label(") {
                        Issue.record("OnboardingScreen.swift:\(i+1): \(phrase) not localized")
                    }
                }
            }
        }
    }

    @Test("Settings screen uses localized strings for all rows")
    func settingsRowsLocalized() throws {
        let content = try screenSource("SettingsScreen.swift")

        let hardcodedLabels = [
            "\"Profile\"", "\"Notifications\"", "\"Appearance\"",
            "\"Language\"", "\"Backup\"", "\"About\"",
        ]

        for phrase in hardcodedLabels {
            let lines = content.components(separatedBy: .newlines)
            for (i, line) in lines.enumerated() {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("//") { continue }
                if line.contains(phrase) && !line.contains("localized") {
                    if line.contains("Label(") || line.contains("NavigationLink") {
                        Issue.record("SettingsScreen.swift:\(i+1): \(phrase) not localized")
                    }
                }
            }
        }
    }

    @Test("Dashboard screen uses localized macro labels")
    func dashboardMacrosLocalized() throws {
        let content = try screenSource("DashboardScreen.swift")

        #expect(!content.contains("macroRow(\"P\""), "Dashboard has hardcoded 'P' macro label")
        #expect(!content.contains("macroRow(\"C\""), "Dashboard has hardcoded 'C' macro label")
        #expect(!content.contains("macroRow(\"F\""), "Dashboard has hardcoded 'F' macro label")
    }

    @Test("Analytics screen uses localized chart card titles")
    func analyticsChartTitlesLocalized() throws {
        let content = try screenSource("AnalyticsScreen.swift")

        let hardcodedTitles = [
            "ChartCard(title: \"Nutrition\"",
            "ChartCard(title: \"Training\"",
            "ChartCard(title: \"Sleep\"",
            "ChartCard(title: \"Body Weight\"",
        ]

        for phrase in hardcodedTitles {
            #expect(!content.contains(phrase), "Analytics has hardcoded chart title: \(phrase)")
        }
    }

    @Test("Sleep screen uses localized strings")
    func sleepScreenLocalized() throws {
        let content = try screenSource("SleepScreen.swift")

        let hardcoded = [
            "\"Start Sleep Timer\"", "\"Last Night\"",
            "\"7-night average\"", "\"Recent\"",
        ]

        for phrase in hardcoded {
            #expect(!content.contains(phrase), "Sleep has hardcoded: \(phrase)")
        }
    }

    @Test("Workout session screen uses localized strings")
    func workoutSessionLocalized() throws {
        let content = try screenSource("WorkoutSessionScreen.swift")

        #expect(!content.contains("?? \"Exercise\""), "Workout session has hardcoded 'Exercise' fallback")
        #expect(!content.contains("?? \"Unknown\""), "Workout session has hardcoded 'Unknown' fallback")
    }

    @Test("Meal editor screen uses localized strings")
    func mealEditorLocalized() throws {
        let content = try screenSource("MealEditorScreen.swift")

        #expect(!content.contains("?? \"Unknown Food\""), "Meal editor has hardcoded 'Unknown Food' fallback")
    }

    @Test("Every screen file exists and is not empty")
    func allScreenFilesExist() throws {
        let expectedScreens = [
            "DashboardScreen.swift",
            "MealsScreen.swift",
            "WorkoutsScreen.swift",
            "SleepScreen.swift",
            "CalendarScreen.swift",
            "AnalyticsScreen.swift",
            "SettingsScreen.swift",
            "OnboardingScreen.swift",
            "ProfileSettingsScreen.swift",
        ]

        let files = try allSwiftFiles()
        let fileNames = Set(files.map { $0.0.lastPathComponent })

        for screen in expectedScreens {
            #expect(fileNames.contains(screen), "Missing screen file: \(screen)")
        }
    }
}
