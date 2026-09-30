import Foundation
import WellnessModels

public enum RecipeRole: Sendable {
    case protein, leanProtein, carb, fat, produce
    /// Roles used only by a `CarbSwap`: a second vegetable / second fat source
    /// that takes the place of the carb slot.
    case extraProduce, extraFat
}

public enum MealSlotKind: Sendable {
    case breakfast, main, snack
}

public struct RecipeSlot: Sendable {
    public let role: RecipeRole
    public let candidates: [String]
    public let required: Bool

    public init(_ role: RecipeRole, _ candidates: [String], required: Bool = true) {
        self.role = role; self.candidates = candidates; self.required = required
    }
}

/// How a recipe reads on a low-carb diet (DOM-1): the carb slot is dropped and
/// `slots` (extra vegetables, another fat source) take its place, under a title
/// that no longer promises rice or toast.
public struct CarbSwap: Sendable {
    public let name: String
    public let nameHe: String
    public let description: String
    public let descriptionHe: String
    public let slots: [RecipeSlot]

    public init(_ name: String, nameHe: String, description: String, descriptionHe: String, _ slots: [RecipeSlot]) {
        self.name = name; self.nameHe = nameHe
        self.description = description; self.descriptionHe = descriptionHe
        self.slots = slots
    }
}

public struct MealRecipe: Sendable {
    public let name: String
    public let nameHe: String?
    public let kind: MealSlotKind
    public let slots: [RecipeSlot]
    public let description: String?
    public let descriptionHe: String?
    public let carbSwap: CarbSwap?

    public init(
        _ name: String, _ kind: MealSlotKind, _ slots: [RecipeSlot],
        description: String? = nil, nameHe: String? = nil, descriptionHe: String? = nil,
        carbSwap: CarbSwap? = nil
    ) {
        self.name = name; self.kind = kind; self.slots = slots
        self.description = description; self.nameHe = nameHe; self.descriptionHe = descriptionHe
        self.carbSwap = carbSwap
    }

    public var hasCarbSlot: Bool { slots.contains { $0.role == .carb } }

    /// The recipe with its carb slot replaced by the swap (nil when it has none).
    public func swappedForLowCarb() -> MealRecipe? {
        guard let swap = carbSwap else { return nil }
        return MealRecipe(
            swap.name, kind, slots.filter { $0.role != .carb } + swap.slots,
            description: swap.description, nameHe: swap.nameHe, descriptionHe: swap.descriptionHe
        )
    }
}

public enum MealRecipes: Sendable {

