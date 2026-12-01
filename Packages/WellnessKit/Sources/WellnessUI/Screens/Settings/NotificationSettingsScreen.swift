import SwiftUI
#if canImport(UserNotifications)
import UserNotifications
#endif
import WellnessModels
import WellnessServices
import WellnessStores

public struct NotificationSettingsScreen: View {
    @Environment(CalendarFeatureStore.self) private var calendarStore
    @State private var prefs: NotificationPrefs
    @State private var permissionGranted = false
    @State private var restSound = Preferences().restTimerSoundEnabled
    @State private var restSeconds = Preferences().defaultRestTimeSeconds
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
                    String(localized: "mealReminders", bundle: .module) + ": \(prefs.mealLeadTime) " + String(localized: "minutesShort", bundle: .module),
                    value: $prefs.mealLeadTime,
                    in: 0...60,
                    step: 5
                )
                Stepper(
                    String(localized: "workoutReminders", bundle: .module) + ": \(prefs.workoutLeadTime) " + String(localized: "minutesShort", bundle: .module),
                    value: $prefs.workoutLeadTime,
                    in: 0...60,
                    step: 5
                )
                Stepper(
                    String(localized: "sleepReminders", bundle: .module) + ": \(prefs.sleepLeadTime) " + String(localized: "minutesShort", bundle: .module),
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

            if prefs.sleepEnabled {
                Section {
                    let reminder = Binding<Date>(
                        get: {
                            Calendar.wellnessGregorian.date(
                                bySettingHour: prefs.sleepReminderHour,
                                minute: prefs.sleepReminderMinute,
                                second: 0, of: .now
                            ) ?? .now
                        },
                        set: { date in
                            let cal = Calendar.wellnessGregorian
                            prefs.sleepReminderHour = cal.component(.hour, from: date)
                            prefs.sleepReminderMinute = cal.component(.minute, from: date)
                        }
                    )
                    DatePicker(String(localized: "reminderTime", bundle: .module), selection: reminder, displayedComponents: .hourAndMinute)
                } header: {
                    Text("sleepReminder", bundle: .module)
                }
            }

            Section {
                Toggle(String(localized: "notificationSound", bundle: .module), isOn: $prefs.soundEnabled)
            } header: {
                Text("sound", bundle: .module)
            } footer: {
                Text("soundDesc", bundle: .module)
            }

            // The in-workout rest alert has its own settings: they used to sit
            // behind a "Timer Sound" toggle that actually switched reminder sounds (FR-A).
            Section {
                Toggle(isOn: $restSound) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("timerSound", bundle: .module)
                        Text("timerSoundSubtitle", bundle: .module)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Toggle(String(localized: "vibration", bundle: .module), isOn: $prefs.vibrationEnabled)
                Stepper(value: $restSeconds, in: 15...600, step: 15) {
                    LabeledContent(String(localized: "defaultRestTime", bundle: .module),
                                   value: "\(restSeconds) \(String(localized: "secondsShort", bundle: .module))")
                }
            } header: {
                Text("restTimer", bundle: .module)
            }
        }
        .navigationTitle(Text("notifications", bundle: .module))
        .onChange(of: restSound) { _, on in Preferences().restTimerSoundEnabled = on }
        .onChange(of: restSeconds) { _, value in Preferences().defaultRestTimeSeconds = value }
        .onChange(of: prefs) { _, newPrefs in
            prefsStore.save(newPrefs)
        }
        // A changed preference must reach requests already pending — turning
        // meal reminders off used to leave them firing (NTF-6). Debounced so
        // dragging a stepper reschedules once.
        .task(id: prefs) {
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            await calendarStore.rescheduleNotifications()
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
            await calendarStore.rescheduleNotifications()
        }
        #else
        permissionGranted = true
        permissionChecked = true
        #endif
    }
}
