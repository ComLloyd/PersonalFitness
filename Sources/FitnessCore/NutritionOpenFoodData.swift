import Foundation

/// Reads only attributed product facts. Journal entries and preferences are never included in requests.
public enum OpenFoodData {
    public static let fields = "code,product_name,product_name_en,brands,ingredients_text,allergens_tags,traces_tags,nutriments,product_quantity_unit,serving_quantity_unit"

    public static func decodeSearch(_ data: Data) throws -> [NutritionFood] {
        try JSONDecoder().decode(Search.self, from: data).products.compactMap(\.food)
    }
    public static func decodeProduct(_ data: Data) throws -> NutritionFood? {
        try JSONDecoder().decode(Lookup.self, from: data).product?.food
    }
    public static func isBarcode(_ value: String) -> Bool {
        [8, 12, 13, 14].contains(value.count) && value.utf8.allSatisfy { (48...57).contains($0) }
    }

    /// Vision identifies the symbology, so EAN-8 must bypass this conversion.
    public static func expandedUPCE(_ code: String) -> String? {
        guard code.count == 8, isBarcode(code) else { return nil }
        let digits = Array(code)
        guard digits[0] == "0" || digits[0] == "1" else { return nil }
        let payload: String
        switch digits[6] {
        case "0", "1", "2":
            payload = String(digits[0...2]) + String(digits[6]) + "0000" + String(digits[3...5])
        case "3":
            payload = String(digits[0...3]) + "00000" + String(digits[4...5])
        case "4":
            payload = String(digits[0...4]) + "00000" + String(digits[5])
        default:
            payload = String(digits[0...5]) + "0000" + String(digits[6])
        }
        return payload + String(digits[7])
    }

    static func normalizedGTIN(_ code: String) -> String? {
        guard isBarcode(code) else { return nil }
        return String(repeating: "0", count: 14 - code.count) + code
    }

    private struct Search: Decodable { let products: [Product] }
    private struct Lookup: Decodable { let product: Product? }
    private struct Product: Decodable {
        let code, product_name, product_name_en, brands, ingredients_text, product_quantity_unit, serving_quantity_unit: String?
        let allergens_tags, traces_tags: [String]?
        let nutriments: [String: NutrientValue]?
        var food: NutritionFood? {
            let name = [product_name_en, product_name].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.first { !$0.isEmpty }
            guard let name, let code, isBarcode(code) else { return nil }
            let facts = NutritionFacts(proteinGrams: nutriments?["proteins_100g"]?.value,
                carbohydrateGrams: nutriments?["carbohydrates_100g"]?.value,
                fatGrams: nutriments?["fat_100g"]?.value,
                fiberGrams: nutriments?["fiber_100g"]?.value,
                sodiumMG: nutriments?["sodium_100g"]?.value.map { $0 * 1_000 },
                energyKcal: nutriments?["energy-kcal_100g"]?.value)
            func tag(_ raw: String) -> String {
                (raw.split(separator: ":", maxSplits: 1).last.map(String.init) ?? raw).replacingOccurrences(of: "-", with: " ")
            }
            let allergens = (allergens_tags ?? []).map(tag) + (traces_tags ?? []).map { "Possible traces of " + tag($0) }
            let sourceUnit = (product_quantity_unit ?? serving_quantity_unit ?? "").lowercased()
            let unit: NutritionUnit = ["l", "ml", "cl", "dl", "fl oz"].contains(sourceUnit) ? .milliliters : .grams
            return NutritionFood(id: "off-" + code, name: name, unit: unit, referenceAmount: 100,
                facts: facts, ingredients: ingredients_text ?? "", declaredAllergens: allergens, barcode: code, brand: brands)
        }
    }
    /// Ignore non-numeric fields in the provider's heterogeneous nutriments dictionary.
    private struct NutrientValue: Decodable {
        let value: Double?
        init(from decoder: Decoder) throws {
            let box = try decoder.singleValueContainer()
            let number = (try? box.decode(Double.self)) ?? (try? box.decode(String.self)).flatMap(Double.init)
            value = number.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
        }
    }
}
