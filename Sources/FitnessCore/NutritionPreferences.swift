import Foundation

public enum NutritionDiet: String, CaseIterable, Codable, Identifiable {
    case mixed = "No preference", vegetarian = "Vegetarian", vegan = "Vegan", pescatarian = "Pescatarian"
    public var id: Self { self }
}

public enum NutritionAllergen: String, CaseIterable, Codable, Identifiable {
    case milk = "Milk", eggs = "Eggs", fish = "Fish", shellfish = "Shellfish", peanuts = "Peanuts"
    case treeNuts = "Tree nuts", soy = "Soy", gluten = "Gluten-containing grains", sesame = "Sesame"
    case mustard = "Mustard", sulphites = "Sulphites", lupin = "Lupin", celery = "Celery"
    public var id: Self { self }
}

public struct NutritionPreferences: Codable {
    public var diet: NutritionDiet = .mixed
    public var allergies: Set<NutritionAllergen> = []
    public var otherRestrictions = ""
    public var showsEnergy = false
    public init() {}
}

public struct NutritionMealIdea: Identifiable {
    public var id: String { name }
    public let name, ingredients, preparation: String
    public let meal: NutritionMeal
    public let allergens: Set<NutritionAllergen>
    public var vegan: Bool { diets.contains(.vegan) }
    fileprivate let diets: Set<NutritionDiet>

    fileprivate init(_ name: String, _ ingredients: String, _ preparation: String,
                     _ meal: NutritionMeal, _ allergens: Set<NutritionAllergen> = [],
                     _ diets: Set<NutritionDiet> = Set(NutritionDiet.allCases)) {
        self.name = name
        self.ingredients = ingredients
        self.preparation = preparation
        self.meal = meal
        self.allergens = allergens
        self.diets = diets
    }

    fileprivate static let ideas = [
        Self("Banana oat bowl", "Rolled oats, sunflower seeds, banana, water",
             "Cook the oats, then add sliced banana and a spoonful of sunflower seeds.", .breakfast, [.gluten]),
        Self("Berry yoghurt bowl", "Plain yoghurt, blueberries, pumpkin seeds",
             "Spoon the berries and seeds over yoghurt. Add more to suit your appetite.", .breakfast, [.milk], [.mixed, .vegetarian, .pescatarian]),
        Self("Breakfast potato skillet", "Potatoes, white beans, spinach, olive oil",
             "Pan-fry diced cooked potatoes, then stir in cooked beans and spinach until hot.", .breakfast),
        Self("Lentil rice bowl", "Brown rice, lentils, carrots, lemon, olive oil",
             "Combine warm cooked rice and lentils with roasted carrots. Finish with lemon and olive oil.", .lunch),
        Self("Salmon and potatoes", "Salmon, potatoes, green beans, olive oil",
             "Serve cooked salmon alongside roasted potatoes and steamed green beans.", .dinner, [.fish], [.mixed, .pescatarian]),
        Self("Black bean tacos", "Corn tortillas, black beans, cabbage, avocado, lime",
             "Warm the tortillas and beans. Top with shredded cabbage, avocado and lime.", .dinner),
        Self("Tofu noodle bowl", "Tofu, rice noodles, broccoli, ginger, sesame oil",
             "Sauté tofu and broccoli with ginger. Toss with cooked rice noodles and sesame oil.", .dinner, [.soy, .sesame]),
        Self("Egg and tomato toast", "Egg, whole wheat bread, tomato, olive oil",
             "Top toast with cooked egg, sliced tomato and a little olive oil.", .lunch, [.eggs, .gluten], [.mixed, .vegetarian, .pescatarian]),
        Self("Apple and seed butter", "Apple, sunflower seed butter",
             "Slice the apple and serve it with seed butter for dipping.", .snack),
        Self("Chickpea cucumber bowl", "Chickpeas, quinoa, cucumber, parsley, lemon, olive oil",
             "Combine cooked quinoa and chickpeas with chopped cucumber and parsley. Dress with lemon and oil.", .lunch),
        Self("Sweet potato and beans", "Sweet potato, pinto beans, avocado, lime",
             "Split a baked sweet potato and fill it with warm beans, avocado and lime.", .dinner)
    ]
}

public extension NutritionState {
    func mealIdea(on date: Date, calendar: Calendar = .current) -> NutritionMealIdea? {
        guard preferences.otherRestrictions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let today = calendar.startOfDay(for: date)
        let logged = Set(entries.filter { calendar.isDate($0.date, inSameDayAs: today) }.map(\.meal))
        let firstUnlogged = [NutritionMeal.breakfast, .lunch, .dinner, .snack].first { !logged.contains($0) }
        let compatible = NutritionMealIdea.ideas.filter {
            $0.diets.contains(preferences.diet) && $0.allergens.isDisjoint(with: preferences.allergies)
        }
        let matchingMeal = compatible.filter { $0.meal == firstUnlogged }
        let candidates = matchingMeal.isEmpty ? compatible : matchingMeal
        guard !candidates.isEmpty else { return nil }
        let dayIndex = calendar.ordinality(of: .day, in: .year, for: today) ?? 1
        return candidates[(dayIndex - 1) % candidates.count]
    }
}
