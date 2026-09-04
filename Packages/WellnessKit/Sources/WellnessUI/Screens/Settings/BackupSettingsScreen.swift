import SwiftUI

public struct BackupSettingsScreen: View {
    @State private var showExportConfirm = false
    @State private var showImportPicker = false
    @State private var showDeleteConfirm = false

    public init() {}

    public var body: some View {
        Form {
            Section {
                Button {
                    showExportConfirm = true
                } label: {
                    Label(String(localized: "exportAllData", bundle: .module), systemImage: "square.and.arrow.up")
                }
            } header: {
                Text("exportSection", bundle: .module)
            }

            Section {
                Button {
                    showImportPicker = true
                } label: {
                    Label(String(localized: "importData", bundle: .module), systemImage: "square.and.arrow.down")
                }
            } header: {
                Text("import", bundle: .module)
            }

            Section {
                Button(role: .destructive) {
                    showDeleteConfirm = true
                } label: {
                    Label(String(localized: "deleteAllData", bundle: .module), systemImage: "trash")
                }
            } header: {
                Text("dangerZone", bundle: .module)
            }
        }
        .navigationTitle(Text("backupAndRestore", bundle: .module))
        .alert(Text("exportData", bundle: .module), isPresented: $showExportConfirm) {
            Button { } label: { Text("ok", bundle: .module) }
        } message: {
            Text("dataExportSoon", bundle: .module)
        }
        .alert(Text("importData", bundle: .module), isPresented: $showImportPicker) {
            Button { } label: { Text("ok", bundle: .module) }
        } message: {
            Text("dataImportSoon", bundle: .module)
        }
        .confirmationDialog(Text("deleteAllDataQuestion", bundle: .module), isPresented: $showDeleteConfirm) {
            Button(role: .destructive) { } label: { Text("deleteEverything", bundle: .module) }
        } message: {
            Text("deleteAllWarning", bundle: .module)
        }
    }
}
