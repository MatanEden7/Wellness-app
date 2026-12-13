import Foundation
import WellnessModels
import WellnessServices
import WellnessDomain

/// The onboarding steps in order (O-1, O-2, O-6): welcome, then what the person
/// wants, then the numbers, optional details, the summary and the reminder ask.
enum OnboardingStep: Int, CaseIterable, Comparable {
    case language, welcome, goal, body, equipment, diet, injuries, summary, reminders

    static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

    /// The steps shown: the language step only when the release offers a choice;
    /// equipment and injuries only for someone tracking workouts, the diet step only
    /// for someone tracking meals (L14, "What do you want to track?").
    static func steps(fixedLanguage: AppLanguage?, areas: AreaChoices = .allOn) -> [OnboardingStep] {
        allCases.filter {
            switch $0 {
            case .language: fixedLanguage == nil
            case .equipment, .injuries: areas.workouts
            case .diet: areas.meals
            default: true
            }
        }
    }

    /// Equipment, diet and injuries can be skipped; the defaults are a full plan (O-4).
    var isSkippable: Bool { self == .equipment || self == .diet || self == .injuries }
}

/// The answers a skipped optional step falls back to: bodyweight only, everything
/// eaten, three meals, no injuries. The same values the screen starts with.
enum OnboardingDefaults {
    static let equipment: Set<Equipment> = []
    static let dietType = "omnivore"
    static let mealCount = "3"
    static let exclusions: Set<String> = []
    static let injuries: Set<BodyPart> = []
}

/// The body-details fields, and what "Fill from Apple Health" puts in them (O-3).
struct OnboardingBody: Equatable {
    static let ageRange = 13...100
    static let heightRange = 100...250

    var sex: String
    var ageYears: Int
    var heightCm: Int
    var weightKg: Double

    /// Takes what Health has; a missing or out-of-range value keeps what was
    /// there, so the manual entry is never made worse. Returns how many fields
    /// changed.
    @discardableResult
    mutating func apply(_ health: HealthBodyProfile, now: Date) -> Int {
        var filled = 0
        if let s = health.sex, ["male", "female", "other"].contains(s) {
            sex = s; filled += 1
        }
        if let age = health.ageYears(on: now), Self.ageRange.contains(age) {
            ageYears = age; filled += 1
        }
        if let h = health.heightCm, h.isFinite {
            let cm = Int(h.rounded())
            if Self.heightRange.contains(cm) { heightCm = cm; filled += 1 }
        }
        if let w = health.weightKg, w.isFinite, WeightEntry.kgRange.contains(w) {
            weightKg = (w * 10).rounded() / 10; filled += 1
        }
        return filled
    }
}

/// The areas the onboarding question offers (L14): the three main areas and body
/// weight. The schedule and Home insights are display choices, left to Settings.
enum OnboardingAreas {
    static let offered: [AppArea] = [.meals, .workouts, .sleep, .bodyWeight]

    /// Which sample reminder the soft-ask shows: the first tracked of workouts,
    /// meals, sleep.
    static func exampleReminder(_ areas: AreaChoices) -> EventType {
        if areas.workouts { return .workout }
        if areas.meals { return .meal }
        return .sleep
    }
}

/// What the summary shows in plain words (O-5): today's numbers and the week.
struct OnboardingWeekPlan: Equatable {
    /// Weekdays with a workout, 1 = Sunday.
    let workoutWeekdays: [Int]
    let sessionMinutes: Int
    let mealCount: String

    init(trainingDays: Int, sessionMinutes: Int, mealCount: String) {
        self.workoutWeekdays = CalendarScheduleGenerator.workoutWeekdays(trainingDays: trainingDays)
        self.sessionMinutes = sessionMinutes
        self.mealCount = mealCount
    }

    var workoutsPerWeek: Int { workoutWeekdays.count }

    /// Meals a day, or nil for 16:8 fasting (shown by name).
    var mealsPerDay: Int? { Int(mealCount) }
}
