import Testing
import Foundation
import WellnessServices
@testable import WellnessUI

/// The reminder buttons' words come from the string catalog (P2).
@Suite("NotificationCategoryCopy.catalog")
struct NotificationCategoryCopyTests {

    @Test("every button title is a catalog entry, not its raw key")
    func resolved() {
        let copy = NotificationCategoryCopy.catalog
        let all = [copy.hiddenPreview, copy.mealDone, copy.workoutStart, copy.workoutDone, copy.sleepStart,
                   copy.sleepStop, copy.snooze10, copy.snooze30, copy.skipToday, copy.skipTonight]
        for title in all {
            #expect(!title.isEmpty)
            #expect(!title.hasPrefix("notifAction"), "\(title)")
        }
        #expect(Set(all).count == all.count)
        #expect(copy.workoutDone == String(localized: "notifActionWorkoutDone", bundle: .module))
    }
}
