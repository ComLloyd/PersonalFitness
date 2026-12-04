import SwiftUI
import Charts
import FitnessCore

struct NutritionTrends: View {
    @EnvironmentObject private var store: AppStore
    let date: Date
    @State private var days = 7
    @State private var series = "Water"
    private var metric: NutritionMetric? { NutritionMetric(rawValue: series) }
    private var useMetricUnits: Bool { store.data.preferences.metric }
    private var unit: String { metric?.unit ?? (series == "Water" ? (useMetricUnits ? "mL" : "fl oz") : "foods") }
    private func value(_ day: NutritionDaySummary) -> Double? {
        if let metric { return day.nutrients[metric] }
        if series == "Water" { return day.waterML > 0 ? (useMetricUnits ? day.waterML : day.waterML / 29.5735) : nil }
        return day.foodCount > 0 ? Double(day.foodCount) : nil
    }
    var body: some View {
        let data = store.data.nutrition.trend(ending: date, days: days)
        let recorded = data.filter { value($0) != nil }
        List {
            Section {
                Picker("Period", selection: $days) {
                    Text("7 days").tag(7)
                    Text("30 days").tag(30)
                    Text("90 days").tag(90)
                }.pickerStyle(.segmented)
                Picker("Measure", selection: $series) {
                    Text("Water").tag("Water")
                    Text("Food entries").tag("Food entries")
                    ForEach(NutritionMetric.allCases.filter { $0 != .energy || store.data.nutrition.preferences.showsEnergy }) {
                        Text($0.rawValue).tag($0.rawValue)
                    }
                }
            }
            if recorded.isEmpty {
                ContentUnavailableView("No values logged", systemImage: "chart.bar", description: Text("Choose another measure or period."))
            } else {
                Section {
                    Chart(recorded) { day in
                        if let number = value(day) {
                            BarMark(x: .value("Day", day.date, unit: .day), y: .value(unit, number))
                                .foregroundStyle(Theme.mint)
                                .cornerRadius(4)
                                .accessibilityLabel(day.date.formatted(date: .complete, time: .omitted))
                                .accessibilityValue("\(NutritionFoodEditor.string(number)) \(unit)")
                        }
                    }
                    .chartXScale(domain: (data.first?.date ?? date)...(Calendar.current.date(byAdding: .day, value: 1, to: data.last?.date ?? date) ?? date))
                    .frame(height: 160)
                    LabeledContent("Days with values", value: "\(recorded.count) of \(days)")
                } header: { Text("Logged \(series.lowercased()) · \(unit)") } footer: {
                    Text("Blank days have no recorded value. Daily nutrient totals include only foods with available label data.")
                }
                Section("Daily totals") {
                    ForEach(Array(recorded.reversed())) { day in
                        if let number = value(day) {
                            VStack(alignment: .leading) {
                                LabeledContent(day.date.formatted(date: .abbreviated, time: .omitted),
                                    value: "\(number.formatted(.number.precision(.fractionLength(0...1)))) \(unit)")
                                if let metric, day.knownCount(metric) < day.foodCount {
                                    Text("Label data for \(day.knownCount(metric)) of \(day.foodCount) foods")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
        }
        .darkListStyle()
        .navigationTitle("Nutrition trends")
    }
}
