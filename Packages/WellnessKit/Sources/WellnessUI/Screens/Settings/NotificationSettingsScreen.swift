import SwiftUI
#if canImport(UserNotifications)
import UserNotifications
#endif
import WellnessModels
import WellnessServices

public struct NotificationSettingsScreen: View {
    @State private var prefs: NotificationPrefs
    @State private var permissionGranted = false
    @State private var permissionChecked = false

    private let prefsStore: NotificationPreferencesStore
    private let scheduler: NotificationScheduler

    public init(
        prefsStore: NotificationPreferencesStore = NotificationPreferencesStore(),
        scheduler: NotificationScheduler = NotificationScheduler()
    ) {
        self.prefsStore = prefsStore
        self.scheduler = scheduler
        self._prefs = State(initialValue: prefsStore.load())
    }

    public var body: some View {
        Form {
            if permissionChecked && !permissionGranted {
                Section {
                    HStack {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.yellow)
                        Text("enableNotifications", bundle: .module)
                            .font(.subheadline)
                    }
                    #if os(iOS)
                    Button(String(localized: "notifications", bundle: .module)) {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                    #endif
                }
            }

            Section {
                Toggle(String(localized: "mealReminders", bundle: .module), isOn: $prefs.mealsEnabled)
                Toggle(String(localized: "workoutReminders", bundle: .module), isOn: $prefs.workoutsEnabled)
                Toggle(String(localized: "sleepReminders", bundle: .module), isOn: $prefs.sleepEnabled)
            } header: {
                Text("reminders", bundle: .module)
            }

            Section {
                Stepper(
                    String(localized: "mealReminders", bundle: .module) + ": \(prefs.mealLeadTime) min",
                    value: $prefs.mealLeadTime,
                    in: 0...60,
                    step: 5
                )
                Stepper(
                    String(localized: "workoutReminders", bundle: .module) + ": \(prefs.workoutLeadTime) min",
                    value: $prefs.workoutLeadTime,
                    in: 0...60,
                    step: 5
                )
                Stepper(
                    String(localized: "sleepReminders", bundle: .module) + ": \(prefs.sleepLeadTime) min",
                    value: $prefs.sleepLeadTime,
                    in: 0...60,
                    step: 5
                )
            } header: {
                Text("timing", bundle: .module)
            }

            Section {
                Toggle(String(localized: "enableQuietHours", bundle: .module), isOn: $prefs.quietHoursEnabled)
                if prefs.quietHoursEnabled {
                    let quietStart = Binding<Date>(
                        get: {
                            Calendar.current.date(
                                bySettingHour: prefs.quietHoursStartHour,
                                minute: prefs.quietHoursStartMinute,
                                second: 0, of: .now
                            ) ?? .now
                        },
                        set: { date in
                            let cal = Calendar.current
                            prefs.quietHoursStartHour = cal.component(.hour, from: date)
                            prefs.quietHoursStartMinute = cal.component(.minute, from: date)
                        }
                    )
                    let quietEnd = Binding<Date>(
                        get: {
                            Calendar.current.date(
                                bySettingHour: prefs.quietHoursEndHour,
                                minute: prefs.quietHoursEndMinute,
                                second: 0, of: .now
                            ) ?? .now
                        },
                        set: { date in
                            let cal = Calendar.current
                            prefs.quietHoursEndHour = cal.component(.hour, from: date)
                            prefs.quietHoursEndMinute = cal.component(.minute, from: date)
                        }
                    )
                    DatePicker(String(localized: "start", bundle: .module), selection: quietStart, displayedComponents: .hourAndMinute)
                    DatePicker(String(localized: "end", bundle: .module), selection: quietEnd, displayedComponents: .hourAndMinute)
                }
            } header: {
                Text("quietHours", bundle: .module)
            } footer: {
                Text("quietHoursDesc", bundle: .module)
            }

            Section {
                Toggle(String(localized: "timerSound", bundle: .module), isOn: $prefs.soundEnabled)
            } header: {
                Text("sound", bundle: .module)
            } footer: {
                Text("soundDesc", bundle: .module)
            }
        }
        .navigationTitle(Text("notifications", bundle: .module))
        .onChange(of: prefs) { _, newPrefs in
            prefsStore.save(newPrefs)
        }
        .task {
            await checkPermission()
        }
    }

    private func checkPermission() async {
        #if os(iOS)
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        permissionGranted = settings.authorizationStatus == .authorized
        permissionChecked = true

        if settings.authorizationStatus == .notDetermined {
            permissionGranted = (try? await scheduler.requestPermission()) ?? false
        }
        #else
        permissionGranted = true
        permissionChecked = true
        #endif
    }
}
