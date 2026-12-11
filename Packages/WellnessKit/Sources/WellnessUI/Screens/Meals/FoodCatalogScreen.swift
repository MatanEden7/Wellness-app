import SwiftUI
import WellnessModels
import WellnessStores
import WellnessDomain

public struct FoodCatalogScreen: View {
    @Environment(MealFeatureStore.self) private var mealStore

    @State private var searchText = ""
    @State private var showStarter = true
    @State private var editingFood: FoodItem?
    @State private var showNewFood = false

    public init() {}

    public var body: some View {
        List {
            Picker(String(localized: "source", bundle: .module), selection: $showStarter) {
                Text("categoryAll", bundle: .module).tag(true)
                Text("custom", bundle: .module).tag(false)
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
            .padding(.horizontal)

            ForEach(filteredFoods) { food in
                Button {
                    editingFood = food
                } label: {
                    FoodRow(food: food)
                }
                .tint(.primary)
                .swipeActions(edge: .trailing) {
                    if !food.isStarter {
                        Button(role: .destructive) {
                            Task { await mealStore.attempt { try await mealStore.deleteFood(id: food.id) } }
                        } label: {
                            Label(String(localized: "delete", bundle: .module), systemImage: "trash")
                        }
                    }
                }
                .contextMenu {
                    Button { editingFood = food } label: {
                        Label(String(localized: "edit", bundle: .module), systemImage: "pencil")
                    }
                    // Starter foods can be edited but not deleted, as with the swipe.
                    if !food.isStarter {
                        Divider()
                        Button(role: .destructive) {
                            Task { await mealStore.attempt { try await mealStore.deleteFood(id: food.id) } }
                        } label: {
                            Label(String(localized: "delete", bundle: .module), systemImage: "trash")
                        }
                    }
                }
            }
        }
        .navigationTitle(Text("foodCatalog", bundle: .module))
        .searchable(text: $searchText, prompt: Text("searchFoods", bundle: .module))
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button {
                    showNewFood = true
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .sheet(item: $editingFood) { food in
            NavigationStack {
                FoodEditorSheet(food: food)
            }
        }
        .sheet(isPresented: $showNewFood) {
            NavigationStack {
                FoodEditorSheet(food: nil)
            }
        }
        .task { await mealStore.loadFoods() }
        .alert(Text("somethingWentWrong", bundle: .module),
               isPresented: Binding(get: { mealStore.didFail },
                                    set: { if !$0 { mealStore.didFail = false } })) {
            Button { } label: { Text("ok", bundle: .module) }
        } message: {
            Text("saveFailed", bundle: .module)
        }
    }

    private var filteredFoods: [FoodItem] {
        var result = mealStore.foods
        if !showStarter {
            result = result.filter { !$0.isStarter }
        }
        if !searchText.isEmpty {
            let query = searchText.lowercased()
            result = result.filter { $0.name.lowercased().contains(query) }
        }
        return result
    }
}
