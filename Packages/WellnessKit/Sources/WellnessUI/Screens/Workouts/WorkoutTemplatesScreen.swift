import SwiftUI
import WellnessModels
import WellnessStores

public struct WorkoutTemplatesScreen: View {
    @Environment(WorkoutFeatureStore.self) private var workoutStore

    public init() {}

    public var body: some View {
        List {
            if workoutStore.templates.isEmpty {
                ContentUnavailableView(
                    String(localized: "noTemplates", bundle: .module),
                    systemImage: "dumbbell",
                    description: Text("completeOnboarding", bundle: .module)
                )
            } else {
                ForEach(workoutStore.templates) { template in
                    NavigationLink(value: AppRoute.workoutTemplateEdit(id: template.id)) {
                        WorkoutTemplateFullRow(template: template)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) {
                            Task { await workoutStore.perform("deleteTemplate") { try await workoutStore.deleteTemplate(id: template.id) } }
                        } label: {
                            Label(String(localized: "delete", bundle: .module), systemImage: "trash")
                        }
                    }
                    .swipeActions(edge: .leading, allowsFullSwipe: false) {
                        Button {
                            Task { await workoutStore.perform("toggleFavorite") { try await workoutStore.toggleFavorite(id: template.id) } }
                        } label: {
                            Label(
                                String(localized: template.isFavorite ? "removeFromFavorites" : "addToFavorites", bundle: .module),
                                systemImage: template.isFavorite ? "star.slash" : "star.fill"
                            )
                        }
                        .tint(.yellow)
                    }
                    .contextMenu {
                        Button {
                            Task { await workoutStore.perform("startSession") { try await workoutStore.startSession(templateId: template.id) } }
                        } label: {
                            Label(String(localized: "start", bundle: .module), systemImage: "play.fill")
                        }
                        Button {
                            Task { await workoutStore.perform("toggleFavorite") { try await workoutStore.toggleFavorite(id: template.id) } }
                        } label: {
                            Label(
                                String(localized: template.isFavorite ? "removeFromFavorites" : "addToFavorites", bundle: .module),
                                systemImage: template.isFavorite ? "star.slash" : "star.fill"
                            )
                        }
                        Button(role: .destructive) {
                            Task { await workoutStore.perform("deleteTemplate") { try await workoutStore.deleteTemplate(id: template.id) } }
                        } label: {
                            Label(String(localized: "delete", bundle: .module), systemImage: "trash")
                        }
                    }
                }
            }
        }
        #if os(iOS)
        .listRowSpacing(2)
        #endif
        .alert(
            Text("error", bundle: .module),
            isPresented: Binding(
                get: { workoutStore.lastError != nil },
                set: { if !$0 { workoutStore.clearError() } }
            )
        ) {
            Button(String(localized: "ok", bundle: .module)) { workoutStore.clearError() }
        } message: {
            Text("errorSaveGeneric", bundle: .module)
        }
        .navigationTitle(Text("allTemplates", bundle: .module))
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                NavigationLink(value: AppRoute.workoutTemplateEdit(id: nil)) {
                    Image(systemName: "plus")
                }
            }
        }
    }
}

struct WorkoutTemplateFullRow: View {
    let template: WorkoutTemplate

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                if template.isFavorite {
                    Image(systemName: "star.fill")
                        .font(.caption)
                        .foregroundStyle(.yellow)
                }
                Text(template.name)
                    .font(.headline)
            }
            HStack {
                Text("\(template.exercises.count) \(String(localized: "exercises", bundle: .module))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if template.origin == .generated {
                    Text("generated", bundle: .module)
                        .font(.caption2)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.fill.tertiary)
                        .clipShape(Capsule())
                }
            }
        }
        .padding(.vertical, 2)
    }
}
