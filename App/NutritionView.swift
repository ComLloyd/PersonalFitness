import SwiftUI
import FitnessCore

public struct NutritionView: View {
    @EnvironmentObject private var store: AppStore
    @State private var date = Date()
    @State private var loggingFood = false
    @State private var loggingWater = false
    @State private var editing: NutritionEntry?
    @State private var savingMeal: NutritionRecipe?
    @State private var expandedIdea = false

    public init() {}

    private let calendar = Calendar.current
    private var state: NutritionState { store.data.nutrition }
    private var metric: Bool { store.data.preferences.metric }

    private var logTime: Date {
        if calendar.isDateInToday(date) { return Date() }
        let now = calendar.dateComponents([.hour, .minute], from: Date())
        return calendar.date(bySettingHour: now.hour ?? 12, minute: now.minute ?? 0, second: 0, of: date) ?? date
    }

    var entryList: [NutritionEntry] {
        state.entries.filter { calendar.isDate($0.date, inSameDayAs: date) }.sorted { $0.date < $1.date }
    }

    public var body: some View {
        let summary = state.summary(on: date)
        let entries = entryList
        let drinks = state.water.filter { calendar.isDate($0.date, inSameDayAs: date) }.sorted { $0.date < $1.date }

        ZStack(alignment: .top) {
            Theme.bg.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    // Header + date stepper
                    HStack(alignment: .center) {
                        Text("Nutrient")
                            .font(.system(size: 32, weight: .bold))
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
                        HStack(spacing: 8) {
                            Button {
                                if let prev = calendar.date(byAdding: .day, value: -1, to: date) { date = prev }
                            } label: {
                                Image(systemName: "chevron.left")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(Theme.mint)
                                    .frame(width: 30, height: 30)
                                    .background(Circle().fill(Color.white.opacity(0.06)))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Previous day")

                            Text(calendar.isDateInToday(date) ? "Today" : date.formatted(.dateTime.month(.abbreviated).day()))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.textPrimary)
                                .frame(minWidth: 58)

                            Button {
                                if let next = calendar.date(byAdding: .day, value: 1, to: date), next <= Date() { date = next }
                            } label: {
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(calendar.isDateInToday(date) ? Theme.textTertiary : Theme.mint)
                                    .frame(width: 30, height: 30)
                                    .background(Circle().fill(Color.white.opacity(0.06)))
                            }
                            .buttonStyle(.plain)
                            .disabled(calendar.isDateInToday(date))
                            .accessibilityLabel("Next day")
                        }
                    }

                    // Fast logging action bar
                    HStack(spacing: 10) {
                        quickActionTile(icon: "magnifyingglass", title: "Log food") { loggingFood = true }
                        quickActionTile(icon: "barcode.viewfinder", title: "Barcode") { loggingFood = true }
                        quickActionTile(icon: "drop.fill", title: "Water") { loggingWater = true }
                        NavigationLink { NutritionLibrary(date: logTime) } label: {
                            quickActionLabel(icon: "books.vertical.fill", title: "Library")
                        }
                        .buttonStyle(.plain)
                    }

                    // Daily nutrition summary card
                    dailyFuelCard(summary: summary)

                    // Hydration card with 1-tap quick-add
                    hydrationCard(summary: summary, drinks: drinks)

                    // Personalized meal idea
                    if let idea = state.mealIdea(on: date) {
                        VStack(alignment: .leading, spacing: 8) {
                            Button {
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) { expandedIdea.toggle() }
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: "sparkles")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(Theme.mint)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("MEAL IDEA · \(idea.meal.rawValue.uppercased())")
                                            .font(.caption2.weight(.semibold))
                                            .tracking(0.6)
                                            .foregroundStyle(Theme.mint)
                                        Text(idea.name)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(Theme.textPrimary)
                                    }
                                    Spacer()
                                    Image(systemName: expandedIdea ? "chevron.up" : "chevron.down")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(Theme.textTertiary)
                                }
                            }
                            .buttonStyle(.plain)

