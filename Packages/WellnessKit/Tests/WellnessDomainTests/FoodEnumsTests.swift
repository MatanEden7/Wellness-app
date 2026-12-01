import Testing
import WellnessModels

@Suite("Food enums")
struct FoodEnumsTests {

    // MARK: - FoodServingUnit

    @Test("each serving unit belongs to one kind; every counted unit is per-count",
          arguments: [
            (FoodServingUnit.per100g, FoodServingKind.per100g), (.perGram, .perGram), (.perMl, .perMl),
            (.perOz, .perOz), (.piece, .perCount), (.slice, .perCount), (.tbsp, .perCount),
            (.scoop, .perCount), (.serving, .perCount),
          ])
    func unitKind(unit: FoodServingUnit, kind: FoodServingKind) {
        #expect(unit.kind == kind)
    }

    @Test("a measured kind maps to its own unit, ignoring any legacy spelling",
          arguments: [
            (FoodServingKind.per100g, FoodServingUnit.per100g), (.perGram, .perGram),
            (.perMl, .perMl), (.perOz, .perOz),
          ])
    func measuredKindMapsToItsUnit(kind: FoodServingKind, expected: FoodServingUnit) {
        #expect(FoodServingUnit.forKind(kind) == expected)
        #expect(FoodServingUnit.forKind(kind, legacy: "slice") == expected, "a legacy count unit cannot rename a measured kind")
    }

    @Test("a counted kind keeps a legacy counting unit and otherwise becomes a piece",
          arguments: ["piece", "slice", "tbsp", "scoop", "serving"])
    func countedKindKeepsItsCountingUnit(legacy: String) {
        #expect(FoodServingUnit.forKind(.perCount, legacy: legacy).rawValue == legacy)
    }

    @Test("a counted kind falls back to piece for anything else",
          arguments: [nil, "bunch", "clove", "30g", "ml", "100g", ""])
    func countedKindFallsBackToPiece(legacy: String?) {
        #expect(FoodServingUnit.forKind(.perCount, legacy: legacy) == .piece)
    }

    // MARK: - FoodTag

    @Test("only the allergen tags map to exclusion ids",
          arguments: [
            (FoodTag.dairy, "dairy"), (.gluten, "gluten"), (.nuts, "nuts"), (.eggs, "eggs"),
            (.shellfish, "shellfish"), (.soy, "soy"), (.sesame, "sesame"),
          ])
    func allergenExclusionIds(tag: FoodTag, id: String) {
        #expect(tag.exclusionId == id)
        #expect(FoodTag.forExclusion(id) == tag, "and the id maps back to the tag")
    }

    @Test("diet signals are not exclusion ids", arguments: [FoodTag.meat, .fish, .animalProduct, .grain, .legume, .highCarb, .processed])
    func dietTagsHaveNoExclusionId(tag: FoodTag) {
        #expect(tag.exclusionId == nil)
        #expect(FoodTag.forExclusion(tag.rawValue) == nil)
    }

    @Test("an unknown exclusion id has no tag")
    func unknownExclusion() {
        #expect(FoodTag.forExclusion("peanuts") == nil)
        #expect(FoodTag.forExclusion("") == nil)
    }

    @Test("the allergen and animal-origin lists hold exactly the tags they name")
    func tagGroups() {
        #expect(Set(FoodTag.allergens) == [.dairy, .gluten, .nuts, .eggs, .shellfish, .soy, .sesame])
        #expect(Set(FoodTag.animalOrigin) == [.meat, .fish, .animalProduct])
        #expect(FoodTag.allergens.allSatisfy { $0.exclusionId != nil })
    }

    // MARK: - FoodCategory

    @Test("a category key resolves to its category", arguments: FoodCategory.allCases)
    func categoryFromKey(category: FoodCategory) {
        #expect(FoodCategory.fromKey(category.rawValue) == category)
    }

    @Test("an unknown category key becomes other")
    func unknownCategoryKey() {
        #expect(FoodCategory.fromKey("exotic") == .other)
        #expect(FoodCategory.fromKey("") == .other)
        #expect(FoodCategory.fromKey("Protein") == .other, "keys are case-sensitive")
    }

    @Test("the display order lists every category once")
    func displayOrderIsComplete() {
        #expect(FoodCategory.displayOrder.count == FoodCategory.allCases.count)
        #expect(Set(FoodCategory.displayOrder) == Set(FoodCategory.allCases))
    }

    // MARK: - DietType

    @Test("herbivore is the legacy key for vegan; other keys resolve as themselves")
    func dietLegacyKey() {
        #expect(DietType(legacy: "herbivore") == .vegan)
        #expect(DietType(legacy: "keto") == .keto)
        #expect(DietType(legacy: "carnivore") == nil)
    }
}
