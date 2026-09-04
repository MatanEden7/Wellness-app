import SwiftUI
import WellnessModels
import WellnessStores

struct AddSleepSheet: View {
    @Environment(SleepFeatureStore.self) private var sleepStore
    @Environment(\.dismiss) private var dismiss

    let existingEntry: SleepEntry?

    @State private var bedtime: Date = Calendar.current.date(
        bySettingHour: 23, minute: 0, second: 0, of: .now
    ) ?? .now
    @State private var wakeTime: Date = Calendar.current.date(
        bySettingHour: 7, minute: 0, second: 0, of: .now
    ) ?? .now
    @State private var quality: Int = 3
    @State private var note = ""
    @State private var isSaving = false

    private var isNew: Bool { existingEntry == nil }

    init(entry: SleepEntry? = nil) {
        self.existingEntry = entry
    }

    var body: some View {
        Form {
            Section {
                DatePicker(String(localized: "bedtime", bundle: .module), selection: $bedtime)
                DatePicker(String(localized: "wakeTime", bundle: .module), selection: $wakeTime)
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
                    .disabled(isSaving || wakeTime <= bedtime)
            }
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
        isSaving = true
        defer { isSaving = false }
        let entry = SleepEntry(
            id: existingEntry?.id ?? UUID().uuidString,
            startedAt: bedtime,
            endedAt: wakeTime,
            quality: quality,
            note: note.isEmpty ? nil : note
        )
        if isNew {
            try? await sleepStore.insertSleep(entry)
        } else {
            try? await sleepStore.updateSleep(entry)
        }
        dismiss()
    }
}
