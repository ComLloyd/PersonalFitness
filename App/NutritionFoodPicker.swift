import SwiftUI
import AVFoundation
import PhotosUI
import VisionKit
import FitnessCore

private enum FoodPickerTab: String, CaseIterable {
    case recent = "Recent"
    case meals = "Meals"
    case favourites = "Favourites"
}

struct NutritionFoodPicker: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let date: Date
    var defaultMeal: NutritionMeal = .suggested(at: Date())
    var autoOpenScanner: Bool = false
    let purpose: NutritionEditorPurpose
    let commit: NutritionFoodCommit

    @State private var activeTab = FoodPickerTab.recent
    @State private var query = ""
    @State private var remote: [NutritionFood] = []
    @State private var photo: PhotosPickerItem?
    @State private var labels: [String] = []
    @State private var photoMessage = ""
    @State private var readingPhoto = false
    @State private var message = ""
    @State private var searching = false
    @State private var cachedCode: String?
    @State private var scanning = false
    @State private var requestTask: Task<Void, Never>?
    @State private var servingRecipe: NutritionRecipe?
    @State private var creatingRecipe: NutritionRecipe?
    @State private var pendingDeleteRecipe: NutritionRecipe?
    @State private var didAutoScan = false
    @State private var quickLoggedCount = 0
    @State private var lastQuickLoggedName = ""

    var body: some View {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)

        ZStack(alignment: .top) {
            Theme.bg.ignoresSafeArea()
            AtmosphericHeaderBackdrop(height: 118, opacity: 0.72)

            VStack(spacing: 0) {
                // Header: Cancel on left, centered editorial serif Log Food
                ZStack {
                    HStack {
                        Button("Cancel") { dismiss() }
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Theme.mint)
                            .buttonStyle(.plain)
                        Spacer()
                    }
                    Text(purpose == .ingredient ? "Add Ingredient" : "Log Food")
                        .font(.system(size: 24, weight: .bold, design: .serif))
                        .foregroundStyle(Theme.textPrimary)
                }
                .padding(.horizontal, 20)
                .padding(.top, 14)
                .padding(.bottom, 14)

                // Cohesive Matte Integrated Search + Barcode + Camera + Tabs Component
                integratedSearchComponent
                    .padding(.horizontal, 18)

                if quickLoggedCount > 0 && purpose == .log {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(Theme.mint)
                        Text("Logged \(lastQuickLoggedName) (\(quickLoggedCount) added)")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)
                        Spacer()
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Theme.mintTint))
                    .padding(.horizontal, 18)
                    .padding(.top, 10)
                }

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 20) {
                        // On-device Vision Photo Recognition results
                        if readingPhoto || !labels.isEmpty || !photoMessage.isEmpty {
                            photoRecognitionSection
                        }

                        if !trimmedQuery.isEmpty {
                            liveSearchResults(query: trimmedQuery)
                        } else {
                            switch activeTab {
                            case .recent:
                                recentTabContent
                            case .meals:
                                mealsTabContent
                            case .favourites:
                                favouritesTabContent
                            }
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 16)
                    .padding(.bottom, 40)
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            if autoOpenScanner && !didAutoScan {
                didAutoScan = true
                Task { await openCamera() }
            }
        }
        .sheet(isPresented: $scanning) {
            NavigationStack {
                NutritionScanner { code in
                    scanning = false
                    AppSoundEngine.shared.play(.barcodeScanned, prefs: store.data.preferences.audioCoach)
                    query = code
                    lookup(code)
                } onFailure: {
                    scanning = false
                    message = "Camera unavailable. Enter the barcode above."
                }
                .navigationTitle("Scan barcode")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { scanning = false } } }
            }
            .tint(Theme.mint)
        }
        .sheet(item: $servingRecipe) { recipe in
            NavigationStack {
                QuickRecipeLogSheet(recipe: recipe, date: date, meal: defaultMeal) {
                    servingRecipe = nil
                    AppSoundEngine.shared.play(.foodLogged, prefs: store.data.preferences.audioCoach)
                }
            }
            .tint(Theme.mint)
        }
        .sheet(item: $creatingRecipe) { recipe in
            NavigationStack { NutritionRecipeEditor(recipe: recipe) }
                .tint(Theme.mint)
        }
        .confirmationDialog(
            "Delete saved meal?",
            isPresented: Binding(get: { pendingDeleteRecipe != nil }, set: { if !$0 { pendingDeleteRecipe = nil } }),
            titleVisibility: .visible
        ) {
            if let r = pendingDeleteRecipe {
                Button("Delete \"\(r.name)\"", role: .destructive) {
                    _ = store.update { $0.nutrition.removeRecipe(id: r.id) }
                    pendingDeleteRecipe = nil
                }
            }
            Button("Cancel", role: .cancel) { pendingDeleteRecipe = nil }
        } message: {
            Text("Historical food logs already recorded will not be affected.")
        }
        .task(id: photo) {
            guard let selected = photo else { return }
            labels = []
            photoMessage = ""
            readingPhoto = true
            do {
                guard let bytes = try await selected.loadTransferable(type: Data.self) else { throw CocoaError(.fileReadUnknown) }
                let suggestions = try await NutritionImageLabels.suggest(from: bytes)
                try Task.checkCancellation()
                labels = suggestions
                photoMessage = suggestions.isEmpty
                    ? "No food detected. Enter it manually below."
                    : "Estimated matches — tap to confirm portion & nutrition."
            } catch {
                guard !Task.isCancelled else { return }
                photoMessage = "Could not read photo."
            }
            readingPhoto = false
        }
        .onDisappear { requestTask?.cancel() }
    }

    // MARK: - Integrated Matte Search Component

    private var integratedSearchComponent: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Theme.mint)

                TextField("Search foods or meals...", text: $query)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textPrimary)
                    .submitLabel(.search)
                    .onSubmit { lookup(query) }
                    .onChange(of: query) { _, _ in
                        requestTask?.cancel()
                        searching = false
                        remote = []
                        message = ""
                        cachedCode = nil
                    }

                if !query.isEmpty {
                    Button { query = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.subheadline)
                            .foregroundStyle(Theme.textTertiary)
                    }
                    .buttonStyle(.plain)
                }

                Rectangle().fill(Theme.borderSubtle).frame(width: 1, height: 20)

                Button { Task { await openCamera() } } label: {
                    Image(systemName: "barcode.viewfinder")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(Theme.mint)
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Scan barcode")

                Rectangle().fill(Theme.borderSubtle).frame(width: 1, height: 20)

                PhotosPicker(selection: $photo, matching: .images) {
                    Image(systemName: "camera")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(Theme.mint)
                        .frame(width: 28, height: 28)
                }
                .accessibilityLabel("Identify food from photo")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)

            if purpose == .log {
                EditorialHairline()
                    .padding(.horizontal, 10)

                HStack(spacing: 0) {
                    ForEach(Array(FoodPickerTab.allCases.enumerated()), id: \.element) { idx, tab in
                        let selected = activeTab == tab
                        Button {
                            withAnimation(.easeInOut(duration: 0.16)) {
                                activeTab = tab
                                if !query.isEmpty { query = "" }
                            }
                        } label: {
                            Text(tab.rawValue)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(selected ? Theme.onAccent : Theme.textSecondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 7)
                                .background(
                                    Capsule().fill(selected ? Theme.mint : Color.clear)
                                )
                        }
                        .buttonStyle(.plain)

                        if idx < FoodPickerTab.allCases.count - 1 {
                            Rectangle()
                                .fill(Theme.borderSubtle)
                                .frame(width: 1, height: 14)
                                .padding(.horizontal, 4)
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 7)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Theme.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Theme.border, lineWidth: 1)
                )
        )
    }

    // MARK: - Create Meal Action (Compact, Matte)

    private var createMealAction: some View {
        Button {
            creatingRecipe = NutritionRecipe(name: "", yield: 1, ingredients: [])
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Theme.mintTint)
                        .frame(width: 44, height: 44)
                    Image(systemName: "takeoutbag.and.cup.and.straw")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Theme.mint)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Create Meal")
                        .font(.system(size: 17, weight: .semibold, design: .serif))
                        .foregroundStyle(Theme.textPrimary)
                    Text("Combine foods, save it, and log it later")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.mint)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Theme.surface)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(Theme.border, lineWidth: 1)
                    )
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Tabs

    @ViewBuilder
    private var recentTabContent: some View {
        if purpose == .log {
            createMealAction
        }

        // Only show YOUR MEALS when user actually has saved meals (NO fake meals)
        let recipes = store.data.nutrition.recipes
        if purpose == .log && !recipes.isEmpty {
            savedMealsCarousel(recipes: recipes)
        }

        // Recent foods (actual logged recents; falls back to whole-food staples if brand-new account)
        let loggedRecents = store.data.nutrition.recentFoods(limit: 15)
        let displayFoods = loggedRecents.isEmpty ? Array(NutritionCatalog.staples.prefix(12)) : loggedRecents

        VStack(alignment: .leading, spacing: 4) {
            EditorialSectionKicker(title: loggedRecents.isEmpty ? "Common Foods" : "Recent")
                .padding(.bottom, 4)

            ForEach(Array(displayFoods.enumerated()), id: \.element.id) { idx, food in
                openFoodRow(food)
                if idx < displayFoods.count - 1 {
                    EditorialHairline()
                }
            }
        }
    }

    @ViewBuilder
    private var mealsTabContent: some View {
        createMealAction

        let recipes = store.data.nutrition.recipes
        if recipes.isEmpty {
            Text("No saved meals yet. Tap Create Meal above to combine foods into a reusable meal.")
                .font(.system(size: 14, weight: .regular, design: .serif).italic())
                .foregroundStyle(Theme.textSecondary)
                .padding(.vertical, 8)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                EditorialSectionKicker(title: "Your Meals")
                    .padding(.bottom, 4)

                ForEach(Array(recipes.enumerated()), id: \.element.id) { idx, recipe in
                    savedMealListRow(recipe)
                    if idx < recipes.count - 1 {
                        EditorialHairline()
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var favouritesTabContent: some View {
        let favFoods = store.data.nutrition.favoriteFoods()
        if favFoods.isEmpty {
            Text("No favourites saved yet. Tap the star inside any food's details to keep it here.")
                .font(.system(size: 14, weight: .regular, design: .serif).italic())
                .foregroundStyle(Theme.textSecondary)
                .padding(.vertical, 8)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                EditorialSectionKicker(title: "Favourites")
                    .padding(.bottom, 4)

                ForEach(Array(favFoods.enumerated()), id: \.element.id) { idx, food in
                    openFoodRow(food)
                    if idx < favFoods.count - 1 {
                        EditorialHairline()
                    }
                }
            }
        }
    }

    // MARK: - Horizontal Saved Meals Collection

    private func savedMealsCarousel(recipes: [NutritionRecipe]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                EditorialSectionKicker(title: "Your Meals")
                Spacer()
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) { activeTab = .meals }
                } label: {
                    HStack(spacing: 3) {
                        Text("See All")
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.bold))
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.mint)
                }
                .buttonStyle(.plain)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(recipes) { recipe in
                        let totalKcal = recipe.ingredients.compactMap { $0.value(.energy) }.reduce(0, +)
                        let perServingKcal = recipe.yield > 0 ? totalKcal / recipe.yield : totalKcal
                        let kcalText = perServingKcal > 0 ? "\(Int(perServingKcal.rounded())) kcal" : "—"

                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Image(systemName: NutritionView.foodIcon(for: recipe.name))
                                    .font(.title3)
                                    .foregroundStyle(Theme.mint)
                                Spacer()
                                Menu {
                                    Button("Log 1 Serving", systemImage: "plus.circle") {
                                        quickLogRecipe(recipe)
                                    }
                                    Button("Choose Servings", systemImage: "slider.horizontal.3") {
                                        servingRecipe = recipe
                                    }
                                    Button("Edit Meal", systemImage: "pencil") {
                                        creatingRecipe = recipe
                                    }
                                    Button("Duplicate", systemImage: "plus.square.on.square") {
                                        let copy = NutritionRecipe(name: "\(recipe.name) Copy", yield: recipe.yield, ingredients: recipe.ingredients)
                                        _ = store.update { $0.nutrition.save(recipe: copy) }
                                    }
                                    Divider()
                                    Button("Delete", systemImage: "trash", role: .destructive) {
                                        pendingDeleteRecipe = recipe
                                    }
                                } label: {
                                    Image(systemName: "ellipsis")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(Theme.textSecondary)
                                        .frame(width: 26, height: 26)
                                }
                            }

                            Spacer(minLength: 4)

                            Text(recipe.name)
                                .font(.system(size: 15, weight: .semibold, design: .serif))
                                .foregroundStyle(Theme.textPrimary)
                                .lineLimit(2)

                            Text(kcalText)
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        .padding(12)
                        .frame(width: 132, height: 116, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(Theme.surface)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .strokeBorder(Theme.border, lineWidth: 1)
                                )
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .onTapGesture {
                            quickLogRecipe(recipe)
                        }
                    }
                }
            }
        }
    }

    private func savedMealListRow(_ recipe: NutritionRecipe) -> some View {
        let totalKcal = recipe.ingredients.compactMap { $0.value(.energy) }.reduce(0, +)
        let perServingKcal = recipe.yield > 0 ? totalKcal / recipe.yield : totalKcal
        let kcalText = perServingKcal > 0 ? "\(Int(perServingKcal.rounded())) kcal" : "—"
        return HStack(spacing: 14) {
            Button { servingRecipe = recipe } label: {
                HStack(spacing: 14) {
                    Image(systemName: NutritionView.foodIcon(for: recipe.name))
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(Theme.mint)
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(recipe.name)
                            .font(.system(size: 16, weight: .semibold, design: .serif))
                            .foregroundStyle(Theme.textPrimary)
                        Text("\(recipe.ingredients.count) ingredients  •  \(kcalText)")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Menu {
                Button("Edit Meal", systemImage: "pencil") { creatingRecipe = recipe }
                Button("Duplicate", systemImage: "plus.square.on.square") {
                    let copy = NutritionRecipe(name: "\(recipe.name) Copy", yield: recipe.yield, ingredients: recipe.ingredients)
                    _ = store.update { $0.nutrition.save(recipe: copy) }
                }
                Button("Delete", systemImage: "trash", role: .destructive) { pendingDeleteRecipe = recipe }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 30, height: 30)
            }

            Button { quickLogRecipe(recipe) } label: {
                Image(systemName: "plus")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.mint)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Theme.mintTint))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Quick log \(recipe.name)")
        }
        .padding(.vertical, 10)
    }

    // MARK: - Live Search Results

    @ViewBuilder
    private func liveSearchResults(query: String) -> some View {
        let localFoods = store.data.nutrition.localFoods(matching: query)
        let refFoods = NutritionCatalog.staples.filter { $0.name.localizedCaseInsensitiveContains(query) }
        let matchedRecipes = store.data.nutrition.recipes.filter { $0.name.localizedCaseInsensitiveContains(query) }

        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Button { lookup(query) } label: {
                    HStack(spacing: 6) {
                        if searching {
                            ProgressView().scaleEffect(0.75).tint(Theme.onAccent)
                        } else {
                            Image(systemName: "globe")
                        }
                        Text(searching ? "Searching…" : "Search Online Database")
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(Theme.onAccent)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(Capsule().fill(Theme.mint))
                }
                .buttonStyle(.plain)
                .disabled(searching)

                NavigationLink {
                    editor(for: NutritionFood(name: query))
                } label: {
                    Text("Custom Food")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.mint)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(Capsule().fill(Theme.mintTint))
                }
                .buttonStyle(.plain)
            }

            if !message.isEmpty {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }

            if let code = cachedCode {
                Button("Refresh product details") { lookup(code, refresh: true) }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.mint)
                    .disabled(searching)
            }

            if !remote.isEmpty {
                EditorialSectionKicker(title: "Online Results")
                ForEach(Array(remote.enumerated()), id: \.element.id) { idx, food in
                    openFoodRow(food)
                    if idx < remote.count - 1 { EditorialHairline() }
                }
            }

            if purpose == .log && !matchedRecipes.isEmpty {
                EditorialSectionKicker(title: "Saved Meals")
                ForEach(Array(matchedRecipes.enumerated()), id: \.element.id) { idx, recipe in
                    savedMealListRow(recipe)
                    if idx < matchedRecipes.count - 1 { EditorialHairline() }
                }
            }

            let combined = (localFoods + refFoods).reduce(into: [NutritionFood]()) { acc, item in
                if !acc.contains(where: { $0.id == item.id }) { acc.append(item) }
            }
            if !combined.isEmpty {
                EditorialSectionKicker(title: "Matches")
                ForEach(Array(combined.prefix(25).enumerated()), id: \.element.id) { idx, food in
                    openFoodRow(food)
                    if idx < min(25, combined.count) - 1 { EditorialHairline() }
                }
            } else if remote.isEmpty && !searching {
                Text("No local matches — tap Search Online Database or Custom Food above.")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }

    // MARK: - Photo Recognition Section

    private var photoRecognitionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            EditorialSectionKicker(title: "Photo Recognition")
            if readingPhoto {
                HStack(spacing: 8) {
                    ProgressView().tint(Theme.mint)
                    Text("Analyzing photo on-device…")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            ForEach(labels, id: \.self) { label in
                NavigationLink {
                    editor(for: NutritionFood(name: label))
                } label: {
                    HStack {
                        Image(systemName: "sparkles")
                            .font(.caption)
                            .foregroundStyle(Theme.mint)
                        Text(label)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption2)
                            .foregroundStyle(Theme.textTertiary)
                    }
                    .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
                EditorialHairline()
            }
            if !photoMessage.isEmpty {
                Text(photoMessage)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }

    // MARK: - Open Food Row (NO box, NO Generic Reference spam)

    private func openFoodRow(_ food: NutritionFood) -> some View {
        let unitText = (food.unit == .servings && food.referenceAmount == 1) ? "1 serving" : "\(NutritionFoodEditor.string(food.referenceAmount)) \(food.unit.rawValue)"
        let kcalText = food.facts.energyKcal.map { "\(Int($0.rounded())) kcal" } ?? "—"

        return HStack(spacing: 14) {
            NavigationLink {
                editor(for: food)
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: NutritionView.foodIcon(for: food.name))
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(Theme.mint)
                        .frame(width: 28)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(food.name)
                            .font(.system(size: 16, weight: .semibold, design: .serif))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)
                        Text("\(unitText)  •  \(kcalText)")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if purpose == .log {
                Button {
                    let saved = store.update {
                        $0.nutrition.log(food: food, amount: food.referenceAmount, meal: defaultMeal, at: date)
                    }
                    if saved {
                        quickLoggedCount += 1
                        lastQuickLoggedName = food.name
                        AppSoundEngine.shared.play(.foodLogged, prefs: store.data.preferences.audioCoach)
                    }
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Theme.mint)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Theme.mintTint))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Quick add \(food.name)")
            }
        }
        .padding(.vertical, 11)
    }

    // MARK: - Helpers

    private func quickLogRecipe(_ recipe: NutritionRecipe) {
        var accepted = false
        let saved = store.update { accepted = $0.nutrition.log(recipe: recipe, servings: 1, meal: defaultMeal, at: date) }
        if accepted && saved {
            quickLoggedCount += 1
            lastQuickLoggedName = recipe.name
            AppSoundEngine.shared.play(.foodLogged, prefs: store.data.preferences.audioCoach)
        }
    }

    private func editor(for food: NutritionFood) -> some View {
        NutritionFoodEditor(food: food, amount: food.referenceAmount, meal: defaultMeal, date: date, purpose: purpose, commit: commit)
    }

    private func lookup(_ raw: String, refresh: Bool = false) {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        requestTask?.cancel()
        message = ""
        cachedCode = nil
        let isCode = value.allSatisfy(\.isNumber) && value.count >= 8
        if isCode, !refresh, let cached = store.data.nutrition.cachedBarcode(value) {
            remote = [cached]
            cachedCode = value
            return
        }
        searching = true
        requestTask = Task {
            do {
                if isCode {
                    if let found = try await NutritionLookup.barcode(value) {
                        try Task.checkCancellation()
                        store.update { $0.nutrition.cache([found]) }
                        remote = [found]
                    } else {
                        message = "No product found for barcode \(value). Create it manually above."
                    }
                } else {
                    let found = try await NutritionLookup.search(value)
                    try Task.checkCancellation()
                    remote = found
                    if found.isEmpty { message = "No online results for \"\(value)\"." }
                }
            } catch {
                guard !Task.isCancelled else { return }
                if isCode, let existing = store.data.nutrition.cachedBarcode(value) {
                    remote = [existing]
                    cachedCode = value
                    message = "Showing saved copy. " + error.localizedDescription
                } else {
                    message = error.localizedDescription
                }
            }
            searching = false
        }
    }

    @MainActor private func openCamera() async {
        guard DataScannerViewController.isSupported else {
            message = "Barcode scanning is unavailable on this device."
            return
        }
        let permission = AVCaptureDevice.authorizationStatus(for: .video)
        let allowed: Bool
        if permission == .notDetermined { allowed = await AVCaptureDevice.requestAccess(for: .video) }
        else { allowed = permission == .authorized }
        guard allowed, DataScannerViewController.isAvailable else {
            message = "Camera access is unavailable. Enter a barcode above."
            return
        }
        scanning = true
    }
}

private struct QuickRecipeLogSheet: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let recipe: NutritionRecipe
    let date: Date
    @State private var meal: NutritionMeal
    @State private var servings = "1"
    let onLogged: () -> Void

    init(recipe: NutritionRecipe, date: Date, meal: NutritionMeal, onLogged: @escaping () -> Void) {
        self.recipe = recipe
        self.date = date
        _meal = State(initialValue: meal)
        self.onLogged = onLogged
    }

    var body: some View {
        Form {
            Section {
                LabeledContent("Servings eaten") {
                    TextField("1", text: $servings).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                }
                Picker("Meal", selection: $meal) {
                    ForEach(NutritionMeal.allCases) { Text($0.rawValue).tag($0) }
                }
            }
            Button("Log meal") {
                guard let count = NutritionFoodEditor.number(servings), count > 0 else { return }
                var accepted = false
                let saved = store.update { accepted = $0.nutrition.log(recipe: recipe, servings: count, meal: meal, at: date) }
                if accepted && saved {
                    dismiss()
                    onLogged()
                }
            }
            .disabled((NutritionFoodEditor.number(servings) ?? 0) <= 0)
        }
        .darkListStyle()
        .navigationTitle(recipe.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
        }
    }
}
