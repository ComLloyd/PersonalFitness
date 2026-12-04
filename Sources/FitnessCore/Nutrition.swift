import Foundation

public enum NutritionMetric: String, CaseIterable, Codable, Identifiable {
    case protein = "Protein", carbohydrate = "Carbohydrate", fat = "Fat", fiber = "Fibre", sodium = "Sodium", energy = "Energy"
    public var id: Self { self }
    public var unit: String {
        switch self {
        case .energy: return "kcal"
        case .sodium: return "mg"
        default: return "g"
        }
    }
}

public struct NutritionFacts: Codable, Equatable {
    public var proteinGrams, carbohydrateGrams, fatGrams, fiberGrams, sodiumMG, energyKcal: Double?

    public init(proteinGrams: Double? = nil, carbohydrateGrams: Double? = nil, fatGrams: Double? = nil,
                fiberGrams: Double? = nil, sodiumMG: Double? = nil, energyKcal: Double? = nil) {
        self.proteinGrams = proteinGrams
        self.carbohydrateGrams = carbohydrateGrams
        self.fatGrams = fatGrams
        self.fiberGrams = fiberGrams
        self.sodiumMG = sodiumMG
        self.energyKcal = energyKcal
    }

    public subscript(_ metric: NutritionMetric) -> Double? {
        get {
            switch metric {
            case .protein: return proteinGrams
            case .carbohydrate: return carbohydrateGrams
            case .fat: return fatGrams
            case .fiber: return fiberGrams
            case .sodium: return sodiumMG
            case .energy: return energyKcal
            }
        }
        set {
            switch metric {
            case .protein: proteinGrams = newValue
            case .carbohydrate: carbohydrateGrams = newValue
            case .fat: fatGrams = newValue
            case .fiber: fiberGrams = newValue
            case .sodium: sodiumMG = newValue
            case .energy: energyKcal = newValue
            }
        }
    }
}

public enum NutritionUnit: String, CaseIterable, Codable, Identifiable {
    case grams = "g", milliliters = "mL", servings = "servings"
    public var id: Self { self }
}

public enum NutritionMeal: String, CaseIterable, Codable, Identifiable {
    case breakfast = "Breakfast", lunch = "Lunch", dinner = "Dinner", snack = "Snack"
    public var id: Self { self }
    public static func suggested(at date: Date, calendar: Calendar = .current) -> Self {
        switch calendar.component(.hour, from: date) {
        case 5..<11: return .breakfast
        case 11..<15: return .lunch
        case 17..<22: return .dinner
        default: return .snack
        }
    }
}

public struct NutritionFood: Identifiable, Codable, Equatable {
    public var id: String
    public var name: String
    public var unit: NutritionUnit
    public var referenceAmount: Double
    public var facts: NutritionFacts
    public var ingredients: String
    public var declaredAllergens: [String]
    public var barcode: String?
    public var brand: String?

    public init(id: String = UUID().uuidString, name: String, unit: NutritionUnit = .servings,
                referenceAmount: Double = 1, facts: NutritionFacts = .init(),
                ingredients: String = "", declaredAllergens: [String] = [], barcode: String? = nil, brand: String? = nil) {
        self.id = id
        self.name = name
        self.unit = unit
        self.referenceAmount = referenceAmount
        self.facts = facts
        self.ingredients = ingredients
        self.declaredAllergens = declaredAllergens
        self.barcode = barcode
        self.brand = brand
    }

    public var isValid: Bool {
        !id.isEmpty && !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        referenceAmount.isFinite && referenceAmount > 0 &&
        NutritionMetric.allCases.allSatisfy { metric in
            guard let value = facts[metric] else { return true }
            return value.isFinite && value >= 0
        }
    }
}

public struct NutritionPortion: Codable, Equatable, Identifiable {
    public var id: UUID
    public var food: NutritionFood
    public var amount: Double
    public init(id: UUID = UUID(), food: NutritionFood, amount: Double) {
        self.id = id
        self.food = food
        self.amount = amount
    }
    public var isValid: Bool {
        guard food.isValid, amount.isFinite, amount > 0 else { return false }
        let ratio = amount / food.referenceAmount
        return ratio.isFinite && NutritionMetric.allCases.allSatisfy { ((food.facts[$0] ?? 0) * ratio).isFinite }
    }
    public func value(_ metric: NutritionMetric) -> Double? {
        food.facts[metric].map { $0 * (amount / food.referenceAmount) }
    }
}

