import Foundation
import Testing
import WellnessModels
import WellnessTestSupport
@testable import WellnessDomain

@Suite("Repeat a past meal — slots and grouping")
struct PastMealsTests {
    private func meal(_ id: String, day: Int, hour: Int, items: Int = 1) -> Meal {
        Fixture.meal(id: id, date: dateInt(2026, 3, day), loggedAt: at(2026, 3, day, hour),
                     items: (0..<items).map { Fixture.mealItem(id: "\(id)-\($0)", mealId: id) })
    }

    @Test("hours fall in the editor's buckets, edges included")
    func slots() {
        #expect(MealTimeSlot(hour: 4) == .late)
        #expect(MealTimeSlot(hour: 5) == .breakfast)
        #expect(MealTimeSlot(hour: 10) == .breakfast)
        #expect(MealTimeSlot(hour: 11) == .lunch)
        #expect(MealTimeSlot(hour: 14) == .snack)
        #expect(MealTimeSlot(hour: 17) == .dinner)
        #expect(MealTimeSlot(hour: 22) == .late)
        #expect(MealTimeSlot(hour: 0) == .late)
    }

    @Test("a meal without a logged time goes by when it was created")
    func createdFallback() {
        let m = Fixture.meal(id: "x", createdAt: at(2026, 3, 10, 8), loggedAt: nil)
        #expect(MealTimeSlot.of(m) == .breakfast)
    }

    @Test("groups by slot in the day's order, newest first inside a group")
    func grouping() {
        let groups = PastMeals.grouped(
            [meal("b1", day: 8, hour: 8), meal("d1", day: 9, hour: 19), meal("b2", day: 9, hour: 7),
             meal("l1", day: 7, hour: 12)],
            preferred: nil, excluding: nil)
        #expect(groups.map(\.slot) == [.breakfast, .lunch, .dinner])
        #expect(groups[0].meals.map(\.id) == ["b2", "b1"])
    }

    @Test("the slot of the meal being filled comes first; that meal and empty meals are left out")
    func preferredAndExcluded() {
        let groups = PastMeals.grouped(
            [meal("b1", day: 8, hour: 8), meal("d1", day: 9, hour: 19), meal("target", day: 10, hour: 19),
             meal("empty", day: 9, hour: 20, items: 0)],
            preferred: .dinner, excluding: "target")
        #expect(groups.map(\.slot) == [.dinner, .breakfast])
        #expect(groups[0].meals.map(\.id) == ["d1"])
    }

    @Test("same day and time: ordered by id so the list never jumps")
    func stableTie() {
        let groups = PastMeals.grouped([meal("z", day: 9, hour: 12), meal("a", day: 9, hour: 12)],
                                       preferred: nil, excluding: nil)
        #expect(groups.first?.meals.map(\.id) == ["a", "z"])
    }

    @Test("nothing logged: no groups")
    func empty() {
        #expect(PastMeals.grouped([], preferred: .lunch, excluding: nil).isEmpty)
    }
}
