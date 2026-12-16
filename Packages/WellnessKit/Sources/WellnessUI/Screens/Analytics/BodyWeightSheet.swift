import SwiftUI
import SwiftData
import WellnessModels
import WellnessPersistence
import WellnessStores

/// Add / edit / delete body-weight entries (GAP-1). Reachable from the Analytics
/// body-weight card and the Dashboard weight card.
struct BodyWeightSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(HealthFeatureStore.self) private var health

    /// Called after any change so the presenting screen can refresh its data.
    var onChange: () -> Void = {}

    /// The app's shared store (ARC-9): one context for every writer.
    @Environment(BodyWeightFeatureStore.self) private var weightStore
    private var store: BodyWeightFeatureStore? { weightStore }
    @State private var editingId: String?
    @State private var weightText = ""
    @State private var date: Date = .now
    @State private var showInvalid = false
    @State private var isSaving = false

    private var parsedWeight: Double? {
        Double(weightText.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "."))
    }
    private var isValid: Bool {
        parsedWeight.map(BodyWeightFeatureStore.isValid(kg:)) ?? false
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        TextField(String(localized: "weight", bundle: .module), text: $weightText)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                            .multilineTextAlignment(.leading)
                        Text("kg", bundle: .module).foregroundStyle(.secondary)
                    }
                    DatePicker(String(localized: "date", bundle: .module),
                               selection: $date, in: ...Date.now)
                    if showInvalid && !isValid {
                        Text("analyticsWeightSheetError", bundle: .module)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                    Button {
                        Task { await save() }
                    } label: {
                        Text(editingId == nil ? "add" : "save", bundle: .module)
                            .frame(maxWidth: .infinity)
                    }
                    .disabled(isSaving)
                } header: {
                    Text(editingId == nil ? "analyticsLogWeight" : "editWeightEntry", bundle: .module)
                }

                Section {
                    if let entries = store?.entries, !entries.isEmpty {
                        ForEach(entries) { entry in
                            Button {
                                beginEditing(entry)
                            } label: {
                                HStack {
                                    Text(entry.recordedAt.formatted(date: .abbreviated, time: .shortened))
                                    Spacer()
                                    Text("\(String(format: "%.1f", entry.kg)) \(String(localized: "kg", bundle: .module))")
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .tint(.primary)
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    Task {
                                        if await store?.delete(id: entry.id) == true { onChange() }
                                    }
                                } label: {
                                    Label(String(localized: "delete", bundle: .module), systemImage: "trash")
                                }
                            }
                            .contextMenu {
                                Button { beginEditing(entry) } label: {
                                    Label(String(localized: "edit", bundle: .module), systemImage: "pencil")
                                }
                                Divider()
                                Button(role: .destructive) {
                                    Task {
                                        if await store?.delete(id: entry.id) == true { onChange() }
                                    }
                                } label: {
                                    Label(String(localized: "delete", bundle: .module), systemImage: "trash")
                                }
                            }
                        }
                    } else {
                        Text("noWeightData", bundle: .module).foregroundStyle(.secondary)
                    }
                } header: {
                    Text("weightHistory", bundle: .module)
                }
            }
            .navigationTitle(Text("analyticsLogWeight", bundle: .module))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: { Text("done", bundle: .module) }
                }
            }
            .alert(Text("somethingWentWrong", bundle: .module),
                   isPresented: Binding(get: { store?.didFail ?? false },
                                        set: { if !$0 { store?.didFail = false } })) {
                Button { } label: { Text("ok", bundle: .module) }
            } message: {
                Text("saveFailed", bundle: .module)
            }
            .task {
                await store?.load()
                if let latest = store?.latest, weightText.isEmpty {
                    weightText = String(format: "%.1f", latest.kg)
                }
            }
        }
    }

    private func beginEditing(_ entry: BodyWeightEntry) {
        editingId = entry.id
        weightText = String(format: "%.1f", entry.kg)
        date = entry.recordedAt
        showInvalid = false
    }

    private func save() async {
        guard !isSaving else { return }          // double-tap guard (DATA-12)
        guard let kg = parsedWeight, BodyWeightFeatureStore.isValid(kg: kg) else {
            showInvalid = true
            return
        }
        isSaving = true
        defer { isSaving = false }
        let ok: Bool
        if let id = editingId, let existing = store?.entries.first(where: { $0.id == id }) {
            var updated = existing
            updated.kg = kg
            updated.recordedAt = date
            ok = await store?.update(updated) ?? false
        } else {
            ok = await store?.add(kg: kg, at: date) ?? false
        }
        if ok {
            let isNew = editingId == nil
            let at = date
            editingId = nil
            showInvalid = false
            BodyWeightSaveFlow.finish(isNew: isNew, notify: onChange) { [health] in
                await health.record(weightKg: kg, at: at)
            }
        }
    }
}

/// After a weigh-in is saved, the presenting screen hears about it at once; the
/// Apple Health copy is written afterwards. Waiting for Health first left Home on
/// the old weight (and the Add button disabled) until the next refresh, which a
/// delete happened to trigger.
enum BodyWeightSaveFlow {
    @MainActor @discardableResult
    static func finish(isNew: Bool, notify: () -> Void,
                       mirror: @escaping @MainActor () async -> Void) -> Task<Void, Never>? {
        notify()
        guard isNew else { return nil }
        return Task { @MainActor in await mirror() }
    }
}