public struct NutritionRecipe: Codable, Identifiable, Equatable {
    public let id: UUID
    public var name: String
    /// Number of portions produced by the entire list of ingredients.
    public var yield: Double
    public var ingredients: [NutritionPortion]
    public init(id: UUID = UUID(), name: String, yield: Double, ingredients: [NutritionPortion]) {
        self.id = id
        self.name = name
        self.yield = yield
        self.ingredients = ingredients
    }
    public var isValid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && yield.isFinite && yield > 0 &&
        !ingredients.isEmpty && Set(ingredients.map(\.id)).count == ingredients.count && ingredients.allSatisfy(\.isValid)
    }
}

public struct NutritionEntry: Codable, Identifiable, Equatable {
    public let id: UUID
    public var portion: NutritionPortion
    public var meal: NutritionMeal
    public var date: Date
    public var recipeName: String?
}

public struct NutritionWater: Codable, Identifiable, Equatable {
    public let id: UUID
    public var milliliters: Double
    public var date: Date
}

public struct NutritionDaySummary: Identifiable {
    public var id: Date { date }
    public let date: Date
    public let foodCount, mealCount: Int
    public let waterML: Double
    public let nutrients: NutritionFacts
    private let coverage: [NutritionMetric: Int]
    public func knownCount(_ metric: NutritionMetric) -> Int { coverage[metric] ?? 0 }

    fileprivate init(date: Date, entries: [NutritionEntry], water: [NutritionWater]) {
        self.date = date
        foodCount = entries.count
        mealCount = Set(entries.map(\.meal)).count
        waterML = water.reduce(0) { $0 + $1.milliliters }
        var sums = NutritionFacts()
        var counts: [NutritionMetric: Int] = [:]
        for entry in entries {
            for metric in NutritionMetric.allCases {
                if let value = entry.portion.value(metric) {
                    sums[metric] = (sums[metric] ?? 0) + value
                    counts[metric, default: 0] += 1
                }
            }
        }
        nutrients = sums
        coverage = counts
    }
}

