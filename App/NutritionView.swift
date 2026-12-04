import SwiftUI
import FitnessCore

public struct NutritionView: View {
    @EnvironmentObject private var store: AppStore
    @State private var date = Date()
    @State private var loggingFood = false
    @State private var loggingWater = false
    @State private var editing: NutritionEntry?
    @State private var savingMeal: NutritionRecipe?
    public init() {}

    private var state: NutritionState { store.data.nutrition }
    private var logTime: Date {
        if Calendar.current.isDateInToday(date) { return Date() }
        let now = Calendar.current.dateComponents([.hour, .minute], from: Date())
        return Calendar.current.date(bySettingHour: now.hour ?? 12, minute: now.minute ?? 0, second: 0, of: date) ?? date
    }
    var entryList: [NutritionEntry] {
        state.entries.filter { Calendar.current.isDate($0.date, inSameDayAs: date) }.sorted { $0.date < $1.date }
    }
    public var body: some View {
        List {
            Section {
                DatePicker("Journal date", selection: $date, in: ...Date(), displayedComponents: .date)
                Button { loggingFood = true } label: { Label("Log food", systemImage: "fork.knife") }
                Button { loggingWater = true } label: { Label("Log water", systemImage: "drop") }
            }
            let summary = state.summary(on: date)
            if summary.foodCount > 0 {
                Section("Logged nutrients") {
                    ForEach(NutritionMetric.allCases.filter { $0 != .energy || state.preferences.showsEnergy }) { metric in
                        if let value = summary.nutrients[metric] {
                            VStack(alignment: .leading) {
                                LabeledContent(metric.rawValue, value: "\(value.formatted(.number.precision(.fractionLength(0...1)))) \(metric.unit)")
                                if summary.knownCount(metric) < summary.foodCount {
                                    Text("Label data for \(summary.knownCount(metric)) of \(summary.foodCount) foods")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    if !NutritionMetric.allCases.contains(where: {
                        ($0 != .energy || state.preferences.showsEnergy) && summary.nutrients[$0] != nil
                    }) {
                        Text("No nutrient amounts entered for these foods.").foregroundStyle(.secondary)
                    }
                }
            }
            if let idea = state.mealIdea(on: date) {
                Section("Meal idea · \(idea.meal.rawValue)") {
                    DisclosureGroup(idea.name) {
                        Text(idea.ingredients).font(.subheadline)
                        Text(idea.preparation)
                        if !state.preferences.allergies.isEmpty {
                            Text("Check every ingredient label for your allergens and possible cross-contact.").font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
            } else if !state.preferences.otherRestrictions.isEmpty {
                Section("Meal ideas") {
                    Text("Automatic meal ideas are paused for your additional restrictions. Your saved meals are in the food library.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
            let entries = entryList
            if entries.isEmpty {
                Section("Meals") { Text("No foods logged for this day.").foregroundStyle(.secondary) }
            } else {
                ForEach(NutritionMeal.allCases) { meal in
                    let items = entries.filter { $0.meal == meal }
                    if !items.isEmpty {
                        Section(meal.rawValue) {
                            ForEach(items) { entry in
                                Button { editing = entry } label: { NutritionEntryLabel(entry: entry) }
                                    .swipeActions {
                                        Button(role: .destructive) { store.update { $0.nutrition.removeEntry(id: entry.id) } } label: { Label("Delete", systemImage: "trash") }
                                    }
                            }
                            Button("Save \(meal.rawValue.lowercased()) as a meal") {
                                savingMeal = NutritionRecipe(name: "", yield: 1, ingredients: items.map {
                                    NutritionPortion(food: $0.portion.food, amount: $0.portion.amount)
                                })
                            }.font(.subheadline)
                        }
                    }
                }
            }
            let drinks = state.water.filter { Calendar.current.isDate($0.date, inSameDayAs: date) }.sorted { $0.date < $1.date }
            if !drinks.isEmpty {
                let metric = store.data.preferences.metric
                Section("Water · \(Self.waterText(summary.waterML, metric: metric)) logged") {
                    ForEach(drinks) { drink in
                        LabeledContent(drink.date.formatted(date: .omitted, time: .shortened), value: Self.waterText(drink.milliliters, metric: metric))
                            .swipeActions {
                                Button(role: .destructive) { store.update { $0.nutrition.removeWater(id: drink.id) } } label: { Label("Delete", systemImage: "trash") }
                            }
                    }
                }
            }
            Section {
                NavigationLink { NutritionLibrary(date: logTime) } label: { Label("Food library", systemImage: "books.vertical") }
                NavigationLink { NutritionHistory() } label: { Label("Meal history", systemImage: "clock") }
                NavigationLink { NutritionTrends(date: date) } label: { Label("Nutrition trends", systemImage: "chart.bar") }
                NavigationLink { NutritionSettingsView() } label: { Label("Dietary preferences", systemImage: "slider.horizontal.3") }
            }
        }
        .navigationTitle("Nutrition")
        .sheet(isPresented: $loggingFood) {
            NavigationStack {
                NutritionFoodPicker(date: logTime, purpose: .log) { food, amount, meal, time, keep in
                    let portion = NutritionPortion(food: food, amount: amount)
                    guard portion.isValid else { return false }
                    let saved = store.update {
                        $0.nutrition.log(food: food, amount: amount, meal: meal, at: time)
                        if keep { $0.nutrition.save(food: food) }
                    }
                    if saved { loggingFood = false }
                    return saved
                }.nutritionCancel { loggingFood = false }
            }
        }
        .sheet(isPresented: $loggingWater) { NavigationStack { NutritionWaterEditor(date: logTime, metric: store.data.preferences.metric) } }
        .sheet(item: $editing) { entry in NavigationStack { NutritionEditEntry(entry: entry) } }
        .sheet(item: $savingMeal) { recipe in NavigationStack { NutritionRecipeEditor(recipe: recipe) } }
    }

    static func waterText(_ ml: Double, metric: Bool) -> String {
        if metric { return "\(NutritionFoodEditor.string(ml.rounded())) mL" }
        return "\((ml / 29.5735).formatted(.number.precision(.fractionLength(0...1)))) fl oz"
    }
}

private struct NutritionEntryLabel: View {
    let entry: NutritionEntry
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(entry.portion.food.name).foregroundStyle(.primary)
            Text("\(NutritionFoodEditor.string(entry.portion.amount)) \(entry.portion.food.unit.rawValue) · \(entry.date.formatted(date: .omitted, time: .shortened))")
                .font(.subheadline).foregroundStyle(.secondary)
            if let recipe = entry.recipeName { Text(recipe).font(.caption).foregroundStyle(.secondary) }
        }
    }
}

private struct NutritionEditEntry: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let entry: NutritionEntry
    var body: some View {
        NutritionFoodEditor(food: entry.portion.food, amount: entry.portion.amount, meal: entry.meal, date: entry.date,
            purpose: .edit) { food, amount, meal, time, keep in
                var accepted = false
                let saved = store.update {
                    accepted = $0.nutrition.replaceEntry(id: entry.id, food: food, amount: amount, meal: meal, at: time)
                    if accepted && keep { $0.nutrition.save(food: food) }
                }
                if accepted && saved { dismiss() }
                return accepted && saved
            }.nutritionCancel { dismiss() }
    }
}

private struct NutritionHistory: View {
    @EnvironmentObject private var store: AppStore
    @State private var query = ""
    @State private var editing: NutritionEntry?
    var body: some View {
        let matches = store.data.nutrition.entries.filter {
            query.isEmpty || $0.portion.food.name.localizedCaseInsensitiveContains(query) ||
                $0.meal.rawValue.localizedCaseInsensitiveContains(query) || ($0.recipeName?.localizedCaseInsensitiveContains(query) == true)
        }
        let groups = Dictionary(grouping: matches) { Calendar.current.startOfDay(for: $0.date) }
        List {
            if matches.isEmpty {
                ContentUnavailableView("No matching foods", systemImage: "fork.knife",
                    description: Text(query.isEmpty ? "Your logged meals will appear here." : "Try another food or meal name."))
            }
            ForEach(groups.keys.sorted(by: >), id: \.self) { day in
                Section(day.formatted(date: .abbreviated, time: .omitted)) {
                    ForEach((groups[day] ?? []).sorted { $0.date > $1.date }) { entry in
                        Button { editing = entry } label: {
                            VStack(alignment: .leading) {
                                Text(entry.meal.rawValue).font(.caption).foregroundStyle(.secondary)
                                NutritionEntryLabel(entry: entry)
                            }
                        }
                    }
                }
            }
        }.navigationTitle("Meal history").searchable(text: $query, prompt: "Search foods or meals")
            .sheet(item: $editing) { entry in NavigationStack { NutritionEditEntry(entry: entry) } }
    }
}

private struct NutritionWaterEditor: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let metric: Bool
    @State private var date: Date
    @State private var amount: String
    @State private var failed = false
    init(date: Date, metric: Bool) {
        self.metric = metric
        _date = State(initialValue: date)
        _amount = State(initialValue: metric ? "250" : "8")
    }
    private var presets: [Int] { metric ? [250, 500, 750] : [8, 16, 24] }
    var body: some View {
        Form {
            Section {
                LabeledContent(metric ? "Water (mL)" : "Water (fl oz)") {
                    TextField("Amount", text: $amount).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                }
                HStack(spacing: 8) {
                    ForEach(presets, id: \.self) { preset in
                        Button("\(preset) \(metric ? "mL" : "fl oz")") { amount = "\(preset)" }
                            .buttonStyle(.bordered)
                    }
                }
                DatePicker("Logged at", selection: $date, in: ...Date())
            }
            Button("Log water") {
                guard let value = NutritionFoodEditor.number(amount), value > 0 else { return }
                let ml = metric ? value : value * 29.5735
                if store.update({ $0.nutrition.addWater(milliliters: ml, at: date) }) { dismiss() } else { failed = true }
            }.disabled((NutritionFoodEditor.number(amount) ?? 0) <= 0)
            if failed { Text("Water could not be saved.").foregroundStyle(.red) }
        }.navigationTitle("Log water").navigationBarTitleDisplayMode(.inline).nutritionCancel { dismiss() }
    }
}
