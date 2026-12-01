import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessServices

@Suite("NotificationPrefs")
struct NotificationPrefsTests {

    @Test func notificationPrefsQuietHours() {
        var p = NotificationPrefs()
        p.quietHoursEnabled = true
        p.quietHoursStartHour = 22
        p.quietHoursStartMinute = 0
        p.quietHoursEndHour = 7
        p.quietHoursEndMinute = 0

        let late = at(2026, 3, 10, 23, 0)
        let early = at(2026, 3, 10, 6, 30)
        let afternoon = at(2026, 3, 10, 14, 0)

        #expect(p.isQuietTime(late))
        #expect(p.isQuietTime(early))
        #expect(!p.isQuietTime(afternoon))
    }

    @Test("quiet hours are off unless enabled, whatever the window says")
    func quietHoursOff() {
        let p = NotificationPrefs(quietHoursEnabled: false)
        #expect(!p.isQuietTime(at(2026, 3, 10, 23, 0)))
    }

    @Test("a window that does not cross midnight is quiet inside it and not at its end")
    func sameDayWindow() {
        let p = NotificationPrefs(
            quietHoursEnabled: true, quietHoursStartHour: 13, quietHoursStartMinute: 0,
            quietHoursEndHour: 15, quietHoursEndMinute: 30)
        #expect(!p.isQuietTime(at(2026, 3, 10, 12, 59)))
        #expect(p.isQuietTime(at(2026, 3, 10, 13, 0)))      // start is inside
        #expect(p.isQuietTime(at(2026, 3, 10, 15, 29)))
        #expect(!p.isQuietTime(at(2026, 3, 10, 15, 30)))    // end is outside
    }

    @Test("lead time and enablement are read per event type", arguments: [
        (EventType.meal, 10, true), (.workout, 20, false), (.sleep, 30, true),
    ])
    func perType(type: EventType, lead: Int, enabled: Bool) {
        let p = NotificationPrefs(
            mealsEnabled: true, workoutsEnabled: false, sleepEnabled: true,
            mealLeadTime: 10, workoutLeadTime: 20, sleepLeadTime: 30)
        #expect(p.leadTime(for: type) == lead)
        #expect(p.isEnabled(for: type) == enabled)
    }
}

@Suite("NotificationPreferencesStore")
struct NotificationPreferencesStoreTests {

    @Test func notificationPrefsStore() {
        let store = NotificationPreferencesStore(defaults: TestDefaults.make())

        var p = store.load()
        #expect(p.mealsEnabled)
        #expect(p.soundEnabled)
        #expect(p.mealLeadTime == 0)

        p.mealsEnabled = false
        p.mealLeadTime = 15
        store.save(p)

        let reloaded = store.load()
        #expect(!reloaded.mealsEnabled)
        #expect(reloaded.mealLeadTime == 15)
    }

    @Test("an empty store loads the documented defaults")
    func defaults() {
        #expect(NotificationPreferencesStore(defaults: TestDefaults.make()).load() == NotificationPrefs())
    }

    @Test("every field survives save then load")
    func roundTripsEveryField() {
        let store = NotificationPreferencesStore(defaults: TestDefaults.make())
        let p = NotificationPrefs(
            mealsEnabled: false, workoutsEnabled: false, sleepEnabled: false,
            mealLeadTime: 5, workoutLeadTime: 10, sleepLeadTime: 15,
            sleepGoalHours: 7.5, sleepReminderHour: 21, sleepReminderMinute: 45,
            quietHoursEnabled: true, quietHoursStartHour: 23, quietHoursStartMinute: 15,
            quietHoursEndHour: 6, quietHoursEndMinute: 20,
            soundEnabled: false, vibrationEnabled: false)
        store.save(p)
        #expect(store.load() == p)
    }
}
