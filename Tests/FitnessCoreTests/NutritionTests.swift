import Foundation
import XCTest
@testable import FitnessCore

final class NutritionTests: XCTestCase {
    let date = Date(timeIntervalSince1970: 1_720_000_000)
    let oats = NutritionFood(name: "My oats", unit: .grams, referenceAmount: 100,
                             facts: NutritionFacts(proteinGrams: 12, fiberGrams: 0))

    func testExpandedUPCEAndEquivalentCachedGTINs() {
        XCTAssertEqual(OpenFoodData.expandedUPCE("01234558"), "012345000058")
        XCTAssertEqual(OpenFoodData.expandedUPCE("04252614"), "042100005264")
        XCTAssertNil(OpenFoodData.expandedUPCE("not-a-code"))
        var state = NutritionState()
        let product = NutritionFood(id: "off-0012345000058", name: "Product", barcode: "0012345000058")
        state.cache([product])
        XCTAssertEqual(state.cachedBarcode("012345000058")?.id, product.id)
    }

    func testRestoreRejectsInvalidNutritionAndDuplicateEntryIDs() throws {
        var state = NutritionState()
        state.log(food: oats, amount: 25, meal: .snack, at: date)
        let data = try JSONEncoder().encode(state)
        var object = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let entries = try XCTUnwrap(object["entries"] as? [[String: Any]])
        object["entries"] = entries + entries
        XCTAssertThrowsError(try JSONDecoder().decode(NutritionState.self, from: JSONSerialization.data(withJSONObject: object)))
        object["entries"] = []
        object["water"] = [["id": UUID().uuidString, "milliliters": -100, "date": 0]]
        XCTAssertThrowsError(try JSONDecoder().decode(NutritionState.self, from: JSONSerialization.data(withJSONObject: object)))
    }

    func testPortionScalingKeepsUnknownDistinctFromZero() {
        var state = NutritionState()
        XCTAssertTrue(state.log(food: oats, amount: 50, meal: .breakfast, at: date))
        let day = state.summary(on: date)
        XCTAssertEqual(day.foodCount, 1)
        XCTAssertEqual(day.mealCount, 1)
        XCTAssertEqual(day.nutrients.proteinGrams, 6)
        XCTAssertEqual(day.nutrients.fiberGrams, 0)
        XCTAssertNil(day.nutrients.energyKcal)
        XCTAssertEqual(day.knownCount(.energy), 0)
    }

    func testRecipeDividesBatchAcrossServingsAndKeepsIngredientSnapshots() throws {
        var state = NutritionState()
        let recipe = NutritionRecipe(name: "Oat bowl", yield: 4,
            ingredients: [NutritionPortion(food: oats, amount: 200),
                          NutritionPortion(food: NutritionFood(name: "Berries"), amount: 2)])
        XCTAssertTrue(state.save(recipe: recipe))
        XCTAssertTrue(state.log(recipe: recipe, servings: 1.5, meal: .lunch, at: date))
        state.removeRecipe(id: recipe.id)
        let decoded = try JSONDecoder().decode(NutritionState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(decoded.entries.count, 2)
        XCTAssertEqual(decoded.entries.first?.recipeName, "Oat bowl")
        XCTAssertEqual(decoded.summary(on: date).nutrients.proteinGrams, 9)
        XCTAssertEqual(decoded.summary(on: date).knownCount(.protein), 1)
    }

    func testInvalidQuantitiesAndRecipesAreRejectedAtomically() {
        var state = NutritionState()
        for amount in [Double.nan, .infinity, -4, 0] {
            XCTAssertFalse(state.log(food: oats, amount: amount, meal: .lunch, at: date))
            XCTAssertFalse(state.addWater(milliliters: amount, at: date))
        }
        let invalid = NutritionRecipe(name: "Dish", yield: 1, ingredients: [
            NutritionPortion(food: oats, amount: 10), NutritionPortion(food: oats, amount: -1)])
        XCTAssertFalse(state.log(recipe: invalid, servings: 1, meal: .lunch, at: date))
        XCTAssertTrue(state.entries.isEmpty)
    }

    func testSummariesRespectLocalMidnightAndDST() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Toronto"))
        let before = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-03-08T04:30:00Z"))
        let after = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-03-09T03:30:00Z"))
        var state = NutritionState()
        XCTAssertTrue(state.addWater(milliliters: 300, at: before))
        XCTAssertTrue(state.addWater(milliliters: 250, at: after))
        let days = state.trend(ending: after, days: 3, calendar: cal)
        XCTAssertEqual(days.map(\.waterML), [0, 300, 250])
        XCTAssertEqual(days.map(\.foodCount), [0, 0, 0])
    }

    func testRecommendationsRespectDietAllergensAndUnmappedRestrictions() {
        var state = NutritionState()
        state.preferences.diet = .vegan
        state.preferences.allergies = [.soy, .gluten, .sesame, .milk]
        let idea = state.mealIdea(on: date)
        XCTAssertNotNil(idea)
        XCTAssertTrue(idea?.vegan == true)
        XCTAssertTrue(idea?.allergens.isDisjoint(with: state.preferences.allergies) == true)
        state.preferences.otherRestrictions = "legume allergy"
        XCTAssertNil(state.mealIdea(on: date))
    }

    func testOpenFoodFactsParsingPreservesLabelAndConvertsSodium() throws {
        let bytes = Data(#"{"products":[{"code":"12345670","product_name":"Beans","nutriments":{"proteins_100g":"8.4","fiber_100g":0,"sodium_100g":0.12,"fat_100g":-3},"ingredients_text":"Beans, water","allergens_tags":["en:soybeans"]},{"code":"","product_name":""}]}"#.utf8)
        let products = try OpenFoodData.decodeSearch(bytes)
        XCTAssertEqual(products.count, 1)
        XCTAssertEqual(products.first?.facts.proteinGrams, 8.4)
        XCTAssertEqual(products.first?.facts.sodiumMG, 120)
        XCTAssertNil(products.first?.facts.fatGrams)
        XCTAssertNil(products.first?.facts.energyKcal)
        XCTAssertEqual(products.first?.declaredAllergens, ["soybeans"])
        var state = NutritionState()
        state.cache(products)
        state.cache(products)
        XCTAssertEqual(state.localFoods(matching: "bean").count, 1)
        XCTAssertEqual(state.cachedBarcode("12345670")?.name, "Beans")
    }
}
