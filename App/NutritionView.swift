import SwiftUI
import FitnessCore

public struct NutritionView: View {
    @EnvironmentObject private var store: AppStore
    @State private var date = Date()
    @State private var loggerPresentation: FoodLoggerRequest?
    @State private var loggingWater = false
    @State private var editing: NutritionEntry?
    @State private var savingMeal: NutritionRecipe?
    @State private var expandedMeals: Set<NutritionMeal> = []
    @State private var showHistory = false
    @State private var showTrends = false
    @State private var showLibrary = false
    @State private var showPreferences = false
    @State private var showQuickAdd = false
    @State private var showTargetEditor = false
    @State private var copyToast: String? = nil

    public init() {}

    private struct FoodLoggerRequest: Identifiable {
        let id = UUID()
        let meal: NutritionMeal
        let autoScan: Bool
    }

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
            VStack(spacing: 0) {
                AtmosphericHeaderBackdrop(height: 175, opacity: 0.72)
                Spacer()
                AtmosphericBottomBackdrop(height: 170, opacity: 0.55)
            }
            .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    // Editorial Header + Date Navigation + Options
                    HStack(alignment: .center) {
                        Text("Fuel")
                            .font(.system(size: 38, weight: .bold, design: .serif))
                            .foregroundStyle(Theme.textPrimary)

                        Spacer()

                        HStack(spacing: 4) {
                            Button {
                                if let prev = calendar.date(byAdding: .day, value: -1, to: date) { date = prev }
                            } label: {
                                Image(systemName: "chevron.left")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(Theme.mint)
                                    .frame(width: 28, height: 28)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Previous day")

                            Text(calendar.isDateInToday(date) ? "Today" : date.formatted(.dateTime.month(.abbreviated).day()))
                                .font(.system(size: 13, weight: .semibold, design: .serif))
                                .foregroundStyle(Theme.textPrimary)
                                .frame(minWidth: 46)

                            Button {
                                if let next = calendar.date(byAdding: .day, value: 1, to: date), next <= Date() { date = next }
                            } label: {
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(calendar.isDateInToday(date) ? Theme.textTertiary.opacity(0.6) : Theme.mint)
                                    .frame(width: 28, height: 28)
                            }
                            .buttonStyle(.plain)
                            .disabled(calendar.isDateInToday(date))
                            .accessibilityLabel("Next day")
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(
                            Capsule()
                                .fill(Theme.surface.opacity(0.88))
                                .overlay(Capsule().strokeBorder(Theme.border, lineWidth: 1))
                        )

                        Menu {
                            Button("Quick add calories & macros", systemImage: "bolt.fill") { showQuickAdd = true }
                            Button("Daily calorie & protein targets", systemImage: "target") { showTargetEditor = true }
                            Button("Copy yesterday's meals", systemImage: "doc.on.doc") {
                                if let yesterday = calendar.date(byAdding: .day, value: -1, to: date) {
                                    var count = 0
                                    store.update { count = $0.nutrition.copyDay(from: yesterday, to: logTime, calendar: calendar) }
                                    if count > 0 {
                                        AppSoundEngine.shared.play(.foodLogged, prefs: store.data.preferences.audioCoach)
                                        copyToast = "Copied \(count) \(count == 1 ? "item" : "items") from yesterday"
                                    } else {
                                        copyToast = "No meals logged yesterday"
                                    }
                                }
                            }
                            Divider()
                            Button("Meal history", systemImage: "calendar") { showHistory = true }
                            Button("Nutrition trends", systemImage: "chart.bar") { showTrends = true }
                            Button("Food library & recipes", systemImage: "books.vertical") { showLibrary = true }
                            Button("Dietary preferences", systemImage: "slider.horizontal.3") { showPreferences = true }
                        } label: {
                            EditorialIconButton(symbol: "ellipsis", size: 34)
                        }
                        .accessibilityLabel("Nutrition options")
                    }
                    .padding(.top, 10)

                    if let toast = copyToast {
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(Theme.mint)
                            Text(toast)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(Theme.textPrimary)
                            Spacer()
                            Button { copyToast = nil } label: {
                                Image(systemName: "xmark").font(.caption2).foregroundStyle(Theme.textTertiary)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.vertical, 6)
                    }

                    // Open-Canvas Calorie & Macro Hero (ZERO boxes — tap to edit targets)
                    Button { showTargetEditor = true } label: {
                        openCalorieHero(summary: summary)
                    }
                    .buttonStyle(.plain)

                    // Primary Action Strip: One prominent Log Food button + Barcode Scanner
                    HStack(spacing: 10) {
                        Button {
                            loggerPresentation = FoodLoggerRequest(meal: .suggested(at: logTime), autoScan: false)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "plus")
                                    .font(.subheadline.weight(.bold))
                                Text("Log Food")
                                    .font(.headline)
                            }
                            .foregroundStyle(Theme.onAccent)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(Capsule().fill(Theme.accentGradient))
                        }
                        .buttonStyle(.plain)

                        Button {
                            loggerPresentation = FoodLoggerRequest(meal: .suggested(at: logTime), autoScan: true)
                        } label: {
                            EditorialIconButton(symbol: "barcode.viewfinder", size: 48)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Scan barcode")
                    }

                    EditorialHairline()

                    // Open-Canvas Hydration Row (NO box)
                    openHydrationRow(summary: summary, drinks: drinks)

                    EditorialHairline()

                    // Open-Canvas Food Ledger (ONLY actual logged foods/meals — NO fake items)
                    if entries.isEmpty {
                        openEmptyFuelLedger
                    } else {
                        openLoggedMealsSection(entries: entries)
                    }
                }
                .padding(.horizontal, 22)
                .padding(.bottom, Theme.tabBarClearance + 24)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $loggerPresentation) { request in
            NavigationStack {
                NutritionFoodPicker(
                    date: logTime,
                    defaultMeal: request.meal,
                    autoOpenScanner: request.autoScan,
                    purpose: .log
                ) { food, amount, meal, time, keep in
                    let portion = NutritionPortion(food: food, amount: amount)
                    guard portion.isValid else { return false }
                    let saved = store.update {
                        $0.nutrition.log(food: food, amount: amount, meal: meal, at: time)
                        if keep { $0.nutrition.save(food: food) }
                    }
                    if saved {
                        expandedMeals.insert(meal)
                        AppSoundEngine.shared.play(.foodLogged, prefs: store.data.preferences.audioCoach)
                        loggerPresentation = nil
                    }
                    return saved
                }
                .nutritionCancel { loggerPresentation = nil }
            }
            .tint(Theme.mint)
        }
        .navigationDestination(isPresented: $showHistory) {
            NutritionHistoryView { pickedDate in
                date = pickedDate
                showHistory = false
            }
        }
        .navigationDestination(isPresented: $showTrends) {
            NutritionTrends(date: date)
        }
        .navigationDestination(isPresented: $showLibrary) {
            NutritionLibrary(date: logTime)
        }
        .navigationDestination(isPresented: $showPreferences) {
            NutritionSettingsView()
        }
        .sheet(isPresented: $loggingWater) {
            NavigationStack { NutritionWaterEditor(date: logTime, metric: metric) }
                .tint(Theme.mint)
        }
        .sheet(item: $editing) { entry in
            NavigationStack { NutritionEditEntry(entry: entry) }
                .tint(Theme.mint)
        }
        .sheet(item: $savingMeal) { recipe in
            NavigationStack { NutritionRecipeEditor(recipe: recipe) }
                .tint(Theme.mint)
        }
        .sheet(isPresented: $showQuickAdd) {
            QuickAddCaloriesSheet(defaultMeal: .suggested(at: logTime), logTime: logTime) {
                copyToast = "Quick entry logged"
            }
            .tint(Theme.mint)
        }
        .sheet(isPresented: $showTargetEditor) {
            NutritionTargetOverrideSheet()
                .tint(Theme.mint)
        }
        .onChange(of: store.data.nutrition.entries.count) { _, _ in
            for entry in entryList {
                expandedMeals.insert(entry.meal)
            }
        }
    }

    private func openCalorieHero(summary: NutritionDaySummary) -> some View {
        let baseTargets = AdaptiveNutritionTargets.compute(training: store.data.training, activity: store.data.activity)
        let targetCalories = store.data.preferences.customCalorieTarget ?? baseTargets.calories
        let targetProtein = store.data.preferences.customProteinTarget ?? baseTargets.proteinGrams
        let loggedKcal = summary.nutrients.energyKcal ?? 0
        let calProgress = min(1.0, max(0.0, loggedKcal / Double(max(1, targetCalories))))
        let displayKcal = "\(Int(loggedKcal.rounded()).formatted())"

        let bigNumber = Text(displayKcal)
            .font(.system(size: 68, weight: .bold, design: .serif).monospacedDigit())

        return VStack(spacing: 18) {
            // Centered Calorie Text-Mask Fill (NO card, NO ring, NO separate progress bar)
            VStack(spacing: 4) {
                bigNumber
                    .foregroundStyle(Theme.textSecondary.opacity(0.42))
                    .overlay(
                        GeometryReader { geo in
                            VStack(spacing: 0) {
                                Spacer(minLength: 0)
                                Rectangle()
                                    .fill(Theme.accentGradient)
                                    .frame(height: geo.size.height * calProgress)
                            }
                        }
                        .mask(bigNumber)
                    )
                    .animation(.easeInOut(duration: 0.45), value: calProgress)

                Text("/ \(targetCalories.formatted()) kcal")
                    .font(.system(size: 16, weight: .regular, design: .serif).italic())
                    .foregroundStyle(Theme.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
            .padding(.bottom, 4)

            // 3 Evenly Spaced Centered Macronutrients (NO cards, NO rings)
            HStack(spacing: 0) {
                centeredMacroColumn(
                    label: "Protein",
                    value: summary.nutrients.proteinGrams,
                    target: targetProtein,
                    accent: Theme.mint
                )
                Rectangle().fill(Theme.borderSubtle).frame(width: 1, height: 34)
                centeredMacroColumn(
                    label: "Carbs",
                    value: summary.nutrients.carbohydrateGrams,
                    target: baseTargets.carbsGrams,
                    accent: Color(red: 0.44, green: 0.72, blue: 0.88)
                )
                Rectangle().fill(Theme.borderSubtle).frame(width: 1, height: 34)
                centeredMacroColumn(
                    label: "Fat",
                    value: summary.nutrients.fatGrams,
                    target: baseTargets.fatGrams,
                    accent: Color(red: 0.90, green: 0.68, blue: 0.34)
                )
            }
        }
    }

    private func centeredMacroColumn(label: String, value: Double?, target: Int, accent: Color) -> some View {
        VStack(spacing: 4) {
            Circle()
                .fill(accent)
                .frame(width: 6, height: 6)
            Text(label)
                .font(.system(size: 13, weight: .medium, design: .serif))
                .foregroundStyle(Theme.textPrimary)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value.map { "\($0.formatted(.number.precision(.fractionLength(0...1))))" } ?? "0")
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(Theme.textPrimary)
                Text("/ \(target)g")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var openEmptyFuelLedger: some View {
        let recentFoods = Array(state.recentFoods(limit: 5))
        return VStack(alignment: .leading, spacing: 10) {
            if !recentFoods.isEmpty {
                HStack {
                    EditorialSectionKicker(title: "Recent")
                    Spacer()
                    Button("Meal History") { showHistory = true }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.mint)
                        .buttonStyle(.plain)
                }

                VStack(spacing: 0) {
                    ForEach(Array(recentFoods.enumerated()), id: \.element.id) { idx, food in
                        HStack(spacing: 14) {
                            Image(systemName: Self.foodIcon(for: food.name))
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(Theme.mint)
                                .frame(width: 28)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(food.name)
                                    .font(.system(size: 16, weight: .semibold, design: .serif))
                                    .foregroundStyle(Theme.textPrimary)
                                    .lineLimit(1)
                                let kcal = food.facts.energyKcal.map { "\(Int($0.rounded())) kcal" } ?? "—"
                                Text("\(NutritionFoodEditor.string(food.referenceAmount)) \(food.unit.rawValue)  •  \(kcal)")
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                            }

                            Spacer()

                            Button {
                                store.update { _ = $0.nutrition.log(food: food, amount: food.referenceAmount, meal: .suggested(at: logTime), at: logTime) }
                                AppSoundEngine.shared.play(.foodLogged, prefs: store.data.preferences.audioCoach)
                            } label: {
                                Image(systemName: "plus")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(Theme.mint)
                                    .frame(width: 34, height: 34)
                                    .background(Circle().fill(Theme.mintTint))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Log \(food.name)")
                        }
                        .padding(.vertical, 11)

                        if idx < recentFoods.count - 1 {
                            EditorialHairline()
                        }
                    }
                }
            } else {
                HStack {
                    Text("No foods logged yet for this day.")
                        .font(.system(size: 14, weight: .regular, design: .serif).italic())
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Button("History") { showHistory = true }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.mint)
                        .buttonStyle(.plain)
                }
                .padding(.vertical, 6)
            }
        }
    }

    static func foodIcon(for name: String) -> String {
        let lower = name.lowercased()
        if lower.contains("chicken") || lower.contains("turkey") || lower.contains("beef") || lower.contains("steak") || lower.contains("salmon") || lower.contains("tuna") {
            return "fork.knife"
        }
        if lower.contains("egg") { return "oval.portrait" }
        if lower.contains("oat") || lower.contains("bowl") || lower.contains("rice") || lower.contains("soup") { return "takeoutbag.and.cup.and.straw" }
        if lower.contains("yogurt") || lower.contains("milk") || lower.contains("shake") || lower.contains("whey") || lower.contains("protein") { return "cup.and.saucer" }
        if lower.contains("apple") || lower.contains("banana") || lower.contains("berry") || lower.contains("salad") || lower.contains("avocado") { return "leaf" }
        return "fork.knife"
    }

    private func openHydrationRow(summary: NutritionDaySummary, drinks: [NutritionWater]) -> some View {
        let quickAddML: Double = metric ? 250 : 8 * 29.5735
        let quickAddLabel = metric ? "+250 mL" : "+8 fl oz"

        return HStack(spacing: 12) {
            Button { loggingWater = true } label: {
                HStack(spacing: 10) {
                    Image(systemName: "drop.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color(red: 0.44, green: 0.80, blue: 0.94))
                    Text("Water")
                        .font(.system(size: 17, weight: .semibold, design: .serif))
                        .foregroundStyle(Theme.textPrimary)
                    Text(summary.waterML > 0 ? "· \(Self.waterText(summary.waterML, metric: metric))" : "· None yet")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Spacer()

            if let lastDrink = drinks.last {
                Button {
                    _ = store.update { $0.nutrition.removeWater(id: lastDrink.id) }
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Theme.subtleFill))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Undo last water")
            }

            Button {
                let added = store.update { $0.nutrition.addWater(milliliters: quickAddML, at: logTime) }
                if added {
                    AppSoundEngine.shared.play(.foodLogged, prefs: store.data.preferences.audioCoach)
                }
            } label: {
                Text(quickAddLabel)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.mint)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Theme.mintTint))
            }
            .buttonStyle(.plain)
        }
    }

    private var quickStaplesSection: some View {
        let staples: [(name: String, kcal: Double, p: Double, c: Double, f: Double, icon: String)] = [
            ("Protein Shake", 160, 30, 5, 2, "cup.and.saucer.fill"),
            ("Chicken & Rice", 520, 45, 58, 10, "fork.knife"),
            ("Eggs & Oats", 380, 24, 42, 13, "sun.horizon.fill"),
            ("Greek Yogurt Bowl", 190, 20, 18, 4, "leaf.fill")
        ]

        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                EditorialSectionKicker(title: "1-Tap Quick Add")
                Spacer()
                Button("Copy yesterday") {
                    if let yesterday = calendar.date(byAdding: .day, value: -1, to: date) {
                        var count = 0
                        store.update { count = $0.nutrition.copyDay(from: yesterday, to: logTime, calendar: calendar) }
                        copyToast = count > 0 ? "Copied \(count) items from yesterday" : "No meals logged yesterday"
                    }
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.mint)
                .buttonStyle(.plain)
            }
            .padding(.bottom, 8)

            ForEach(Array(staples.enumerated()), id: \.element.name) { idx, item in
                HStack(spacing: 14) {
                    Image(systemName: item.icon)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Theme.mint)
                        .frame(width: 28)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name)
                            .font(.system(size: 17, weight: .semibold, design: .serif))
                            .foregroundStyle(Theme.textPrimary)
                        Text("\(Int(item.kcal)) kcal  •  \(Int(item.p))g protein")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }

                    Spacer()

                    Button {
                        let food = NutritionFood(
                            name: item.name,
                            unit: .servings,
                            referenceAmount: 1,
                            facts: NutritionFacts(
                                proteinGrams: item.p,
                                carbohydrateGrams: item.c,
                                fatGrams: item.f,
                                energyKcal: item.kcal
                            )
                        )
                        store.update { _ = $0.nutrition.log(food: food, amount: 1, meal: .suggested(at: logTime), at: logTime) }
                        AppSoundEngine.shared.play(.foodLogged, prefs: store.data.preferences.audioCoach)
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Theme.mint)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(Theme.mintTint))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Quick log \(item.name)")
                }
                .padding(.vertical, 12)

                if idx < staples.count - 1 {
                    EditorialHairline()
                }
            }
        }
    }

    private func openLoggedMealsSection(entries: [NutritionEntry]) -> some View {
        let nonEmptyMeals = NutritionMeal.allCases.filter { meal in
            entries.contains { $0.meal == meal }
        }

        return VStack(alignment: .leading, spacing: 18) {
            ForEach(nonEmptyMeals, id: \.self) { meal in
                let items = entries.filter { $0.meal == meal }
                let mealKcal = items.compactMap { $0.portion.value(.energy) }.reduce(0, +)

                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text(meal.rawValue)
                            .font(.system(size: 19, weight: .semibold, design: .serif))
                            .foregroundStyle(Theme.textPrimary)
                        Text("· \(Int(mealKcal.rounded())) kcal")
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)
                        Spacer()
                        Button {
                            loggerPresentation = FoodLoggerRequest(meal: meal, autoScan: false)
                        } label: {
                            Image(systemName: "plus")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Theme.mint)
                                .frame(width: 30, height: 30)
                                .background(Circle().fill(Theme.mintTint))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Add to \(meal.rawValue)")
                    }
                    .padding(.bottom, 6)

                    ForEach(Array(items.enumerated()), id: \.element.id) { idx, entry in
                        Button { editing = entry } label: {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(entry.portion.food.name)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(Theme.textPrimary)
                                        .lineLimit(1)
                                    let unitText = (entry.portion.food.unit == .servings && entry.portion.amount == 1) ? "serving" : entry.portion.food.unit.rawValue
                                    Text("\(NutritionFoodEditor.string(entry.portion.amount)) \(unitText)")
                                        .font(.caption)
                                        .foregroundStyle(Theme.textSecondary)
                                }
                                Spacer()
                                if let kcal = entry.portion.value(.energy) {
                                    Text("\(Int(kcal.rounded())) kcal")
                                        .font(.subheadline.weight(.semibold).monospacedDigit())
                                        .foregroundStyle(Theme.textSecondary)
                                }
                            }
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Duplicate", systemImage: "plus.square.on.square") {
                                _ = store.update { $0.nutrition.log(food: entry.portion.food, amount: entry.portion.amount, meal: entry.meal, at: logTime) }
                            }
                            Button("Delete", systemImage: "trash", role: .destructive) {
                                _ = store.update { $0.nutrition.removeEntry(id: entry.id) }
                            }
                        }

                        if idx < items.count - 1 {
                            EditorialHairline()
                        }
                    }
                }
            }

            // Subtle Meal History access below logged meals
            HStack {
                Spacer()
                Button("View Meal History") { showHistory = true }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .buttonStyle(.plain)
                Spacer()
            }
            .padding(.top, 4)
        }
    }

    private func quickStapleChip(_ label: String, name: String, kcal: Double, p: Double, c: Double, f: Double) -> some View {
        Button {
            let food = NutritionFood(
                name: name,
                unit: .servings,
                referenceAmount: 1,
                facts: NutritionFacts(proteinGrams: p, carbohydrateGrams: c, fatGrams: f, energyKcal: kcal)
            )
            store.update { _ = $0.nutrition.log(food: food, amount: 1, meal: .suggested(at: logTime), at: logTime) }
            AppSoundEngine.shared.play(.foodLogged, prefs: store.data.preferences.audioCoach)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "plus")
                    .font(.caption2.weight(.bold))
                Text(label)
                    .font(.caption.weight(.semibold))
            }
            .foregroundStyle(Theme.mint)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Capsule().fill(Theme.mintTint))
        }
        .buttonStyle(.plain)
    }

    private func calorieSummaryCard(summary: NutritionDaySummary) -> some View {
        let baseTargets = AdaptiveNutritionTargets.compute(training: store.data.training, activity: store.data.activity)
        let targetCalories = store.data.preferences.customCalorieTarget ?? baseTargets.calories
        let targetProtein = store.data.preferences.customProteinTarget ?? baseTargets.proteinGrams
        let targetLabel = (store.data.preferences.customCalorieTarget != nil || store.data.preferences.customProteinTarget != nil) ? "Custom Target" : baseTargets.label
        let loggedKcal = summary.nutrients.energyKcal ?? 0
        let remainingKcal = max(0, targetCalories - Int(loggedKcal.rounded()))
        let calProgress = min(1.0, max(0.0, loggedKcal / Double(max(1, targetCalories))))
        let kcalText: String = {
            if let kcal = summary.nutrients.energyKcal {
                return "\(Int(kcal.rounded()).formatted())"
            }
            return summary.foodCount == 0 ? "0" : "—"
        }()

        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 18) {
                // Smooth Editorial Calorie Ring
                ZStack {
                    Circle()
                        .stroke(Theme.subtleFill, lineWidth: 8)
                    Circle()
                        .trim(from: 0, to: calProgress)
                        .stroke(Theme.accentGradient, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.easeOut(duration: 0.35), value: calProgress)
                    VStack(spacing: 1) {
                        Text(kcalText)
                            .font(.system(size: 22, weight: .bold, design: .serif).monospacedDigit())
                            .foregroundStyle(Theme.textPrimary)
                        Text("kcal")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                .frame(width: 92, height: 92)

                VStack(alignment: .leading, spacing: 6) {
                    EditorialSectionKicker(title: targetLabel)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(remainingKcal.formatted())")
                            .font(.system(size: 28, weight: .bold, design: .serif).monospacedDigit())
                            .foregroundStyle(Theme.textPrimary)
                        Text("left")
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Text("Goal \(targetCalories.formatted()) kcal · \(summary.foodCount) \(summary.foodCount == 1 ? "item" : "items")")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer(minLength: 0)
            }

            EditorialHairline()

            HStack(spacing: 14) {
                macroStat(label: "Protein", value: summary.nutrients.proteinGrams, target: targetProtein, accent: Theme.mint)
                macroStat(label: "Carbs", value: summary.nutrients.carbohydrateGrams, target: baseTargets.carbsGrams, accent: Color(red: 0.44, green: 0.72, blue: 0.88))
                macroStat(label: "Fat", value: summary.nutrients.fatGrams, target: baseTargets.fatGrams, accent: Color(red: 0.90, green: 0.68, blue: 0.34))
            }
        }
        .padding(18)
        .glassCard(cornerRadius: 22)
    }

    private func macroStat(label: String, value: Double?, target: Int, accent: Color) -> some View {
        let current = value ?? 0
        let fraction = min(1.0, max(0.0, current / Double(max(1, target))))
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Circle().fill(accent).frame(width: 6, height: 6)
                Text(label)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value.map { "\($0.formatted(.number.precision(.fractionLength(0...1))))" } ?? "0")
                    .font(.headline.weight(.bold).monospacedDigit())
                    .foregroundStyle(Theme.textPrimary)
                Text("/ \(target)g")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(Theme.textTertiary)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.subtleFill)
                    Capsule()
                        .fill(accent)
                        .frame(width: max(current > 0 ? 4 : 0, geo.size.width * fraction))
                }
            }
            .frame(height: 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func hydrationRow(summary: NutritionDaySummary, drinks: [NutritionWater]) -> some View {
        let quickAddML: Double = metric ? 250 : 8 * 29.5735
        let quickAddLabel = metric ? "+250 mL" : "+8 fl oz"

        return HStack(spacing: 12) {
            Button { loggingWater = true } label: {
                HStack(spacing: 10) {
                    Image(systemName: "drop.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color(red: 0.44, green: 0.84, blue: 0.98))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Water")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                        Text(summary.waterML > 0 ? Self.waterText(summary.waterML, metric: metric) : "None logged")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
            }
            .buttonStyle(.plain)

            Spacer()

            if let latest = drinks.last {
                Button {
                    store.update { $0.nutrition.removeWater(id: latest.id) }
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Theme.subtleFill))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Undo last water entry")
            }

            Button {
                store.update { $0.nutrition.addWater(milliliters: quickAddML, at: logTime) }
                AppSoundEngine.shared.play(.confirm, prefs: store.data.preferences.audioCoach)
            } label: {
                Text(quickAddLabel)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.mint)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Theme.mintTint))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .glassCard(cornerRadius: 18)
    }

    private func expandableMealRow(meal: NutritionMeal, items: [NutritionEntry]) -> some View {
        let isExpanded = expandedMeals.contains(meal)
        let mealCalories = items.compactMap { $0.portion.value(.energy) }.reduce(0, +)
        let hasCalories = items.contains { $0.portion.value(.energy) != nil }

        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Button {
                    guard !items.isEmpty else {
                        loggerPresentation = FoodLoggerRequest(meal: meal, autoScan: false)
                        return
                    }
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                        if isExpanded { expandedMeals.remove(meal) } else { expandedMeals.insert(meal) }
                    }
                } label: {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(meal.rawValue)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.textPrimary)
                            if items.isEmpty {
                                Text("No items")
                                    .font(.caption)
                                    .foregroundStyle(Theme.textTertiary)
                            } else {
                                Text("\(items.count) \(items.count == 1 ? "item" : "items")" + (hasCalories ? " · \(Int(mealCalories.rounded())) kcal" : ""))
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                        }
                        Spacer()
                        if !items.isEmpty {
                            Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Theme.textTertiary)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button {
                    loggerPresentation = FoodLoggerRequest(meal: meal, autoScan: false)
                } label: {
                    Image(systemName: "plus")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.mint)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(Theme.mintTint))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Log \(meal.rawValue)")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)

            if isExpanded && !items.isEmpty {
                Divider().overlay(Theme.subtleFill).padding(.horizontal, 16)
                VStack(spacing: 0) {
                    ForEach(items) { entry in
                        HStack(spacing: 10) {
                            Button { editing = entry } label: {
                                NutritionEntryLabel(entry: entry)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .buttonStyle(.plain)

                            Menu {
                                ForEach(NutritionMeal.allCases.filter { $0 != entry.meal }) { other in
                                    Button("Move to \(other.rawValue)") {
                                        store.update { _ = $0.nutrition.moveEntry(id: entry.id, to: other) }
                                        expandedMeals.insert(other)
                                    }
                                }
                                Button("Duplicate") {
                                    store.update { _ = $0.nutrition.log(food: entry.portion.food, amount: entry.portion.amount, meal: entry.meal, at: logTime) }
                                    AppSoundEngine.shared.play(.foodLogged, prefs: store.data.preferences.audioCoach)
                                }
                                Divider()
                                Button("Delete", role: .destructive) {
                                    store.update { $0.nutrition.removeEntry(id: entry.id) }
                                }
                            } label: {
                                Image(systemName: "ellipsis")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(Theme.textTertiary)
                                    .frame(width: 28, height: 28)
                            }
                            .accessibilityLabel("Options for \(entry.portion.food.name)")
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)

                        if entry.id != items.last?.id {
                            Divider().overlay(Theme.subtleFill).padding(.horizontal, 16)
                        }
                    }

                    HStack {
                        if let yesterday = calendar.date(byAdding: .day, value: -1, to: date),
                           state.entries.contains(where: { calendar.isDate($0.date, inSameDayAs: yesterday) && $0.meal == meal }) {
                            Button("Copy yesterday") {
                                store.update { _ = $0.nutrition.copyMeal(from: yesterday, meal: meal, to: logTime, calendar: calendar) }
                                AppSoundEngine.shared.play(.foodLogged, prefs: store.data.preferences.audioCoach)
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.textSecondary)
                            .buttonStyle(.plain)
                        }
                        Spacer()
                        Button("Save as meal") {
                            savingMeal = NutritionRecipe(name: "", yield: 1, ingredients: items.map {
                                NutritionPortion(food: $0.portion.food, amount: $0.portion.amount)
                            })
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.mint)
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                }
            }
        }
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
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.portion.food.name)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.textPrimary)
                let unitText = (entry.portion.food.unit == .servings && entry.portion.amount == 1) ? "serving" : entry.portion.food.unit.rawValue
                Text("\(NutritionFoodEditor.string(entry.portion.amount)) \(unitText)" + (entry.recipeName.map { " · \($0)" } ?? ""))
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            if let kcal = entry.portion.value(.energy) {
                Text("\(Int(kcal.rounded())) kcal")
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textSecondary)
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

