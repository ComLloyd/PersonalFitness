import SwiftUI
import FitnessCore

struct NutritionLibrary: View {
    @EnvironmentObject private var store: AppStore
    let date: Date
    @State private var creatingFood = false
    @State private var editingFood: NutritionFood?
    @State private var editingRecipe: NutritionRecipe?
    @State private var servingRecipe: NutritionRecipe?

    var body: some View {
        List {
            Section("Meals and recipes") {
                Button {
                    editingRecipe = NutritionRecipe(name: "", yield: 1, ingredients: [])
                } label: { Label("Create meal or recipe", systemImage: "plus") }
                ForEach(store.data.nutrition.recipes) { recipe in
                    Button { servingRecipe = recipe } label: {
                        VStack(alignment: .leading) {
                            Text(recipe.name).foregroundStyle(.primary)
                            Text("\(recipe.ingredients.count) ingredients · makes \(NutritionFoodEditor.string(recipe.yield)) servings")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .swipeActions {
                        Button(role: .destructive) { store.update { $0.nutrition.removeRecipe(id: recipe.id) } } label: { Label("Delete", systemImage: "trash") }
                        Button { editingRecipe = recipe } label: { Label("Edit", systemImage: "pencil") }.tint(.blue)
                    }
                }
            }
            Section("My foods") {
                Button { creatingFood = true } label: { Label("Create food", systemImage: "plus") }
                ForEach(store.data.nutrition.customFoods) { food in
                    Button(food.name) { editingFood = food }
                        .swipeActions {
                            Button(role: .destructive) { store.update { $0.nutrition.removeFood(id: food.id) } } label: { Label("Delete", systemImage: "trash") }
                        }
                }
            }
        }
        .darkListStyle()
        .navigationTitle("Food library")
        .sheet(isPresented: $creatingFood) {
            NavigationStack {
                NutritionFoodPicker(date: date, purpose: .library) { food, _, _, _, _ in
                    let saved = store.update { $0.nutrition.save(food: food) }
                    if saved { creatingFood = false }
                    return saved
                }.nutritionCancel { creatingFood = false }
            }
        }
        .sheet(item: $editingFood) { food in
            NavigationStack {
                NutritionFoodEditor(food: food, date: date, purpose: .library) { new, _, _, _, _ in
                    let saved = store.update { $0.nutrition.save(food: new) }
                    if saved { editingFood = nil }
                    return saved
                }.nutritionCancel { editingFood = nil }
            }
        }
        .sheet(item: $editingRecipe) { recipe in NavigationStack { NutritionRecipeEditor(recipe: recipe) } }
        .sheet(item: $servingRecipe) { recipe in NavigationStack { NutritionRecipeServing(recipe: recipe, date: date) } }
    }
}

struct NutritionRecipeEditor: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var recipe: NutritionRecipe
    @State private var yieldText: String
    @State private var addingIngredient = false
    @State private var editingIngredient: NutritionPortion?
    @State private var failed = false
    init(recipe: NutritionRecipe) {
        _recipe = State(initialValue: recipe)
        _yieldText = State(initialValue: NutritionFoodEditor.string(recipe.yield))
    }
    private var draft: NutritionRecipe {
        var draft = recipe
        draft.yield = NutritionFoodEditor.number(yieldText) ?? 0
        return draft
    }

    var body: some View {
        Form {
            Section {
                TextField("Meal or recipe name", text: $recipe.name)
                LabeledContent("Servings in whole recipe") {
                    TextField("Servings", text: $yieldText).multilineTextAlignment(.trailing).keyboardType(.decimalPad)
                }
            } footer: { Text("For a saved individual meal, use one serving.") }
            Section("Ingredients for the whole recipe") {
                ForEach(recipe.ingredients) { portion in
                    Button { editingIngredient = portion } label: {
                        LabeledContent(portion.food.name, value: "\(NutritionFoodEditor.string(portion.amount)) \(portion.food.unit.rawValue)")
                    }
                }.onDelete { recipe.ingredients.remove(atOffsets: $0) }
                Button { addingIngredient = true } label: { Label("Add ingredient", systemImage: "plus") }
            }
            Button("Save meal or recipe") {
                if store.update({ $0.nutrition.save(recipe: draft) }) { dismiss() } else { failed = true }
            }.disabled(!draft.isValid)
            if failed { Text("The recipe could not be saved.").foregroundStyle(.red) }
        }
        .darkListStyle()
        .navigationTitle("Meal or recipe").navigationBarTitleDisplayMode(.inline)
        .nutritionCancel { dismiss() }
        .sheet(isPresented: $addingIngredient) {
            NavigationStack {
                NutritionFoodPicker(date: Date(), purpose: .ingredient) { food, amount, _, _, _ in
                    let portion = NutritionPortion(food: food, amount: amount)
                    guard portion.isValid else { return false }
                    recipe.ingredients.append(portion)
                    addingIngredient = false
                    return true
                }.nutritionCancel { addingIngredient = false }
            }
        }
        .sheet(item: $editingIngredient) { ingredient in
            NavigationStack {
                NutritionFoodEditor(food: ingredient.food, amount: ingredient.amount, date: Date(), purpose: .ingredient) { food, amount, _, _, _ in
                    let replacement = NutritionPortion(id: ingredient.id, food: food, amount: amount)
                    guard replacement.isValid, let index = recipe.ingredients.firstIndex(where: { $0.id == ingredient.id }) else { return false }
                    recipe.ingredients[index] = replacement
                    editingIngredient = nil
                    return true
                }.nutritionCancel { editingIngredient = nil }
            }
        }
    }
}

private struct NutritionRecipeServing: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let recipe: NutritionRecipe
    @State private var date: Date
    @State private var meal = NutritionMeal.suggested(at: Date())
    @State private var servings = "1"
    @State private var failed = false
    init(recipe: NutritionRecipe, date: Date) {
        self.recipe = recipe
        _date = State(initialValue: date)
    }
    var body: some View {
        Form {
            Section {
                LabeledContent("Servings eaten") {
                    TextField("Amount", text: $servings).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                }
                Picker("Meal", selection: $meal) { ForEach(NutritionMeal.allCases) { Text($0.rawValue).tag($0) } }
                DatePicker("Logged at", selection: $date, in: ...Date())
            }
            Section("Ingredients in your portion") {
                ForEach(recipe.ingredients) { item in
                    let portion = item.amount * ((NutritionFoodEditor.number(servings) ?? 0) / recipe.yield)
                    LabeledContent(item.food.name, value: "\(NutritionFoodEditor.string(portion)) \(item.food.unit.rawValue)")
                }
            }
            Button("Log this meal") {
                guard let count = NutritionFoodEditor.number(servings) else { return }
                var accepted = false
                let saved = store.update { accepted = $0.nutrition.log(recipe: recipe, servings: count, meal: meal, at: date) }
                if accepted && saved { dismiss() } else { failed = true }
            }.disabled((NutritionFoodEditor.number(servings) ?? 0) <= 0)
            if failed { Text("This meal could not be saved. Check the portion and try again.").foregroundStyle(.red) }
        }.navigationTitle(recipe.name).navigationBarTitleDisplayMode(.inline)
            .nutritionCancel { dismiss() }
    }
}

extension View {
    func nutritionCancel(_ action: @escaping () -> Void) -> some View {
        toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: action) } }
    }
}
