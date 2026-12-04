import SwiftUI
import AVFoundation
import PhotosUI
import VisionKit
import FitnessCore

private enum FoodPickerTab: String, CaseIterable {
    case search = "Search"
    case recent = "Recent"
    case frequent = "Frequent"
    case favorites = "Favorites"
    case meals = "Meals"
}

struct NutritionFoodPicker: View {
    @EnvironmentObject private var store: AppStore
    let date: Date
    var defaultMeal: NutritionMeal = .suggested(at: Date())
    var autoOpenScanner: Bool = false
    let purpose: NutritionEditorPurpose
    let commit: NutritionFoodCommit

    @State private var activeTab = FoodPickerTab.search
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
    @State private var didAutoScan = false
    @State private var quickLoggedCount = 0
    @State private var lastQuickLoggedName = ""

    var body: some View {
        VStack(spacing: 12) {
            // Search & Instant Capture Bar (MyFitnessPal-inspired)
            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                    TextField("Search foods or barcode…", text: $query)
                        .submitLabel(.search)
                        .onSubmit {
                            activeTab = .search
                            lookup(query)
                        }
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
                                .font(.caption)
                                .foregroundStyle(Theme.textTertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .glassCard(cornerRadius: 14)

                Button { Task { await openCamera() } } label: {
                    Image(systemName: "barcode.viewfinder")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Theme.mint)
                        .frame(width: 42, height: 42)
                        .glassCard(cornerRadius: 14)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Scan barcode")

                PhotosPicker(selection: $photo, matching: .images) {
                    Image(systemName: "camera")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Theme.mint)
                        .frame(width: 42, height: 42)
                        .glassCard(cornerRadius: 14)
                }
                .accessibilityLabel("Identify food from photo")
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)

            if purpose == .log {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(FoodPickerTab.allCases, id: \.self) { tab in
                            let selected = activeTab == tab
                            Button {
                                withAnimation(.easeInOut(duration: 0.18)) { activeTab = tab }
                            } label: {
                                Text(tab.rawValue)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(selected ? Color.black : Theme.textSecondary)
                                    .padding(.horizontal, 13)
                                    .padding(.vertical, 7)
                                    .background(Capsule().fill(selected ? Theme.mint : Color.white.opacity(0.06)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                }

                if quickLoggedCount > 0 {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(Theme.mint)
                        Text("Logged \(lastQuickLoggedName) (\(quickLoggedCount) added to \(defaultMeal.rawValue))")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)
                        Spacer()
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Theme.mintTint))
                    .padding(.horizontal, 16)
                }
            }

            List {
                if readingPhoto || !labels.isEmpty || !photoMessage.isEmpty {
                    Section("Photo recognition") {
                        if readingPhoto { ProgressView("Analyzing photo on-device…") }
                        ForEach(labels, id: \.self) { label in
                            NavigationLink(label) { editor(for: NutritionFood(name: label)) }
                        }
                        if !photoMessage.isEmpty {
                            Text(photoMessage).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }

                switch activeTab {
                case .search:
                    searchSections
                case .recent:
                    recentSections
                case .frequent:
                    frequentSections
                case .favorites:
                    favoritesSections
                case .meals:
                    mealsSections
                }
            }
            .darkListStyle()
        }
        .darkScreenBackground()
        .navigationTitle(purpose == .ingredient ? "Choose ingredient" : "Log food")
        .navigationBarTitleDisplayMode(.inline)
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
                    activeTab = .search
                    lookup(code)
                } onFailure: {
                    scanning = false
                    message = "Camera unavailable. Enter the barcode above."
                }
                .navigationTitle("Scan barcode")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { scanning = false } } }
            }
            .preferredColorScheme(.dark)
            .tint(Theme.mint)
        }
        .sheet(item: $servingRecipe) { recipe in
            NavigationStack {
                QuickRecipeLogSheet(recipe: recipe, date: date, meal: defaultMeal) {
                    servingRecipe = nil
                }
            }
            .preferredColorScheme(.dark)
            .tint(Theme.mint)
        }
        .sheet(item: $creatingRecipe) { recipe in
            NavigationStack { NutritionRecipeEditor(recipe: recipe) }
                .preferredColorScheme(.dark)
                .tint(Theme.mint)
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
                    : "Tap a match to confirm ingredients and portion."
            } catch {
                guard !Task.isCancelled else { return }
                photoMessage = "Could not read photo."
            }
            readingPhoto = false
        }
        .onDisappear { requestTask?.cancel() }
    }

    @ViewBuilder private var searchSections: some View {
        Section {
            NavigationLink {
                editor(for: NutritionFood(name: query))
            } label: {
                Label(query.isEmpty ? "Enter food manually" : "Create \"\(query)\"", systemImage: "square.and.pencil")
                    .foregroundStyle(Theme.mint)
            }
            if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Button { lookup(query) } label: {
                    Label("Search Open Food Facts", systemImage: "magnifyingglass")
                }
                .disabled(searching)
            }
            if searching { ProgressView("Searching…") }
            if !message.isEmpty { Text(message).font(.caption).foregroundStyle(.secondary) }
            if let code = cachedCode {
                Button("Refresh product details") { lookup(code, refresh: true) }.disabled(searching)
            }
            ForEach(remote) { row($0) }
        }

        let remoteIDs = Set(remote.map(\.id))
        let local = store.data.nutrition.localFoods(matching: query).filter { !remoteIDs.contains($0.id) }
        if !local.isEmpty {
            Section("Saved & cached") { ForEach(local.prefix(40)) { row($0) } }
        }

        let localIDs = Set(local.map(\.id)).union(remoteIDs)
        let staples = NutritionCatalog.matching(query).filter { !localIDs.contains($0.id) }
        if !staples.isEmpty {
            Section("Common foods · generic reference") {
                ForEach(staples.prefix(query.isEmpty ? 16 : 36)) { row($0) }
            }
        }

        if let idea = store.data.nutrition.mealIdea(on: date), query.isEmpty {
            Section("Meal idea · \(idea.meal.rawValue)") {
                NavigationLink {
                    editor(for: NutritionFood(name: idea.name, ingredients: idea.ingredients))
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(idea.name).font(.subheadline.weight(.semibold))
                        Text(idea.ingredients).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    @ViewBuilder private var recentSections: some View {
        let recents = store.data.nutrition.recentFoods(limit: 25)
        if recents.isEmpty {
            ContentUnavailableView("No recent foods", systemImage: "clock", description: Text("Foods you log will appear here for quick reuse."))
        } else {
            Section("Recently logged") {
                ForEach(recents) { row($0) }
            }
        }
    }

    @ViewBuilder private var frequentSections: some View {
        let frequent = store.data.nutrition.frequentFoods(limit: 25)
        if frequent.isEmpty {
            ContentUnavailableView("No frequent foods yet", systemImage: "chart.bar.doc.horizontal", description: Text("Foods you log regularly will rise to the top here."))
        } else {
            Section("Most logged") {
                ForEach(frequent) { row($0) }
            }
        }
    }

    @ViewBuilder private var favoritesSections: some View {
        let favs = store.data.nutrition.favoriteFoods()
        if favs.isEmpty {
            ContentUnavailableView("No favorites yet", systemImage: "star", description: Text("Star any food while searching or editing for 1-tap logging."))
        } else {
            Section("Favorites") {
                ForEach(favs) { row($0) }
            }
        }
    }

    @ViewBuilder private var mealsSections: some View {
        Section {
            Button {
                creatingRecipe = NutritionRecipe(name: "", yield: 1, ingredients: [])
            } label: {
                Label("Create saved meal or recipe", systemImage: "plus")
                    .foregroundStyle(Theme.mint)
            }
        }
        let recipes = store.data.nutrition.recipes
        if recipes.isEmpty {
            ContentUnavailableView("No saved meals", systemImage: "fork.knife", description: Text("Create a recipe or save a logged meal to reuse it in one tap."))
        } else {
            Section("Saved meals & recipes") {
                ForEach(recipes) { recipe in
                    Button { servingRecipe = recipe } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(recipe.name).foregroundStyle(Theme.textPrimary)
                            Text("\(recipe.ingredients.count) ingredients · \(NutritionFoodEditor.string(recipe.yield)) servings")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    private func row(_ food: NutritionFood) -> some View {
        let isFav = store.data.nutrition.isFavorite(foodID: food.id)
        return HStack(spacing: 10) {
            NavigationLink {
                editor(for: food)
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(food.name)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Theme.textPrimary)
                        let unitText = (food.unit == .servings && food.referenceAmount == 1) ? "serving" : food.unit.rawValue
                        let basis = "\(NutritionFoodEditor.string(food.referenceAmount)) \(unitText)"
                        Text(food.brand.map { "\(basis) · \($0)" } ?? basis)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    if let kcal = food.facts.energyKcal {
                        Text("\(Int(kcal.rounded())) kcal")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(Theme.mint)
                    }
                }
            }

            if purpose == .log {
                Button {
                    store.update { $0.nutrition.toggleFavorite(food: food) }
                } label: {
                    Image(systemName: isFav ? "star.fill" : "star")
                        .font(.caption)
                        .foregroundStyle(isFav ? Color.yellow : Theme.textTertiary)
                        .frame(width: 26, height: 26)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isFav ? "Remove \(food.name) from favorites" : "Favorite \(food.name)")

                Button {
                    let ok = store.update {
                        _ = $0.nutrition.log(food: food, amount: food.referenceAmount, meal: defaultMeal, at: date)
                    }
                    if ok {
                        quickLoggedCount += 1
                        lastQuickLoggedName = food.name
                        AppSoundEngine.shared.play(.foodLogged, prefs: store.data.preferences.audioCoach)
                    }
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                        .foregroundStyle(Theme.mint)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Quick add \(food.name)")
            }
        }
    }

    private func editor(for food: NutritionFood) -> some View {
        NutritionFoodEditor(food: food, meal: defaultMeal, date: date, purpose: purpose, commit: commit)
    }

    private func lookup(_ input: String, refresh: Bool = false) {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        requestTask?.cancel()
        let barcode = OpenFoodData.isBarcode(value)
        let existing = barcode ? store.data.nutrition.cachedBarcode(value) : nil
        cachedCode = nil
        if !refresh, let existing {
            cachedCode = value
            remote = [existing]
            message = "Cached product details."
            searching = false
            return
        }
        remote = []
        searching = true
        message = ""
        requestTask = Task { @MainActor in
            do {
                let foods = try await NutritionLookup.shared.search(value, barcode: barcode)
                try Task.checkCancellation()
                remote = foods
                if foods.isEmpty { message = "No matching product found." }
                else { _ = store.update { $0.nutrition.cache(foods) } }
            } catch {
                guard !Task.isCancelled else { return }
                if let existing {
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