struct NutritionHistoryView: View {
    @EnvironmentObject private var store: AppStore
    let onSelectDate: (Date) -> Void

    var body: some View {
        let days = store.data.nutrition.loggedDays(limit: 60)
        ScrollView(showsIndicators: false) {
            VStack(spacing: 10) {
                if days.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "fork.knife.circle")
                            .font(.system(size: 40))
                            .foregroundStyle(Theme.textTertiary)
                        Text("No meal history yet")
                            .font(.headline)
                            .foregroundStyle(Theme.textPrimary)
                        Text("Logged meals and hydration will appear here day by day.")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(28)
                    .glassCard(cornerRadius: 20)
                } else {
                    ForEach(days) { day in
                        Button { onSelectDate(day.date) } label: {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(day.date.formatted(date: .abbreviated, time: .omitted))
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(Theme.textPrimary)
                                    let p = day.nutrients.proteinGrams.map { "P \(Int($0.rounded()))g" }
                                    let c = day.nutrients.carbohydrateGrams.map { "C \(Int($0.rounded()))g" }
                                    let f = day.nutrients.fatGrams.map { "F \(Int($0.rounded()))g" }
                                    let macroLine = [p, c, f].compactMap { $0 }.joined(separator: " · ")
                                    Text(macroLine.isEmpty ? "\(day.foodCount) foods" : macroLine)
                                        .font(.caption)
                                        .foregroundStyle(Theme.textSecondary)
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    if let kcal = day.nutrients.energyKcal {
                                        Text("\(Int(kcal.rounded())) kcal")
                                            .font(.subheadline.weight(.bold).monospacedDigit())
                                            .foregroundStyle(Theme.mint)
                                    }
                                    if day.waterML > 0 {
                                        Text(NutritionView.waterText(day.waterML, metric: store.data.preferences.metric))
                                            .font(.caption2)
                                            .foregroundStyle(Theme.textTertiary)
                                    }
                                }
                                Image(systemName: "chevron.right")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(Theme.textTertiary)
                            }
                            .padding(14)
                            .glassCard(cornerRadius: 16)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, Theme.tabBarClearance)
        }
        .darkScreenBackground()
        .navigationTitle("Meal history")
        .navigationBarTitleDisplayMode(.inline)
    }
}
