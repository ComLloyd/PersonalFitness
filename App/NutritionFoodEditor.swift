import SwiftUI
import FitnessCore

enum NutritionEditorPurpose {
    case log, edit, ingredient, library
    var action: String {
        switch self {
        case .log: return "Log food"
        case .edit: return "Save changes"
        case .ingredient: return "Add ingredient"
        case .library: return "Save to my foods"
        }
    }
}

typealias NutritionFoodCommit = (NutritionFood, Double, NutritionMeal, Date, Bool) -> Bool

struct NutritionFoodEditor: View {
    @EnvironmentObject private var store: AppStore
    let purpose: NutritionEditorPurpose
    let commit: NutritionFoodCommit
    @State private var food: NutritionFood
    @State private var amount: String
    @State private var reference: String
    @State private var fields: [NutritionMetric: String]
    @State private var meal: NutritionMeal
    @State private var date: Date
    @State private var saveFood = false
    @State private var failed = false

    init(food: NutritionFood, amount: Double? = nil, meal: NutritionMeal = .suggested(at: Date()),
         date: Date, purpose: NutritionEditorPurpose, commit: @escaping NutritionFoodCommit) {
        self.purpose = purpose
        self.commit = commit
        _food = State(initialValue: food)
        _amount = State(initialValue: Self.string(amount ?? food.referenceAmount))
        _reference = State(initialValue: Self.string(food.referenceAmount))
        _fields = State(initialValue: Dictionary(uniqueKeysWithValues: NutritionMetric.allCases.compactMap { key in
            food.facts[key].map { (key, Self.string($0)) }
        }))
        _meal = State(initialValue: meal)
        _date = State(initialValue: date)
    }

