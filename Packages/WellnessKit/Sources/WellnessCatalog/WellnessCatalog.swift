import Foundation
import os
import WellnessModels

private let micronutrientLog = Logger(subsystem: "com.matan.wellness", category: "catalog")

public struct StarterFood: Codable, Sendable {
    public let id: String
    public let name: String
    public let nameHe: String
    public let brand: String?
    public let unit: String
    public let kcal: Double
    public let protein: Double
    public let carbs: Double
    public let fat: Double
    public let category: FoodCategory
    public let tags: [FoodTag]?
    public let israeli: Bool?
    public let containsAlcohol: Bool?

    public func toFoodItem(language: AppLanguage) -> FoodItem {
        let now = Date()
        return FoodItem(
            id: id,
            name: language == .hebrew ? nameHe : name,
            brand: brand,
            unit: unit,
            kcalPerUnit: kcal,
            proteinPerUnit: protein,
            carbsPerUnit: carbs,
            fatPerUnit: fat,
            isStarter: true,
            tags: Set(tags ?? []),
            category: category,
            createdAt: now,
            updatedAt: now
        )
    }
}

public struct StarterExercise: Codable, Sendable {
    public let id: String
    public let name: String
    public let nameHe: String
    public let primaryMuscle: String
    public let primaryMuscleHe: String
    public let unit: String
    public let notes: String
    public let notesHe: String
    public let equipment: [Equipment]?
    public let contraindicatedFor: [BodyPart]?
    public let rehabFor: [BodyPart]?
    public let pattern: MovementPattern
    public let mechanic: Mechanic
    public let loadClass: LoadClass

    public func toExercise(language: AppLanguage) -> Exercise {
        Exercise(
            id: id,
            name: language == .hebrew ? nameHe : name,
            primaryMuscle: language == .hebrew ? primaryMuscleHe : primaryMuscle,
            unit: unit,
            notes: language == .hebrew ? notesHe : notes,
            equipment: Set(equipment ?? []),
            contraindicatedFor: Set(contraindicatedFor ?? []),
            rehabFor: Set(rehabFor ?? []),
            movementPattern: pattern,
            mechanic: mechanic,
            loadClass: loadClass
        )
    }
}

public enum Catalog: Sendable {
    public static let foods: [StarterFood] = load("starter_foods")
    public static let exercises: [StarterExercise] = load("starter_exercises")

    /// Keyed by catalog food id. Estimates from standard food-composition tables.
    public static let micronutrients: [String: FoodMicronutrients] = loadMicronutrients()

    private struct MicronutrientFile: Decodable {
        struct Entry: Decodable { let kcal100: Double?; let per100: [Double]; let retinol: Double?; let src: String? }
        let nutrients: [String]
        let foods: [String: Entry]
    }

    private static func loadMicronutrients() -> [String: FoodMicronutrients] {
        // Optional data: unlike the food and exercise lists, the app works without
        // it, so a missing or unreadable file must never crash. (It did once: a stale
        // incremental Xcode build left the file out of the bundle and opening Meals
        // trapped here.) The feature then reports "no data" instead.
        guard let url = Bundle.module.url(forResource: "food_micronutrients", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(MicronutrientFile.self, from: data) else {
            micronutrientLog.error("food_micronutrients.json is missing or malformed; vitamin data unavailable")
            return [:]
        }
        let order = file.nutrients.compactMap(Micronutrient.init(rawValue:))
        guard order.count == file.nutrients.count else {
            micronutrientLog.error("food_micronutrients.json lists an unknown nutrient; vitamin data unavailable")
            return [:]
        }
        let foodsById = Dictionary(uniqueKeysWithValues: foods.map { ($0.id, $0) })
        var out: [String: FoodMicronutrients] = [:]
        for (id, entry) in file.foods {
            guard let food = foodsById[id], entry.per100.count == order.count else { continue }
            // The catalog's own kcal is authoritative where its unit is already per 100 g / per ml.
            let kcalPer100: Double
            switch food.unit {
            case "100g": kcalPer100 = food.kcal
            case "ml": kcalPer100 = food.kcal * 100
            default: kcalPer100 = entry.kcal100 ?? 0
            }
            out[id] = FoodMicronutrients(
                per100: Dictionary(uniqueKeysWithValues: zip(order, entry.per100)),
                kcalPer100: kcalPer100,
                retinolPer100: entry.retinol ?? 0,
                source: entry.src ?? "estimate"
            )
        }
        return out
    }

    private static func load<T: Decodable>(_ name: String) -> [T] {
        guard let url = Bundle.module.url(forResource: name, withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let items = try? JSONDecoder().decode([T].self, from: data) else {
            fatalError("Missing or malformed catalog resource: \(name).json")
        }
        return items
    }
}
