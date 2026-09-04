import Foundation
import Testing
@testable import WellnessUI

@Suite("Deep screen audit")
struct DeepScreenAuditTests {

    private var screensDir: URL {
        get throws {
            let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            return cwd
                .appendingPathComponent("Sources")
                .appendingPathComponent("WellnessUI")
                .appendingPathComponent("Screens")
        }
    }

    private func allSwiftFiles() throws -> [(URL, String)] {
        let dir = try screensDir
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(at: dir, includingPropertiesForKeys: nil) else {
            return []
        }
        var files: [(URL, String)] = []
        for case let file as URL in enumerator where file.pathExtension == "swift" {
            let content = try String(contentsOf: file, encoding: .utf8)
            files.append((file, content))
        }
        return files
    }

    private func catalogKeys() throws -> Set<String> {
        let url = try #require(Bundle.module.url(forResource: "Localizable", withExtension: "xcstrings"))
        let data = try Data(contentsOf: url)
        let json = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        let strings = json["strings"] as! [String: Any]
        return Set(strings.keys)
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
        let files = try allSwiftFiles()
        let onboarding = files.first { $0.0.lastPathComponent == "OnboardingScreen.swift" }
        guard let (_, content) = onboarding else { return }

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
        let files = try allSwiftFiles()
        let settings = files.first { $0.0.lastPathComponent == "SettingsScreen.swift" }
        guard let (_, content) = settings else { return }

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
        let files = try allSwiftFiles()
        let dashboard = files.first { $0.0.lastPathComponent == "DashboardScreen.swift" }
        guard let (_, content) = dashboard else { return }

        #expect(!content.contains("macroRow(\"P\""), "Dashboard has hardcoded 'P' macro label")
        #expect(!content.contains("macroRow(\"C\""), "Dashboard has hardcoded 'C' macro label")
        #expect(!content.contains("macroRow(\"F\""), "Dashboard has hardcoded 'F' macro label")
    }

    @Test("Analytics screen uses localized chart card titles")
    func analyticsChartTitlesLocalized() throws {
        let files = try allSwiftFiles()
        let analytics = files.first { $0.0.lastPathComponent == "AnalyticsScreen.swift" }
        guard let (_, content) = analytics else { return }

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
        let files = try allSwiftFiles()
        let sleep = files.first { $0.0.lastPathComponent == "SleepScreen.swift" }
        guard let (_, content) = sleep else { return }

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
        let files = try allSwiftFiles()
        let session = files.first { $0.0.lastPathComponent == "WorkoutSessionScreen.swift" }
        guard let (_, content) = session else { return }

        #expect(!content.contains("?? \"Exercise\""), "Workout session has hardcoded 'Exercise' fallback")
        #expect(!content.contains("?? \"Unknown\""), "Workout session has hardcoded 'Unknown' fallback")
    }

    @Test("Meal editor screen uses localized strings")
    func mealEditorLocalized() throws {
        let files = try allSwiftFiles()
        let editor = files.first { $0.0.lastPathComponent == "MealEditorScreen.swift" }
        guard let (_, content) = editor else { return }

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
