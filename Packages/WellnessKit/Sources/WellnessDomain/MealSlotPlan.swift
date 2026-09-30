import Foundation
import WellnessModels

/// The single definition of a day's meal slots for each `mealCountPerDay`
/// choice: which slots exist, how much of the day's macros each carries, and when
/// it is eaten. Both `MealTemplateGenerator` and `CalendarScheduleGenerator` read
/// this, so a template and the calendar event that points at it can never
/// disagree about the slot (CAL-9), including the IF 16:8 labels.
public enum MealSlotPlan {
    public struct Entry: Sendable {
        public let slot: MealSlot
        public let kind: MealSlotKind
        public let fraction: Double
        public let hour: Int
        public let minute: Int
    }

    public static func entries(forMealCount mealCount: String) -> [Entry] {
        switch mealCount {
        case "2":
            return [
                Entry(slot: .brunch, kind: .breakfast, fraction: 0.45, hour: 11, minute: 30),
                Entry(slot: .dinner, kind: .main, fraction: 0.55, hour: 19, minute: 0),
            ]
        case "4":
            return [
                Entry(slot: .breakfast, kind: .breakfast, fraction: 0.25, hour: 8, minute: 0),
                Entry(slot: .lunch, kind: .main, fraction: 0.30, hour: 12, minute: 30),
                Entry(slot: .snack, kind: .snack, fraction: 0.20, hour: 16, minute: 0),
                Entry(slot: .dinner, kind: .main, fraction: 0.25, hour: 19, minute: 30),
            ]
        case "intermittent_fasting_16_8":
            return [
                Entry(slot: .firstMeal, kind: .breakfast, fraction: 0.40, hour: 12, minute: 0),
                Entry(slot: .secondMeal, kind: .main, fraction: 0.35, hour: 16, minute: 0),
                Entry(slot: .finalMeal, kind: .main, fraction: 0.25, hour: 19, minute: 30),
            ]
        default:
            return [
                Entry(slot: .breakfast, kind: .breakfast, fraction: 0.30, hour: 8, minute: 0),
                Entry(slot: .lunch, kind: .main, fraction: 0.40, hour: 12, minute: 30),
                Entry(slot: .dinner, kind: .main, fraction: 0.30, hour: 19, minute: 0),
            ]
        }
    }
}

extension MealSlot {
    /// Display label baked into generated names and event titles (content is
    /// frozen in one language at generation time).
    public func label(_ language: AppLanguage) -> String {
        let he = language == .hebrew
        switch self {
        case .breakfast: return he ? "ארוחת בוקר" : "Breakfast"
        case .brunch: return he ? "בראנץ׳" : "Brunch"
        case .lunch: return he ? "ארוחת צהריים" : "Lunch"
        case .snack: return he ? "חטיף" : "Snack"
        case .dinner: return he ? "ארוחת ערב" : "Dinner"
        case .firstMeal: return he ? "ארוחה ראשונה" : "First Meal"
        case .secondMeal: return he ? "ארוחה שנייה" : "Second Meal"
        case .finalMeal: return he ? "ארוחה אחרונה" : "Final Meal"
        }
    }
}
