import SwiftUI
import WellnessModels
import WellnessStores

struct AddSleepSheet: View {
    @Environment(SleepFeatureStore.self) private var sleepStore
    @Environment(\.dismiss) private var dismiss

    let existingEntry: SleepEntry?

    // Defaults describe "last night": bed 23:00 yesterday, wake 07:00 today. (Both
    // on today used to put wake before bed: Save disabled, duration 0.0: UI-2.)
    @State private var bedtime: Date = AddSleepSheet.defaultBedtime()
    @State private var wakeTime: Date = AddSleepSheet.defaultWakeTime()
    @State private var quality: Int = 3
    @State private var note = ""
    @State private var isSaving = false
    @State private var saveFailed = false

    static let maxDuration: TimeInterval = 24 * 3600

    static func defaultWakeTime(now: Date = .now, calendar cal: Calendar = .current) -> Date {
        // Never in the future (before 07:00 the default wake is "now").
        min(cal.date(bySettingHour: 7, minute: 0, second: 0, of: now) ?? now, now)
    }

    static func defaultBedtime(now: Date = .now, calendar cal: Calendar = .current) -> Date {
        let yesterday = cal.date(byAdding: .day, value: -1, to: now) ?? now
        return cal.date(bySettingHour: 23, minute: 0, second: 0, of: yesterday) ?? yesterday
    }

    /// Wake after bed, at most 24 h of sleep, nothing in the future (UI-11).
    static func isValid(bed: Date, wake: Date, now: Date = .now) -> Bool {
        let duration = wake.timeIntervalSince(bed)
        return duration > 0 && duration <= maxDuration && wake <= now
    }

    private var isValid: Bool { Self.isValid(bed: bedtime, wake: wakeTime) }

    private var isNew: Bool { existingEntry == nil }

    init(entry: SleepEntry? = nil) {
        self.existingEntry = entry
    }

    var body: some View {
        Form {
            Section {
                DatePicker(String(localized: "bedtime", bundle: .module), selection: $bedtime, in: ...Date.now)
                DatePicker(String(localized: "wakeTime", bundle: .module), selection: $wakeTime, in: ...Date.now)
                if !isValid {
                    Text("sleepInvalidRange", bundle: .module)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            Section {
                let hours = wakeTime.timeIntervalSince(bedtime) / 3600
                Text(String(format: "%.1f %@", max(0, hours), String(localized: "hoursUnit", bundle: .module)))
                    .font(.title2.bold())
                    .frame(maxWidth: .infinity)
            } header: {
                Text("durationLabel", bundle: .module)
            }

            Section {
                HStack(spacing: 8) {
                    ForEach(1...5, id: \.self) { star in
                        Button {
                            quality = star
                        } label: {
                            Image(systemName: star <= quality ? "star.fill" : "star")
                                .font(.title2)
                                .foregroundStyle(star <= quality ? .yellow : .secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
            } header: {
                Text("quality", bundle: .module)
            }

            Section {
                TextField(String(localized: "notesOptional", bundle: .module), text: $note, axis: .vertical)
                    .lineLimit(2...4)
            }
        }
        .navigationTitle(Text(isNew
            ? String(localized: "logSleep", bundle: .module)
            : String(localized: "editSleep", bundle: .module)))
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button { dismiss() } label: { Text("cancel", bundle: .module) }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button { Task { await save() } } label: { Text("save", bundle: .module) }
                    .disabled(isSaving || !isValid)
            }
        }
        .alert(Text("somethingWentWrong", bundle: .module), isPresented: $saveFailed) {
            Button { } label: { Text("ok", bundle: .module) }
        } message: {
            Text("saveFailed", bundle: .module)
        }
        .onAppear {
            if let e = existingEntry {
                bedtime = e.startedAt
                wakeTime = e.endedAt ?? .now
                quality = e.quality ?? 3
                note = e.note ?? ""
            }
        }
    }

    private func save() async {
        guard !isSaving, isValid else { return }   // double-tap guard (DATA-12)
        isSaving = true
        defer { isSaving = false }
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        // Editing starts from the stored entry so `sourceEventId` isn't dropped (DATA-3).
        var entry = existingEntry ?? SleepEntry(id: UUID().uuidString, startedAt: bedtime)
        entry.startedAt = bedtime
        entry.endedAt = wakeTime
        entry.quality = quality
        entry.note = trimmedNote.isEmpty ? nil : trimmedNote
        do {
            if isNew {
                try await sleepStore.insertSleep(entry)
            } else {
                try await sleepStore.updateSleep(entry)
            }
            dismiss()
        } catch {
            saveFailed = true
        }
    }
}