    public static let breakfast: [MealRecipe] = [
        MealRecipe("Eggs & Toast", .breakfast, [
            RecipeSlot(.protein, ["Eggs"]),
            RecipeSlot(.leanProtein, ["Egg Whites"], required: false),
            RecipeSlot(.carb, ["Whole Wheat Bread", "Oats"]),
            RecipeSlot(.fat, ["Avocado", "Butter", "Olive Oil"], required: false),
            RecipeSlot(.produce, ["Spinach", "Tomato"], required: false),
        ], description: "Eggs with toast, avocado and greens",
           nameHe: "ביצים וטוסט", descriptionHe: "ביצים עם טוסט, אבוקדו וירקות",
           carbSwap: CarbSwap("Eggs, Avocado & Greens", nameHe: "ביצים, אבוקדו וירוקים",
                              description: "Eggs with avocado and sautéed greens", descriptionHe: "ביצים עם אבוקדו וירוקים מוקפצים", [
                RecipeSlot(.extraProduce, ["Spinach", "Mushrooms", "Zucchini", "Asparagus"], required: false),
                RecipeSlot(.extraFat, ["Avocado", "Olive Oil", "Butter"]),
           ])),

        MealRecipe("Greek Yogurt Bowl", .breakfast, [
            RecipeSlot(.protein, ["Greek Yogurt", "Cottage Cheese"]),
            RecipeSlot(.carb, ["Oats"]),
            RecipeSlot(.fat, ["Almonds", "Walnuts", "Chia Seeds"], required: false),
            RecipeSlot(.produce, ["Blueberries", "Banana"], required: false),
        ], description: "Yogurt, oats and berries",
           nameHe: "קערת יוגורט יווני", descriptionHe: "יוגורט, שיבולת שועל ופירות יער",
           carbSwap: CarbSwap("Yogurt & Nut Bowl", nameHe: "קערת יוגורט ואגוזים",
                              description: "Thick yogurt with nuts and seeds", descriptionHe: "יוגורט סמיך עם אגוזים וזרעים", [
                RecipeSlot(.extraFat, ["Walnuts", "Almonds", "Pecans", "Chia Seeds"]),
           ])),

        MealRecipe("Porridge & Peanut Butter", .breakfast, [
            RecipeSlot(.carb, ["Oats"]),
            RecipeSlot(.protein, ["Milk", "Soy Milk", "Greek Yogurt"]),
            RecipeSlot(.fat, ["Peanut Butter"], required: false),
            RecipeSlot(.produce, ["Banana"], required: false),
        ], description: "Porridge with peanut butter and banana",
           nameHe: "דייסה וחמאת בוטנים", descriptionHe: "דייסה עם חמאת בוטנים ובננה",
           carbSwap: CarbSwap("Chia & Almond Butter Pudding", nameHe: "פודינג צ׳יה וחמאת שקדים",
                              description: "Chia pudding with almond butter", descriptionHe: "פודינג צ׳יה עם חמאת שקדים", [
                RecipeSlot(.extraFat, ["Almond Butter", "Chia Seeds", "Walnuts"]),
           ])),

        MealRecipe("Tofu Scramble", .breakfast, [
            RecipeSlot(.protein, ["Tofu", "Tempeh"]),
            RecipeSlot(.carb, ["Whole Wheat Bread", "Brown Rice"]),
            RecipeSlot(.fat, ["Avocado", "Olive Oil"], required: false),
            RecipeSlot(.produce, ["Spinach", "Mushrooms", "Bell Pepper"], required: false),
        ], description: "Scrambled tofu with greens on toast",
           nameHe: "טופו מקושקש", descriptionHe: "טופו מקושקש עם ירקות על טוסט",
           carbSwap: CarbSwap("Tofu Scramble & Greens", nameHe: "טופו מקושקש וירוקים",
                              description: "Scrambled tofu with greens and olive oil", descriptionHe: "טופו מקושקש עם ירוקים ושמן זית", [
                RecipeSlot(.extraProduce, ["Spinach", "Kale", "Zucchini"]),
                RecipeSlot(.extraFat, ["Avocado", "Olive Oil"]),
           ])),

        MealRecipe("Seed & Oat Bowl", .breakfast, [
            RecipeSlot(.protein, ["Hemp Seeds", "Pumpkin Seeds", "Sunflower Seeds"]),
            RecipeSlot(.carb, ["Buckwheat", "Quinoa", "Oats"]),
            RecipeSlot(.produce, ["Blueberries", "Banana", "Apple"], required: false),
        ], description: "Seeds and grains with fruit",
           nameHe: "קערת זרעים ושיבולת שועל", descriptionHe: "זרעים ודגנים עם פירות",
           carbSwap: CarbSwap("Seed & Berry Bowl", nameHe: "קערת זרעים ופירות יער",
                              description: "Seeds with berries and nuts", descriptionHe: "זרעים עם פירות יער ואגוזים", [
                RecipeSlot(.extraFat, ["Walnuts", "Almonds", "Chia Seeds", "Pecans"]),
           ])),
    ]