    static func string(_ value: Double) -> String {
        value.formatted(.number.grouping(.never).precision(.fractionLength(0...6)))
    }
    static func number(_ text: String) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = trimmed.replacingOccurrences(of: Locale.current.decimalSeparator ?? ".", with: ".")
        guard let value = Double(normalized), value.isFinite else { return nil }
        return value
    }
    private var processed: NutritionFood? {
        var result = food
        guard let basis = Self.number(reference) else { return nil }
        result.referenceAmount = basis
        result.name = result.name.trimmingCharacters(in: .whitespacesAndNewlines)
        for metric in NutritionMetric.allCases {
            let field = fields[metric, default: ""].trimmingCharacters(in: .whitespacesAndNewlines)
            if !field.isEmpty && Self.number(field) == nil { return nil }
            result.facts[metric] = Self.number(field)
        }
        return result.isValid ? result : nil
    }

    var body: some View {
        let livePortion: NutritionPortion? = {
            guard let f = processed, let q = Self.number(purpose == .library ? reference : amount), q > 0 else { return nil }
            let p = NutritionPortion(food: f, amount: q)
            return p.isValid ? p : nil
        }()

        Form {
            if let portion = livePortion {
                Section {
                    HStack(spacing: 12) {
                        liveMacroBadge("Calories", portion.value(.energy).map { "\(Int($0.rounded()))" } ?? "—", unit: "kcal", highlight: true)
                        liveMacroBadge("Protein", portion.value(.protein).map { Self.string(($0 * 10).rounded() / 10) } ?? "—", unit: "g", highlight: false)
                        liveMacroBadge("Carbs", portion.value(.carbohydrate).map { Self.string(($0 * 10).rounded() / 10) } ?? "—", unit: "g", highlight: false)
                        liveMacroBadge("Fat", portion.value(.fat).map { Self.string(($0 * 10).rounded() / 10) } ?? "—", unit: "g", highlight: false)
                    }
                    .padding(.vertical, 4)
                }
            }

            Section("Food identity") {
                TextField("Food name", text: $food.name, axis: .vertical)
                TextField("Ingredients, if known", text: $food.ingredients, axis: .vertical)
                if let brand = food.brand, !brand.isEmpty { LabeledContent("Brand", value: brand) }
                if !food.declaredAllergens.isEmpty {
                    LabeledContent("Listed allergens", value: food.declaredAllergens.joined(separator: ", "))
                }
                if let barcode = food.barcode, let url = URL(string: "https://world.openfoodfacts.org/product/\(barcode)"), OpenFoodData.isBarcode(barcode) {
                    Link("Source · Open Food Facts", destination: url)
                }
            }
            if !store.data.nutrition.preferences.allergies.isEmpty || !store.data.nutrition.preferences.otherRestrictions.isEmpty {
                Section("Your restrictions") {
                    Text((store.data.nutrition.preferences.allergies.map(\.rawValue).sorted() + [store.data.nutrition.preferences.otherRestrictions])
                        .filter { !$0.isEmpty }.joined(separator: ", "))
                    Text("Check the package for ingredients, allergens and cross-contact information.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            Section("Portion") {
                Picker("Measure", selection: $food.unit) {
                    ForEach(NutritionUnit.allCases) { unit in Text(unit.rawValue).tag(unit) }
                }
                if purpose != .library {
                    quantityField(purpose == .ingredient ? "Amount in whole recipe" : "Amount eaten", text: $amount)
                    if let basis = Self.number(reference), basis > 0 {
                        HStack(spacing: 8) {
                            ForEach([0.5, 1.0, 1.5, 2.0], id: \.self) { mult in
                                Button("\(mult == 1.0 ? "1" : (mult == 2.0 ? "2" : String(mult)))×") {
                                    amount = Self.string((basis * mult * 10).rounded() / 10)
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.mint)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(Theme.mintTint))
                                .buttonStyle(.plain)
                            }
                            Spacer()
                        }
                    }
                }
                if purpose == .log || purpose == .edit {
                    Picker("Meal", selection: $meal) {
                        ForEach(NutritionMeal.allCases) { value in Text(value.rawValue).tag(value) }
                    }
                    DatePicker("Logged at", selection: $date, in: ...Date())
                }
            }
            Section {
                quantityField("Label amount", text: $reference)
                let orderedMetrics: [NutritionMetric] = [.energy, .protein, .carbohydrate, .fat, .fiber, .sodium]
                ForEach(orderedMetrics.filter { $0 != .energy || store.data.nutrition.preferences.showsEnergy }) { metric in
                    LabeledContent("\(metric == .energy ? "Calories" : metric.rawValue) (\(metric.unit))") {
                        TextField("Unknown", text: Binding(get: { fields[metric] ?? "" }, set: { fields[metric] = $0 }))
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                            .accessibilityLabel("\(metric.rawValue) per label amount, \(metric.unit)")
                    }
                }
            } header: { Text("Optional nutrition label") } footer: {
                Text("Enter values per \(food.unit.rawValue). Leave unknown fields blank.")
            }
            Section {
                if purpose == .log || purpose == .edit {
                    Toggle("Save to my foods", isOn: $saveFood)
                }
                Button(purpose.action) {
                    guard let result = processed, let quantity = Self.number(purpose == .library ? reference : amount) else { return }
                    failed = !commit(result, quantity, meal, date, saveFood || purpose == .library)
                }
                .disabled(processed == nil || !((Self.number(purpose == .library ? reference : amount) ?? 0) > 0))
                if failed { Text("This change could not be saved. Check the amounts and try again.").foregroundStyle(.red) }
            }
        }
        .darkListStyle()
        .navigationTitle(purpose == .ingredient ? "Recipe ingredient" : "Review food")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func quantityField(_ title: String, text: Binding<String>) -> some View {
        LabeledContent(title) {
            HStack {
                TextField("Amount", text: text).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                    .accessibilityLabel("\(title) in \(food.unit.rawValue)")
                Text(food.unit.rawValue).foregroundStyle(.secondary)
            }
        }
    }

    private func liveMacroBadge(_ label: String, _ value: String, unit: String, highlight: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(Theme.textTertiary)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(highlight ? Theme.mint : Theme.textPrimary)
                Text(unit)
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
