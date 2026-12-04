import SwiftUI
import FitnessCore

public struct NutritionSettingsView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var draft = NutritionPreferences()
    @State private var loaded = false
    @State private var failed = false
    public init() {}
    public var body: some View {
        Form {
            Section("Nutrition tools") {
                NavigationLink { NutritionLibrary(date: Date()) } label: {
                    Label("Food library & saved meals", systemImage: "books.vertical")
                }
                NavigationLink { NutritionTrends(date: Date()) } label: {
                    Label("Nutrition trends", systemImage: "chart.bar")
                }
            }
            Section("Food preferences") {
                Picker("Eating pattern", selection: $draft.diet) {
                    ForEach(NutritionDiet.allCases) { value in Text(value.rawValue).tag(value) }
                }
                Toggle("Show energy in kcal", isOn: $draft.showsEnergy)
            }
            Section {
                ForEach(NutritionAllergen.allCases) { allergen in
                    Toggle(allergen.rawValue, isOn: Binding(get: { draft.allergies.contains(allergen) },
                        set: { enabled in
                            if enabled { draft.allergies.insert(allergen) } else { draft.allergies.remove(allergen) }
                        }))
                }
            } header: { Text("Allergens to avoid") } footer: {
                Text("Meal ideas exclude recipes with these ingredients. Check product labels for ingredients and cross-contact.")
            }
            Section {
                TextField("Other allergies or restrictions", text: $draft.otherRestrictions, axis: .vertical)
            } footer: { Text("Adding a restriction here pauses automatic meal ideas, since the app cannot verify free-text restrictions.") }
            Button("Save preferences") {
                let saved = store.update { $0.nutrition.preferences = draft }
                if saved { dismiss() } else { failed = true }
            }
            if failed { Text("Preferences could not be saved.").foregroundStyle(.red) }
        }
        .darkListStyle()
        .navigationTitle("Dietary preferences").navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if !loaded {
                draft = store.data.nutrition.preferences
                loaded = true
            }
        }
    }
}
