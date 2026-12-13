import Foundation

/// One ingredient of a recipe: a food and its amount in the food's stored units
/// (the same `amount` a `MealItem` / `MealTemplateItem` carries).
public struct RecipeComponent: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var foodId: String
    public var amount: Double

    public init(id: String, foodId: String, amount: Double) {
        self.id = id
        self.foodId = foodId
        self.amount = amount
    }
}

/// A dish built from foods with amounts (L11): shakshuka, majadra.
///
/// The shape is shared by the user's own recipes and catalog recipes (a later
/// Tzameret import): ingredients, how many servings the pot makes and, when
/// known, the cooked total weight. A recipe is logged through its `FoodItem`
/// (same `id`), whose per-unit values are a snapshot of the recipe's nutrition:
/// per serving, or per 100 g when the cooked weight is known. Logged meal items
/// keep their own numbers, so editing a recipe never changes past meals.
///
/// Stored without a schema change: the food row plus a meal-template row with
/// `origin == .recipe` holding the ingredients (see `RecipeCodec`).
public struct Recipe: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var components: [RecipeComponent]
    /// How many servings the recipe makes; at least 1 when saved.
    public var servings: Double
    /// Total weight of the cooked dish in grams; nil when not weighed.
    public var cookedGrams: Double?
    public var category: FoodCategory
    public var isFavorite: Bool
    public var createdAt: Date
    public var updatedAt: Date

    /// Prefix of every recipe id (food and template alike).
    public static let idPrefix = "recipe-"

    public init(
        id: String,
        name: String,
        components: [RecipeComponent] = [],
        servings: Double = 1,
        cookedGrams: Double? = nil,
        category: FoodCategory = .preparedDishes,
        isFavorite: Bool = false,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.components = components
        self.servings = servings
        self.cookedGrams = cookedGrams
        self.category = category
        self.isFavorite = isFavorite
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    /// A fresh recipe id.
    public static func makeId(_ uuid: UUID = UUID()) -> String { idPrefix + uuid.uuidString }

    /// True when a food id names a recipe's food.
    public static func isRecipeId(_ id: String) -> Bool { id.hasPrefix(idPrefix) }
}
