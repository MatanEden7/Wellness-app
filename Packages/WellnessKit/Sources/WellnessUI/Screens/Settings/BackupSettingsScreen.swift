import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import os
import WellnessPersistence
import WellnessServices
import WellnessStores
#if canImport(UserNotifications)
import UserNotifications
#endif

/// Export / import / delete-everything (UI-1). Talks to the store through the
/// SwiftData container the app already puts in the environment, so it needs no
/// extra injection.
public struct BackupSettingsScreen: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(ProfileFeatureStore.self) private var profileStore
    @Environment(MealFeatureStore.self) private var mealStore
    @Environment(WorkoutFeatureStore.self) private var workoutStore
    @Environment(SleepFeatureStore.self) private var sleepStore
    @Environment(CalendarFeatureStore.self) private var calendarStore
    @Environment(\.proFeatures) private var proFeatures
    @Environment(FastingFeatureStore.self) private var fastingStore: FastingFeatureStore?
    @Environment(MeasurementFeatureStore.self) private var measurementStore: MeasurementFeatureStore?

    @State private var isWorking = false
    @State private var shareItem: ShareItem?
    /// Kept separately: by the time `onDismiss` runs, `shareItem` is already nil.
    @State private var exportedURL: URL?
    @State private var showImporter = false
    @State private var showDeleteConfirm = false
    /// "Export a backup first" was chosen: ask about deleting again once the share
    /// sheet closes.
    @State private var deleteAfterExport = false
    @State private var result: ResultMessage?

    private static let log = Logger(subsystem: "com.matan.wellnessx", category: "backup")
    /// Tombstones older than this can no longer matter to any device that syncs.
    private static let tombstoneHorizon: TimeInterval = 30 * 24 * 3600

    public init() {}

    struct ShareItem: Identifiable {
        let id = UUID()
        let url: URL
    }

    struct ResultMessage: Identifiable {
        let id = UUID()
        let title: LocalizedStringKey
        let message: LocalizedStringKey
    }

    public var body: some View {
        Form {
            Section {
                Button {
                    Task { await export() }
                } label: {
                    Label(String(localized: "exportAllData", bundle: .module), systemImage: "square.and.arrow.up")
                }
                .disabled(isWorking)
            } header: {
                Text("exportSection", bundle: .module)
            } footer: {
                // The export is plaintext JSON of health data (SEC-2).
                VStack(alignment: .leading, spacing: 4) {
                    Text("backupUnencryptedNote", bundle: .module)
                    // Progress photos stay on the device (F5 measurements).
                    if proFeatures.measurements {
                        Text("backupPhotosNote", bundle: .module)
                    }
                }
            }

            Section {
                Button {
                    showImporter = true
                } label: {
                    Label(String(localized: "importData", bundle: .module), systemImage: "square.and.arrow.down")
                }
                .disabled(isWorking)
            } header: {
                Text("import", bundle: .module)
            }

            if ReleaseScope.separateDeleteButtons {
                // The old button, parked with Profile → Delete Profile (FR-E).
                Section {
                    Button(role: .destructive) {
                        showDeleteConfirm = true
                    } label: {
                        Label(String(localized: "deleteAllData", bundle: .module), systemImage: "trash")
                    }
                    .disabled(isWorking)
                } header: {
                    Text("dangerZone", bundle: .module)
                }
            } else {
                Section {
                    Button(role: .destructive) {
                        showDeleteConfirm = true
                    } label: {
                        Label(String(localized: "deleteMyData", bundle: .module), systemImage: "trash")
                    }
                    .disabled(isWorking)
                    .accessibilityIdentifier("backup.deleteMyData")
                } footer: {
                    Text("deleteMyDataFooter", bundle: .module)
                }
            }
        }
        .navigationTitle(Text("backupAndRestore", bundle: .module))
        .sheet(item: $shareItem, onDismiss: removeSharedFile) { item in
            #if canImport(UIKit)
            ActivityView(url: item.url)
                .presentationDetents([.medium, .large])
            #else
            Text(item.url.lastPathComponent)
            #endif
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { picked in
            if case .success(let url) = picked {
                Task { await importBackup(from: url) }
            } else if case .failure(let error) = picked {
                Self.log.error("file picker failed: \(String(describing: error), privacy: .public)")
                result = ResultMessage(title: "importData", message: "backupImportFailed")
            }
        }
        .confirmationDialog(
            Text(ReleaseScope.separateDeleteButtons ? "deleteAllDataQuestion" : "deleteMyDataQuestion", bundle: .module),
            isPresented: $showDeleteConfirm, titleVisibility: .visible
        ) {
            if ReleaseScope.separateDeleteButtons {
                Button(role: .destructive) {
                    Task { await deleteEverything() }
                } label: { Text("deleteEverything", bundle: .module) }
            } else {
                Button {
                    deleteAfterExport = true
                    Task { await export() }
                } label: { Text("deleteMyDataExportFirst", bundle: .module) }
                Button(role: .destructive) {
                    Task { await resetApp() }
                } label: { Text("deleteMyDataConfirm", bundle: .module) }
            }
        } message: {
            Text(ReleaseScope.separateDeleteButtons ? "deleteAllWarning" : "deleteMyDataWarning", bundle: .module)
        }
        .alert(item: $result) { r in
            Alert(title: Text(r.title, bundle: .module),
                  message: Text(r.message, bundle: .module),
                  dismissButton: .default(Text("ok", bundle: .module)))
        }
        .task { await purgeOldTombstones() }
    }

    // MARK: - Actions

    private func makeStore() -> SwiftDataStore {
        SwiftDataStore(modelContainer: modelContext.container)
    }

    private func makeService(_ store: SwiftDataStore) -> BackupService {
        BackupService(
            food: store, meal: store, mealTemplate: store, exercise: store,
            workoutTemplate: store, workoutSession: store, sleep: store,
            bodyWeight: store, event: store, profile: store, occurrence: store, prefs: Preferences(),
            water: store, fasting: store, measurements: store
        )
    }

    private func export() async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            let url = try await makeService(makeStore()).exportToTemporaryFile()
            exportedURL = url
            shareItem = ShareItem(url: url)
        } catch {
            deleteAfterExport = false
            Self.log.error("export failed: \(String(describing: error), privacy: .public)")
            result = ResultMessage(title: "exportData", message: "backupExportFailed")
        }
    }

    /// The temp export must not outlive the share sheet (SEC-2).
    private func removeSharedFile() {
        if let url = exportedURL { BackupService.removeExportFile(url) }
        exportedURL = nil
        if deleteAfterExport {
            deleteAfterExport = false
            showDeleteConfirm = true
        }
    }

    private func importBackup(from url: URL) async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            try await makeService(makeStore()).importFromJSON(data)
            clearPendingNotifications()
            await reloadStores()
            // Imported events need their reminders back.
            await calendarStore.rescheduleNotifications()
            result = ResultMessage(title: "importData", message: "backupImportSuccess")
        } catch BackupError.invalidFormat {
            result = ResultMessage(title: "importData", message: "backupInvalidFile")
        } catch BackupError.unsupportedVersion {
            result = ResultMessage(title: "importData", message: "backupNewerVersion")
        } catch {
            Self.log.error("import failed: \(String(describing: error), privacy: .public)")
            result = ResultMessage(title: "importData", message: "backupImportFailed")
        }
    }

    private func deleteEverything() async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            // Hard-deletes every user table, the profile included.
            try await makeStore().deleteAllData()
            Preferences().removeAll()
            // The catalog is gone too, so the next onboarding must seed again —
            // otherwise setup_version says "done" and the app has no foods (SET-1).
            SetupFlags.resetSetup()
            clearPendingNotifications()
            await reloadStores()
            result = ResultMessage(title: "deleteAllData", message: "backupDeleteDone")
        } catch {
            Self.log.error("delete failed: \(String(describing: error), privacy: .public)")
            result = ResultMessage(title: "deleteAllData", message: "backupDeleteFailed")
        }
    }

    /// "Delete all my data" (FR-E): the database, every setting, the widgets'
    /// snapshot and every pending reminder. With no profile left, the root view
    /// shows onboarding — a fresh install.
    private func resetApp() async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            try await makeStore().deleteAllData()
        } catch {
            Self.log.error("reset failed: \(String(describing: error), privacy: .public)")
            result = ResultMessage(title: "deleteMyData", message: "backupDeleteFailed")
            return
        }
        AppReset.clearSettings()
        // Progress photos are files, not rows: they go too.
        (measurementStore?.photos ?? ProgressPhotoStore()).deleteAll()
        await calendarStore.cancelAllNotifications()
        clearPendingNotifications()
        clearDeliveredNotifications()
        await reloadStores()
    }

    private func clearDeliveredNotifications() {
        #if canImport(UserNotifications)
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
        #endif
    }

    private func clearPendingNotifications() {
        #if canImport(UserNotifications)
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        #endif
    }

    private func reloadStores() async {
        await profileStore.load()
        await mealStore.load()
        await mealStore.loadFoods()
        await mealStore.loadTemplates()
        await workoutStore.load()
        await workoutStore.loadExercises()
        await sleepStore.load()
        await calendarStore.load()
        await fastingStore?.refreshNotification()
        await measurementStore?.load()
    }

    /// Housekeeping: drop tombstones past the sync horizon (DATA-5). Opening this
    /// screen is a cheap, infrequent place to do it.
    private func purgeOldTombstones() async {
        do {
            try await makeStore().purgeTombstones(
                olderThan: Date.now.addingTimeInterval(-Self.tombstoneHorizon))
        } catch {
            Self.log.error("tombstone purge failed: \(String(describing: error), privacy: .public)")
        }
    }
}

#if canImport(UIKit)
import UIKit

/// The system share sheet for a file URL.
private struct ActivityView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
#endif
