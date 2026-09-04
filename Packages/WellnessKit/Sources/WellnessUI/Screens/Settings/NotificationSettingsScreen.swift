import SwiftUI
import WellnessModels

public struct NotificationSettingsScreen: View {
    @State private var mealReminders = true
    @State private var workoutReminders = true
    @State private var sleepReminders = true
    @State private var reminderTime = Calendar.current.date(bySettingHour: 8, minute: 0, second: 0, of: .now) ?? .now
    @State private var quietHoursEnabled = false
    @State private var quietStart = Calendar.current.date(bySettingHour: 22, minute: 0, second: 0, of: .now) ?? .now
    @State private var quietEnd = Calendar.current.date(bySettingHour: 7, minute: 0, second: 0, of: .now) ?? .now

    public init() {}

    public var body: some View {
        Form {
            Section {
                Toggle(String(localized: "mealReminders", bundle: .module), isOn: $mealReminders)
                Toggle(String(localized: "workoutReminders", bundle: .module), isOn: $workoutReminders)
                Toggle(String(localized: "sleepReminders", bundle: .module), isOn: $sleepReminders)
            } header: {
                Text("reminders", bundle: .module)
            }

            Section {
                DatePicker(String(localized: "defaultReminderTime", bundle: .module), selection: $reminderTime, displayedComponents: .hourAndMinute)
            } header: {
                Text("timing", bundle: .module)
            }

            Section {
                Toggle(String(localized: "enableQuietHours", bundle: .module), isOn: $quietHoursEnabled)
                if quietHoursEnabled {
                    DatePicker(String(localized: "start", bundle: .module), selection: $quietStart, displayedComponents: .hourAndMinute)
                    DatePicker(String(localized: "end", bundle: .module), selection: $quietEnd, displayedComponents: .hourAndMinute)
                }
            } header: {
                Text("quietHours", bundle: .module)
            }
        }
        .navigationTitle(Text("notifications", bundle: .module))
    }
}
