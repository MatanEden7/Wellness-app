import SwiftUI
import WellnessModels
import WellnessServices

// MARK: - Environment

private struct AreaChoicesKey: EnvironmentKey {
    static let defaultValue = AreaChoices.allOn
}

private struct ShowsAreaChoicesKey: EnvironmentKey {
    static let defaultValue = ReleaseScope.showsAreaChoices
}

public extension EnvironmentValues {
    /// The areas the app shows (L14). The app sets it from the stored switches
    /// (`StoredAreaChoices`); tests host a screen with any set. Default: all shown.
    var areaChoices: AreaChoices {
        get { self[AreaChoicesKey.self] }
        set { self[AreaChoicesKey.self] = newValue }
    }

    /// Settings → "What to show" and onboarding's area question appear
    /// (`ReleaseScope.showsAreaChoices`).
    var showsAreaChoices: Bool {
        get { self[ShowsAreaChoicesKey.self] }
        set { self[ShowsAreaChoicesKey.self] = newValue }
    }
}

// MARK: - Storage

/// The "What to show" switches as SwiftUI storage: one `@AppStorage` per area, so a
/// switch flipped anywhere updates every view that reads it.
@MainActor @propertyWrapper
public struct StoredAreaChoices: DynamicProperty {
    @AppStorage(AppArea.meals.storageKey) private var meals = true
    @AppStorage(AppArea.workouts.storageKey) private var workouts = true
    @AppStorage(AppArea.sleep.storageKey) private var sleep = true
    @AppStorage(AppArea.bodyWeight.storageKey) private var bodyWeight = true
    @AppStorage(AppArea.schedule.storageKey) private var schedule = true
    @AppStorage(AppArea.insights.storageKey) private var insights = true

    public init() {}

    /// What the user stored (repaired so one main area is always shown).
    public var wrappedValue: AreaChoices {
        AreaChoices(hidden: Set(AppArea.allCases.filter { !raw($0) }))
    }

    /// What the app uses: the stored switches, or everything while the flag is off.
    public var effective: AreaChoices { AreaChoices.effective(stored: wrappedValue) }

    /// Writes every switch from `choices`.
    public func store(_ choices: AreaChoices) {
        for area in AppArea.allCases where raw(area) != choices.shows(area) {
            write(area, choices.shows(area))
        }
    }

    private func raw(_ area: AppArea) -> Bool {
        switch area {
        case .meals: meals
        case .workouts: workouts
        case .sleep: sleep
        case .bodyWeight: bodyWeight
        case .schedule: schedule
        case .insights: insights
        }
    }

    private func write(_ area: AppArea, _ value: Bool) {
        switch area {
        case .meals: meals = value
        case .workouts: workouts = value
        case .sleep: sleep = value
        case .bodyWeight: bodyWeight = value
        case .schedule: schedule = value
        case .insights: insights = value
        }
    }
}

// MARK: - Tabs

public extension AppTab {
    /// The area a tab belongs to; nil for Home, which always stays.
    var area: AppArea? {
        switch self {
        case .dashboard: nil
        case .meals: .meals
        case .workouts: .workouts
        case .sleep: .sleep
        }
    }
}

public extension AreaChoices {
    /// Whether `tab` is in the tab bar.
    func shows(_ tab: AppTab) -> Bool { tab.area.map(shows) ?? true }

    /// Tab-bar tabs in order: Home, then the shown main areas.
    var shownTabs: [AppTab] { AppTab.allCases.filter(shows) }
}