                            if expandedIdea {
                                Divider().overlay(Color.white.opacity(0.08))
                                Text(idea.ingredients)
                                    .font(.caption)
                                    .foregroundStyle(Theme.textPrimary.opacity(0.88))
                                Text(idea.preparation)
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                                if !state.preferences.allergies.isEmpty {
                                    Text("Always verify product labels for allergens and cross-contact.")
                                        .font(.caption2)
                                        .foregroundStyle(Theme.textTertiary)
                                }
                            }
                        }
                        .padding(15)
                        .glassCard(cornerRadius: 20)
                    } else if !state.preferences.otherRestrictions.isEmpty {
                        HStack(spacing: 10) {
                            Image(systemName: "info.circle")
                                .foregroundStyle(Theme.mint)
                            Text("Automatic meal ideas are paused for custom restrictions. Use your saved recipes in Library.")
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        .padding(14)
                        .glassCard(cornerRadius: 16)
                    }

                    // Meal sections (Breakfast, Lunch, Dinner, Snack)
                    VStack(spacing: 10) {
                        ForEach(NutritionMeal.allCases) { meal in
                            let items = entries.filter { $0.meal == meal }
                            mealSectionCard(meal: meal, items: items)
                        }
                    }

                    // Secondary navigation
                    VStack(spacing: 10) {
                        NavigationLink { NutritionTrends(date: date) } label: {
                            footerLink(icon: "chart.bar.fill", title: "Nutrient trends", subtitle: "7, 30, and 90-day fueling & hydration history")
                        }
                        .buttonStyle(.plain)

                        NavigationLink { NutritionHistory() } label: {
                            footerLink(icon: "clock.fill", title: "Meal history", subtitle: "Search and edit past logged foods")
                        }
                        .buttonStyle(.plain)

                        NavigationLink { NutritionSettingsView() } label: {
                            footerLink(icon: "slider.horizontal.3", title: "Dietary preferences", subtitle: "Eating pattern, allergens & energy display")
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 10)
                .padding(.bottom, Theme.tabBarClearance)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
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
            .preferredColorScheme(.dark)
            .tint(Theme.mint)
        }
        .sheet(isPresented: $loggingWater) {
            NavigationStack { NutritionWaterEditor(date: logTime, metric: metric) }
                .preferredColorScheme(.dark)
                .tint(Theme.mint)
        }
        .sheet(item: $editing) { entry in
            NavigationStack { NutritionEditEntry(entry: entry) }
                .preferredColorScheme(.dark)
                .tint(Theme.mint)
        }
        .sheet(item: $savingMeal) { recipe in
            NavigationStack { NutritionRecipeEditor(recipe: recipe) }
                .preferredColorScheme(.dark)
                .tint(Theme.mint)
        }
    }

    private func quickActionTile(icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            quickActionLabel(icon: icon, title: title)
        }
        .buttonStyle(.plain)
    }

    private func quickActionLabel(icon: String, title: String) -> some View {
        VStack(spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.mint)
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.textPrimary.opacity(0.9))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .glassCard(cornerRadius: 16)
    }

    private func dailyFuelCard(summary: NutritionDaySummary) -> some View {
        let protein = summary.nutrients.proteinGrams ?? 0
        let carbs = summary.nutrients.carbohydrateGrams ?? 0
        let fat = summary.nutrients.fatGrams ?? 0
        let macroTotal = max(0.01, protein + carbs + fat)
        let hasAnyMacro = summary.nutrients.proteinGrams != nil || summary.nutrients.carbohydrateGrams != nil || summary.nutrients.fatGrams != nil

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("DAILY FUEL")
                        .font(.caption2.weight(.semibold))
                        .tracking(0.8)
                        .foregroundStyle(Theme.mint)
                    Text(summary.foodCount == 0 ? "Nothing logged yet" : "\(summary.foodCount) \(summary.foodCount == 1 ? "food" : "foods") logged")
                        .font(.headline)
                        .foregroundStyle(Theme.textPrimary)
                }
                Spacer()
                if state.preferences.showsEnergy, let kcal = summary.nutrients.energyKcal {
                    Text("\(Int(kcal.rounded())) kcal")
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.mint)
                }
            }

            if hasAnyMacro {
                HStack(spacing: 10) {
                    macroPill("Protein", summary.nutrients.proteinGrams, color: Theme.mint)
                    macroPill("Carbs", summary.nutrients.carbohydrateGrams, color: Color(red: 0.42, green: 0.78, blue: 0.96))
                    macroPill("Fat", summary.nutrients.fatGrams, color: Color(red: 0.94, green: 0.76, blue: 0.36))
                }

                GeometryReader { geo in
                    HStack(spacing: 3) {
                        if protein > 0 {
                            Capsule().fill(Theme.mint).frame(width: max(6, geo.size.width * (protein / macroTotal) - 2))
                        }
                        if carbs > 0 {
                            Capsule().fill(Color(red: 0.42, green: 0.78, blue: 0.96)).frame(width: max(6, geo.size.width * (carbs / macroTotal) - 2))
                        }
                        if fat > 0 {
                            Capsule().fill(Color(red: 0.94, green: 0.76, blue: 0.36)).frame(width: max(6, geo.size.width * (fat / macroTotal) - 2))
                        }
                    }
                }
                .frame(height: 6)

                if let fiber = summary.nutrients.fiberGrams {
                    Text("Fibre: \(fiber.formatted(.number.precision(.fractionLength(0...1)))) g · Focus on steady fueling and variety.")
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                }
            } else {
                Text("Log a meal, scan a package barcode, or classify a photo to track daily nutrients. Label amounts are optional.")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .padding(16)
        .glassCard(cornerRadius: 22, highlighted: summary.foodCount > 0)
    }

    private func macroPill(_ name: String, _ grams: Double?, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Circle().fill(color).frame(width: 6, height: 6)
                Text(name)
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
            }
            Text(grams.map { "\($0.formatted(.number.precision(.fractionLength(0...1)))) g" } ?? "—")
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(Theme.textPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.045)))
    }

    private func hydrationCard(summary: NutritionDaySummary, drinks: [NutritionWater]) -> some View {
        let presets: [(String, Double)] = metric
            ? [("+250 mL", 250), ("+500 mL", 500)]
            : [("+8 fl oz", 8 * 29.5735), ("+16 fl oz", 16 * 29.5735)]
        let visualFill = min(1.0, summary.waterML / 2500.0)

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                HStack(spacing: 9) {
                    Image(systemName: "drop.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color(red: 0.42, green: 0.84, blue: 0.98))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Hydration")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                        Text(summary.waterML > 0 ? Self.waterText(summary.waterML, metric: metric) + " logged" : "Tap below to log water")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                Spacer()
                HStack(spacing: 6) {
                    ForEach(presets, id: \.0) { label, ml in
                        Button {
                            store.update { $0.nutrition.addWater(milliliters: ml, at: logTime) }
                        } label: {
                            Text(label)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Color.black)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(Theme.mint))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.08))
                    if visualFill > 0 {
                        Capsule()
                            .fill(LinearGradient(colors: [Color(red: 0.34, green: 0.78, blue: 0.96), Theme.mint], startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(8, geo.size.width * visualFill))
                    }
                }
            }
            .frame(height: 5)

            if let latest = drinks.last {
                HStack {
                    Text("Last logged \(latest.date.formatted(date: .omitted, time: .shortened)) · \(Self.waterText(latest.milliliters, metric: metric))")
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                    Spacer()
                    Button("Undo") {
                        store.update { $0.nutrition.removeWater(id: latest.id) }
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.mint)
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(15)
        .glassCard(cornerRadius: 20)
    }

    private func mealSectionCard(meal: NutritionMeal, items: [NutritionEntry]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(meal.rawValue)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                if !items.isEmpty {
                    Button("Save meal") {
                        savingMeal = NutritionRecipe(name: "", yield: 1, ingredients: items.map {
                            NutritionPortion(food: $0.portion.food, amount: $0.portion.amount)
                        })
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.mint)
                    .buttonStyle(.plain)
                }
                Button {
                    loggingFood = true
                } label: {
                    Image(systemName: "plus")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.mint)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(Theme.mintTint))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add to \(meal.rawValue)")
            }

            if items.isEmpty {
                Text("No \(meal.rawValue.lowercased()) items logged")
                    .font(.caption)
                    .foregroundStyle(Theme.textTertiary)
            } else {
                ForEach(items) { entry in
                    HStack {
                        Button { editing = entry } label: {
                            NutritionEntryLabel(entry: entry)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.plain)

                        Button {
                            store.update { $0.nutrition.removeEntry(id: entry.id) }
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(Theme.textTertiary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Remove \(entry.portion.food.name)")
                    }
                    if entry.id != items.last?.id {
                        Divider().overlay(Color.white.opacity(0.06))
                    }
                }
            }
        }
        .padding(15)
        .glassCard(cornerRadius: 18)
    }

    private func footerLink(icon: String, title: String, subtitle: String) -> some View {
        HStack(spacing: 12) {
            WorkoutIconTile(symbol: icon, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                Text(subtitle).font(.caption).foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).foregroundStyle(Theme.textTertiary)
        }
        .padding(14)
        .glassCard(cornerRadius: 18)
    }

    static func waterText(_ ml: Double, metric: Bool) -> String {
        if metric { return "\(NutritionFoodEditor.string(ml.rounded())) mL" }
        return "\((ml / 29.5735).formatted(.number.precision(.fractionLength(0...1)))) fl oz"
    }
}

private struct NutritionEntryLabel: View {
    let entry: NutritionEntry
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(entry.portion.food.name)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.textPrimary)
            Text("\(NutritionFoodEditor.string(entry.portion.amount)) \(entry.portion.food.unit.rawValue) · \(entry.date.formatted(date: .omitted, time: .shortened))")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
            if let recipe = entry.recipeName {
                Text(recipe)
                    .font(.caption2)
                    .foregroundStyle(Theme.mint)
            }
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
                                Text(entry.meal.rawValue).font(.caption).foregroundStyle(Theme.mint)
                                NutritionEntryLabel(entry: entry)
                            }
                        }
                    }
                }
            }
        }
        .darkListStyle()
        .navigationTitle("Meal history")
        .searchable(text: $query, prompt: "Search foods or meals")
        .sheet(item: $editing) { entry in
            NavigationStack { NutritionEditEntry(entry: entry) }
                .preferredColorScheme(.dark)
                .tint(Theme.mint)
        }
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
        }
        .darkListStyle()
        .navigationTitle("Log water")
        .navigationBarTitleDisplayMode(.inline)
        .nutritionCancel { dismiss() }
    }
}
