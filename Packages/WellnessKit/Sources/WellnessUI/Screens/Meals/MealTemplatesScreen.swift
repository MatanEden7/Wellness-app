import SwiftUI
import WellnessModels
import WellnessStores
import WellnessDomain

public struct MealTemplatesScreen: View {
    @Environment(MealFeatureStore.self) private var mealStore
    @Environment(\.dismiss) private var dismiss

    public init() {}

    public var body: some View {
        List {
            if mealStore.mealTemplates.isEmpty {
                ContentUnavailableView(
                    String(localized: "noTemplates", bundle: .module),
                    systemImage: "doc.text",
                    description: Text("mealTemplatesEmpty", bundle: .module)
                )
            } else {
                ForEach(mealStore.mealTemplates) { template in
                    NavigationLink(value: AppRoute.mealTemplateEdit(id: template.id)) {
                        MealTemplateListRow(template: template)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) {
                            Task { await mealStore.attempt { try await mealStore.deleteMealTemplate(id: template.id) } }
                        } label: {
                            Label(String(localized: "delete", bundle: .module), systemImage: "trash")
                        }
                    }
                    .swipeActions(edge: .leading, allowsFullSwipe: false) {
                        Button {
                            Task { await mealStore.attempt { try await mealStore.toggleFavorite(id: template.id) } }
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
                            useTemplate(template)
                        } label: {
                            Label(String(localized: "useNow", bundle: .module), systemImage: "fork.knife")
                        }
                        Button {
                            Task { await mealStore.attempt { try await mealStore.toggleFavorite(id: template.id) } }
                        } label: {
                            Label(
                                String(localized: template.isFavorite ? "removeFromFavorites" : "addToFavorites", bundle: .module),
                                systemImage: template.isFavorite ? "star.slash" : "star.fill"
                            )
                        }
                        Button(role: .destructive) {
                            Task { await mealStore.attempt { try await mealStore.deleteMealTemplate(id: template.id) } }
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
        .navigationTitle(Text("mealTemplates", bundle: .module))
        .toolbar {
            ToolbarItem(placement: .automatic) {
                NavigationLink(value: AppRoute.mealTemplateEdit(id: nil)) {
                    Image(systemName: "plus")
                }
            }
        }
        .task {
            await mealStore.loadTemplates()
            await mealStore.loadFoods()
        }
        .alert(Text("somethingWentWrong", bundle: .module),
               isPresented: Binding(get: { mealStore.didFail },
                                    set: { if !$0 { mealStore.didFail = false } })) {
            Button { } label: { Text("ok", bundle: .module) }
        } message: {
            Text("saveFailed", bundle: .module)
        }
    }

    private func useTemplate(_ template: MealTemplate) {
        let meal = mealStore.mealFromTemplate(template)
        Task {
            await mealStore.attempt("log meal") { try await mealStore.addMeal(meal) }
            if !mealStore.didFail { dismiss() }
        }
    }
}

private struct MealTemplateListRow: View {
    let template: MealTemplate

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
            if let desc = template.description {
                Text(desc)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Text(countLabel(template.items.count, one: "itemsCountOne", other: "itemsCountOther"))
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 4)
    }
}