public struct NutritionState: Codable {
    public private(set) var entries: [NutritionEntry] = []
    public private(set) var water: [NutritionWater] = []
    public private(set) var recipes: [NutritionRecipe] = []
    public private(set) var customFoods: [NutritionFood] = []
    public private(set) var cachedFoods: [NutritionFood] = []
    public private(set) var favoriteFoodIDs: Set<String> = []
    public var preferences = NutritionPreferences()
    public init() {}

    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        entries = try box.decode([NutritionEntry].self, forKey: .entries)
        water = try box.decode([NutritionWater].self, forKey: .water)
        recipes = try box.decode([NutritionRecipe].self, forKey: .recipes)
        customFoods = try box.decode([NutritionFood].self, forKey: .customFoods)
        cachedFoods = try box.decode([NutritionFood].self, forKey: .cachedFoods)
        favoriteFoodIDs = try box.decodeIfPresent(Set<String>.self, forKey: .favoriteFoodIDs) ?? []
        preferences = try box.decode(NutritionPreferences.self, forKey: .preferences)
        func unique<T: Identifiable>(_ items: [T]) -> Bool { Set(items.map(\.id)).count == items.count }
        guard entries.allSatisfy({ $0.portion.isValid }), unique(entries),
              water.allSatisfy({ $0.milliliters.isFinite && $0.milliliters > 0 }), unique(water),
              recipes.allSatisfy({ $0.isValid && unique($0.ingredients) }), unique(recipes),
              customFoods.allSatisfy(\.isValid), unique(customFoods),
              cachedFoods.count <= 300, unique(cachedFoods),
              cachedFoods.allSatisfy({ $0.isValid && $0.barcode.map(OpenFoodData.isBarcode) == true }) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid nutrition journal contents."))
        }
    }

    @discardableResult public mutating func log(food: NutritionFood, amount: Double, meal: NutritionMeal, at date: Date) -> Bool {
        let portion = NutritionPortion(food: food, amount: amount)
        guard portion.isValid else { return false }
        entries.append(NutritionEntry(id: UUID(), portion: portion, meal: meal, date: date))
        return true
    }

    @discardableResult public mutating func replaceEntry(id: UUID, food: NutritionFood, amount: Double,
                                                         meal: NutritionMeal, at date: Date) -> Bool {
        let portion = NutritionPortion(food: food, amount: amount)
        guard portion.isValid, let index = entries.firstIndex(where: { $0.id == id }) else { return false }
        entries[index].portion = portion
        entries[index].date = date
        entries[index].meal = meal
        return true
    }

    @discardableResult public mutating func addWater(milliliters: Double, at date: Date) -> Bool {
        guard milliliters.isFinite, milliliters > 0 else { return false }
        water.append(NutritionWater(id: UUID(), milliliters: milliliters, date: date))
        return true
    }

    @discardableResult public mutating func save(food: NutritionFood) -> Bool {
        guard food.isValid else { return false }
        customFoods.removeAll { $0.id == food.id }
        customFoods.insert(food, at: 0)
        return true
    }
    @discardableResult public mutating func save(recipe: NutritionRecipe) -> Bool {
        guard recipe.isValid else { return false }
        recipes.removeAll { $0.id == recipe.id }
        recipes.insert(recipe, at: 0)
        return true
    }

    @discardableResult public mutating func log(recipe: NutritionRecipe, servings: Double, meal: NutritionMeal, at date: Date) -> Bool {
        guard recipe.isValid, servings.isFinite, servings > 0 else { return false }
        let multiplier = servings / recipe.yield
        let portions = recipe.ingredients.map { NutritionPortion(food: $0.food, amount: $0.amount * multiplier) }
        guard portions.allSatisfy(\.isValid) else { return false }
        entries += portions.map { NutritionEntry(id: UUID(), portion: $0, meal: meal, date: date, recipeName: recipe.name) }
        return true
    }

    public mutating func removeEntry(id: UUID) { entries.removeAll { $0.id == id } }
    public mutating func removeWater(id: UUID) { water.removeAll { $0.id == id } }
    public mutating func removeRecipe(id: UUID) { recipes.removeAll { $0.id == id } }
    public mutating func removeFood(id: String) { customFoods.removeAll { $0.id == id } }

    public mutating func cache(_ foods: [NutritionFood]) {
        var seen = Set<String>()
        var recent: [NutritionFood] = []
        for food in foods + cachedFoods where food.isValid && food.barcode != nil {
            if food.barcode.map(OpenFoodData.isBarcode) == true && seen.insert(food.id).inserted { recent.append(food) }
            if recent.count == 300 { break }
        }
        cachedFoods = recent
    }

    public func cachedBarcode(_ barcode: String) -> NutritionFood? {
        guard let normalized = OpenFoodData.normalizedGTIN(barcode) else { return nil }
        return cachedFoods.first { $0.barcode.flatMap(OpenFoodData.normalizedGTIN) == normalized }
    }

    public func localFoods(matching query: String) -> [NutritionFood] {
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        var seen = Set<String>()
        return (customFoods + cachedFoods).filter {
            seen.insert($0.id).inserted && (search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) ||
            ($0.brand?.localizedCaseInsensitiveContains(search) == true) || $0.barcode == search)
        }
    }

    public func recentFoods(limit: Int = 20) -> [NutritionFood] {
        var seen = Set<String>()
        var results: [NutritionFood] = []
        for entry in entries.sorted(by: { $0.date > $1.date }) {
            let key = entry.portion.food.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if seen.insert(key).inserted {
                results.append(entry.portion.food)
                if results.count >= limit { break }
            }
        }
        return results
    }

    public func frequentFoods(limit: Int = 20) -> [NutritionFood] {
        var counts: [String: Int] = [:]
        var latest: [String: NutritionFood] = [:]
        for entry in entries.sorted(by: { $0.date < $1.date }) {
            let key = entry.portion.food.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            counts[key, default: 0] += 1
            latest[key] = entry.portion.food
        }
        return counts.sorted { a, b in
            a.value == b.value ? a.key < b.key : a.value > b.value
        }.prefix(limit).compactMap { latest[$0.key] }
    }

    public mutating func toggleFavorite(food: NutritionFood) {
        if favoriteFoodIDs.contains(food.id) {
            favoriteFoodIDs.remove(food.id)
        } else {
            favoriteFoodIDs.insert(food.id)
            if !customFoods.contains(where: { $0.id == food.id }) && !cachedFoods.contains(where: { $0.id == food.id }) && !NutritionCatalog.staples.contains(where: { $0.id == food.id }) {
                _ = save(food: food)
            }
        }
    }

    public func isFavorite(foodID: String) -> Bool {
        favoriteFoodIDs.contains(foodID)
    }

    public func favoriteFoods() -> [NutritionFood] {
        var byID: [String: NutritionFood] = [:]
        for f in NutritionCatalog.staples + cachedFoods + customFoods { byID[f.id] = f }
        for e in entries { byID[e.portion.food.id] = e.portion.food }
        return favoriteFoodIDs.compactMap { byID[$0] }.sorted { $0.name < $1.name }
    }

    @discardableResult
    public mutating func moveEntry(id: UUID, to meal: NutritionMeal) -> Bool {
        guard let idx = entries.firstIndex(where: { $0.id == id }) else { return false }
        entries[idx].meal = meal
        return true
    }

    @discardableResult
    public mutating func copyMeal(from sourceDate: Date, meal: NutritionMeal, to targetDate: Date, targetMeal: NutritionMeal? = nil, calendar: Calendar = .current) -> Int {
        let sourceItems = entries.filter { calendar.isDate($0.date, inSameDayAs: sourceDate) && $0.meal == meal }
        guard !sourceItems.isEmpty else { return 0 }
        let destMeal = targetMeal ?? meal
        var added = 0
        for item in sourceItems where item.portion.isValid {
            entries.append(NutritionEntry(id: UUID(), portion: NutritionPortion(food: item.portion.food, amount: item.portion.amount), meal: destMeal, date: targetDate, recipeName: item.recipeName))
            added += 1
        }
        return added
    }

    @discardableResult
    public mutating func copyDay(from sourceDate: Date, to targetDate: Date, calendar: Calendar = .current) -> Int {
        let sourceItems = entries.filter { calendar.isDate($0.date, inSameDayAs: sourceDate) }
        guard !sourceItems.isEmpty else { return 0 }
        var added = 0
        for item in sourceItems where item.portion.isValid {
            entries.append(NutritionEntry(id: UUID(), portion: NutritionPortion(food: item.portion.food, amount: item.portion.amount), meal: item.meal, date: targetDate, recipeName: item.recipeName))
            added += 1
        }
        return added
    }

    public func loggedDays(limit: Int = 60, calendar: Calendar = .current) -> [NutritionDaySummary] {
        var daySet = Set<Date>()
        for e in entries { daySet.insert(calendar.startOfDay(for: e.date)) }
        for w in water { daySet.insert(calendar.startOfDay(for: w.date)) }
        return daySet.sorted(by: >).prefix(limit).map { summary(on: $0, calendar: calendar) }
    }

    public func summary(on date: Date, calendar: Calendar = .current) -> NutritionDaySummary {
        NutritionDaySummary(date: calendar.startOfDay(for: date),
            entries: entries.filter { calendar.isDate($0.date, inSameDayAs: date) },
            water: water.filter { calendar.isDate($0.date, inSameDayAs: date) })
    }

    public func trend(ending date: Date, days: Int, calendar: Calendar = .current) -> [NutritionDaySummary] {
        guard days > 0 else { return [] }
        let end = calendar.startOfDay(for: date)
        let foodDays = Dictionary(grouping: entries) { calendar.startOfDay(for: $0.date) }
        let waterDays = Dictionary(grouping: water) { calendar.startOfDay(for: $0.date) }
        return (0..<min(days, 366)).reversed().compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: end) else { return nil }
            return NutritionDaySummary(date: day, entries: foodDays[day, default: []], water: waterDays[day, default: []])
        }
    }
}