    public static let mains: [MealRecipe] = [
        MealRecipe("Chicken, Rice & Broccoli", .main, [
            RecipeSlot(.protein, ["Chicken Breast", "Turkey Breast"]),
            RecipeSlot(.carb, ["Brown Rice", "White Rice", "Quinoa"]),
            RecipeSlot(.fat, ["Olive Oil"], required: false),
            RecipeSlot(.produce, ["Broccoli", "Green Beans", "Carrots"], required: false),
        ], description: "The classic. Lean protein, grain and greens",
           nameHe: "עוף, אורז וברוקולי", descriptionHe: "הקלאסיקה. חלבון רזה, דגן וירקות",
           carbSwap: CarbSwap("Chicken & Roasted Vegetables", nameHe: "עוף וירקות צלויים",
                              description: "Lean chicken with roasted vegetables and olive oil", descriptionHe: "עוף רזה עם ירקות צלויים ושמן זית", [
                RecipeSlot(.extraProduce, ["Broccoli", "Cauliflower", "Zucchini", "Asparagus", "Green Beans", "Kale", "Mushrooms"]),
                RecipeSlot(.extraFat, ["Avocado", "Butter", "Olive Oil"], required: false),
           ])),

        MealRecipe("Salmon & Sweet Potato", .main, [
            RecipeSlot(.protein, ["Salmon", "Tuna"]),
            RecipeSlot(.carb, ["Sweet Potato", "Quinoa"]),
            RecipeSlot(.fat, ["Olive Oil"], required: false),
            RecipeSlot(.produce, ["Spinach", "Broccoli"], required: false),
        ], description: "Oily fish, roast sweet potato and greens",
           nameHe: "סלמון ובטטה", descriptionHe: "דג שמן, בטטה צלויה וירקות",
           carbSwap: CarbSwap("Salmon & Greens", nameHe: "סלמון וירוקים",
                              description: "Oily fish with greens and olive oil", descriptionHe: "דג שמן עם ירוקים ושמן זית", [
                RecipeSlot(.extraProduce, ["Asparagus", "Broccoli", "Green Beans", "Kale"]),
                RecipeSlot(.extraFat, ["Avocado", "Butter", "Olive Oil"], required: false),
           ])),

        MealRecipe("Beef & Quinoa Bowl", .main, [
            RecipeSlot(.protein, ["Ground Beef", "Turkey Breast"]),
            RecipeSlot(.carb, ["Quinoa", "Brown Rice"]),
            RecipeSlot(.fat, ["Olive Oil", "Avocado"], required: false),
            RecipeSlot(.produce, ["Bell Pepper", "Tomato", "Zucchini"], required: false),
        ], description: "Beef, quinoa and roast peppers",
           nameHe: "קערת בקר וקינואה", descriptionHe: "בקר, קינואה ופלפלים צלויים",
           carbSwap: CarbSwap("Beef & Zucchini Skillet", nameHe: "מחבת בקר וקישואים",
                              description: "Beef with zucchini and peppers", descriptionHe: "בקר עם קישואים ופלפלים", [
                RecipeSlot(.extraProduce, ["Zucchini", "Cauliflower", "Mushrooms", "Broccoli"]),
                RecipeSlot(.extraFat, ["Avocado", "Butter", "Olive Oil"], required: false),
           ])),

        MealRecipe("Tuna Pasta", .main, [
            RecipeSlot(.protein, ["Tuna", "Chicken Breast"]),
            RecipeSlot(.carb, ["Pasta"]),
            RecipeSlot(.fat, ["Olive Oil"], required: false),
            RecipeSlot(.produce, ["Tomato", "Spinach"], required: false),
        ], description: "Tuna, wholewheat pasta and tomato",
           nameHe: "פסטה בטונה", descriptionHe: "טונה, פסטה מחיטה מלאה ועגבניות",
           carbSwap: CarbSwap("Tuna & Avocado Salad", nameHe: "סלט טונה ואבוקדו",
                              description: "Tuna with avocado, tomato and greens", descriptionHe: "טונה עם אבוקדו, עגבניות ועלים ירוקים", [
                RecipeSlot(.extraProduce, ["Cucumber", "Lettuce", "Spinach", "Celery"]),
                RecipeSlot(.extraFat, ["Avocado", "Olive Oil"]),
           ])),

        MealRecipe("Tempeh Stir Fry", .main, [
            RecipeSlot(.protein, ["Tempeh", "Tofu", "Edamame"]),
            RecipeSlot(.carb, ["Brown Rice", "White Rice"]),
            RecipeSlot(.fat, ["Olive Oil"], required: false),
            RecipeSlot(.produce, ["Broccoli", "Bell Pepper", "Mushrooms"], required: false),
        ], description: "Tempeh, rice and stir-fried vegetables",
           nameHe: "טמפה מוקפץ", descriptionHe: "טמפה, אורז וירקות מוקפצים",
           carbSwap: CarbSwap("Tempeh & Vegetable Stir Fry", nameHe: "טמפה וירקות מוקפצים",
                              description: "Tempeh with stir-fried low-carb vegetables", descriptionHe: "טמפה עם ירקות דלי פחמימה מוקפצים", [
                RecipeSlot(.extraProduce, ["Broccoli", "Cauliflower", "Zucchini", "Asparagus", "Green Beans", "Kale", "Mushrooms"]),
                RecipeSlot(.extraFat, ["Olive Oil", "Avocado"]),
           ])),

        MealRecipe("Lentil & Rice Bowl", .main, [
            RecipeSlot(.protein, ["Lentils", "Black Beans", "Chickpeas"]),
            RecipeSlot(.carb, ["Brown Rice", "Quinoa", "Buckwheat"]),
            RecipeSlot(.fat, ["Olive Oil"], required: false),
            RecipeSlot(.produce, ["Spinach", "Kale", "Carrots"], required: false),
        ], description: "Lentils, rice and greens",
           nameHe: "קערת עדשים ואורז", descriptionHe: "עדשים, אורז וירקות"),

        MealRecipe("Chickpea Bowl", .main, [
            RecipeSlot(.protein, ["Chickpeas", "Seitan", "Hemp Seeds"]),
            RecipeSlot(.carb, ["Quinoa", "Buckwheat", "Brown Rice"]),
            RecipeSlot(.fat, ["Olive Oil", "Avocado"], required: false),
            RecipeSlot(.produce, ["Kale", "Tomato", "Cucumber"], required: false),
        ], description: "Chickpeas, grains and salad",
           nameHe: "קערת חומוס", descriptionHe: "חומוס, דגנים וסלט",
           carbSwap: CarbSwap("Hemp Seed & Kale Salad", nameHe: "סלט זרעי המפ וקייל",
                              description: "Hemp seeds with kale, tomato and olive oil", descriptionHe: "זרעי המפ עם קייל, עגבניות ושמן זית", [
                RecipeSlot(.extraProduce, ["Kale", "Spinach", "Cucumber"]),
                RecipeSlot(.extraFat, ["Avocado", "Olive Oil"]),
           ])),
    ]

    public static let snacks: [MealRecipe] = [
        MealRecipe("Yogurt & Berries", .snack, [
            RecipeSlot(.protein, ["Greek Yogurt", "Cottage Cheese"]),
            RecipeSlot(.produce, ["Blueberries", "Banana"], required: false),
            RecipeSlot(.fat, ["Almonds", "Walnuts"], required: false),
        ], description: "Yogurt with fruit and nuts",
           nameHe: "יוגורט ופירות יער", descriptionHe: "יוגורט עם פירות ואגוזים"),

        MealRecipe("Seeds & Fruit", .snack, [
            RecipeSlot(.protein, ["Pumpkin Seeds", "Hemp Seeds", "Sunflower Seeds"]),
            RecipeSlot(.produce, ["Apple", "Banana", "Orange"], required: false),
        ], description: "Seeds and a piece of fruit",
           nameHe: "זרעים ופירות", descriptionHe: "זרעים ופרי"),
    ]

    public static func forKind(_ kind: MealSlotKind) -> [MealRecipe] {
        switch kind {
        case .breakfast: breakfast
        case .main:      mains
        case .snack:     snacks
        }
    }
}
