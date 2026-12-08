import SwiftUI
import FitnessCore

/// Searchable Workout History browser (Hevy / Strong style) with volume, PR badges, and 1-tap Recap.
struct WorkoutHistoryView: View {
    @EnvironmentObject var store: AppStore
    @State private var search = ""

    private var metric: Bool { store.data.preferences.metric }
    private var weightUnit: String { metric ? "kg" : "lb" }

    var body: some View {
        let training = store.data.training
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let sessions = training.history.sorted { $0.startedAt > $1.startedAt }.filter { s in
            guard !q.isEmpty else { return true }
            if s.title.localizedCaseInsensitiveContains(q) { return true }
            return s.sets.contains { set in
                training.exercise(id: set.exerciseID)?.name.localizedCaseInsensitiveContains(q) == true
            }
        }

        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(Theme.textTertiary)
                    TextField("Search workouts or exercises...", text: $search)
                        .foregroundStyle(Theme.textPrimary)
                    if !search.isEmpty {
                        Button { search = "" } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.textTertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .glassCard(cornerRadius: 16)

                if sessions.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.title2)
                            .foregroundStyle(Theme.textTertiary)
                        Text(training.history.isEmpty ? "No completed workouts yet" : "No matching sessions")
                            .font(.headline)
                            .foregroundStyle(Theme.textPrimary)
                        Text("Completed workouts appear here with full set logs, volume, and PR tracking.")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 36)
                    .padding(.horizontal, 20)
                    .glassCard(cornerRadius: 20)
                } else {
                    Text("\(sessions.count) \(sessions.count == 1 ? "SESSION" : "SESSIONS")")
                        .font(.caption2.weight(.bold))
                        .tracking(0.8)
                        .foregroundStyle(Theme.textSecondary)
                        .padding(.leading, 4)

                    LazyVStack(spacing: 10) {
                        ForEach(sessions) { session in
                            NavigationLink { TrainingRecap(session: session) } label: {
                                sessionRow(session, training: training)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .padding(.bottom, Theme.tabBarClearance)
        }
        .darkScreenBackground()
        .navigationTitle("Workout History")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func sessionRow(_ session: TrainingSession, training: TrainingState) -> some View {
        let mins = max(1, Int(round(session.durationSeconds / 60)))
        let prCount = session.sets.filter { training.isRecord($0) }.count
        let vol = metric ? session.totalVolumeKg : (session.totalVolumeKg / 0.45359237)

        return HStack(spacing: 12) {
            WorkoutIconTile(symbol: prCount > 0 ? "medal.fill" : "checkmark.circle.fill", size: 42)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(session.title)
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                    if prCount > 0 {
                        Text("\(prCount) PR")
                            .font(.system(size: 9.5, weight: .black))
                            .foregroundStyle(Theme.onAccent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Theme.mint))
                    }
                }
                Text(session.startedAt.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute()))
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
                HStack(spacing: 10) {
                    Text("\(mins) min")
                    Text("·")
                    Text("\(session.sets.count) sets")
                    if vol > 0 {
                        Text("·")
                        Text("\(Int(vol.rounded()).formatted()) \(weightUnit)")
                    }
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(Theme.mint)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.textTertiary)
        }
        .padding(14)
        .glassCard(cornerRadius: 18)
    }
}

/// Fast MyFitnessPal / MacroFactor-style Quick Add Calories & Macros sheet.
struct QuickAddCaloriesSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let defaultMeal: NutritionMeal
    let logTime: Date
    let onSaved: () -> Void

    @State private var meal: NutritionMeal = .lunch
    @State private var name = "Quick Entry"
    @State private var caloriesText = ""
    @State private var proteinText = ""
    @State private var carbsText = ""
    @State private var fatText = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Quick Entry") {
                    TextField("Meal name", text: $name)
                    Picker("Meal", selection: $meal) {
                        ForEach(NutritionMeal.allCases, id: \.self) { m in
                            Text(m.rawValue).tag(m)
                        }
                    }
                }
                Section("Calories & Macros") {
                    LabeledContent("Calories (kcal)") {
                        TextField("e.g. 550", text: $caloriesText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Protein (g)") {
                        TextField("Optional", text: $proteinText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Carbs (g)") {
                        TextField("Optional", text: $carbsText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Fat (g)") {
                        TextField("Optional", text: $fatText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                }
            }
            .darkListStyle()
            .navigationTitle("Quick Add")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Log") {
                        let kcal = Double(caloriesText)
                        let prot = Double(proteinText)
                        let carbs = Double(carbsText)
                        let fat = Double(fatText)
                        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        let food = NutritionFood(
                            name: cleanName.isEmpty ? "Quick Entry" : cleanName,
                            unit: .servings,
                            referenceAmount: 1,
                            facts: NutritionFacts(
                                proteinGrams: prot,
                                carbohydrateGrams: carbs,
                                fatGrams: fat,
                                energyKcal: kcal
                            )
                        )
                        store.update { _ = $0.nutrition.log(food: food, amount: 1, meal: meal, at: logTime) }
                        AppSoundEngine.shared.play(.foodLogged, prefs: store.data.preferences.audioCoach)
                        onSaved()
                        dismiss()
                    }
                    .disabled(caloriesText.isEmpty && proteinText.isEmpty && carbsText.isEmpty && fatText.isEmpty)
                }
            }
            .onAppear { meal = defaultMeal }
        }
    }
}

/// Customize Daily Calorie & Protein Targets (or reset to MacroFactor-style Adaptive Targets).
struct NutritionTargetOverrideSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var caloriesText = ""
    @State private var proteinText = ""

    var body: some View {
        let adaptive = AdaptiveNutritionTargets.compute(training: store.data.training, activity: store.data.activity)
        NavigationStack {
            Form {
                Section("Adaptive Baseline (\(adaptive.label))") {
                    LabeledContent("Recommended Calories", value: "\(adaptive.calories.formatted()) kcal")
                    LabeledContent("Recommended Protein", value: "\(adaptive.proteinGrams) g")
                }
                Section("Custom Override (Leave blank for Adaptive)") {
                    LabeledContent("Daily Calories (kcal)") {
                        TextField("\(adaptive.calories)", text: $caloriesText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Daily Protein (g)") {
                        TextField("\(adaptive.proteinGrams)", text: $proteinText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                    }
                }
                if store.data.preferences.customCalorieTarget != nil || store.data.preferences.customProteinTarget != nil {
                    Section {
                        Button("Reset to Adaptive Targets", role: .destructive) {
                            store.update {
                                $0.preferences.customCalorieTarget = nil
                                $0.preferences.customProteinTarget = nil
                            }
                            dismiss()
                        }
                    }
                }
            }
            .darkListStyle()
            .navigationTitle("Daily Targets")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let cal = Int(caloriesText.trimmingCharacters(in: .whitespacesAndNewlines))
                        let prot = Int(proteinText.trimmingCharacters(in: .whitespacesAndNewlines))
                        store.update {
                            $0.preferences.customCalorieTarget = cal.flatMap { (1000...6000).contains($0) ? $0 : nil }
                            $0.preferences.customProteinTarget = prot.flatMap { (40...400).contains($0) ? $0 : nil }
                        }
                        dismiss()
                    }
                }
            }
            .onAppear {
                if let c = store.data.preferences.customCalorieTarget { caloriesText = "\(c)" }
                if let p = store.data.preferences.customProteinTarget { proteinText = "\(p)" }
            }
        }
    }
}
