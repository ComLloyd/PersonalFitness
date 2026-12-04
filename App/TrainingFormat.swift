import SwiftUI
import FitnessCore

enum TrainingFormat {
    static func muscle(_ key: String) -> String {
        key.replacingOccurrences(of: "([a-z])([A-Z])", with: "$1 $2", options: .regularExpression).capitalized
    }
    static func load(_ kg: Double, metric: Bool) -> String {
        let number = metric ? kg : kg / 0.45359237
        return number.formatted(.number.precision(.fractionLength(0...1))) + (metric ? " kg" : " lb")
    }
    static func duration(_ seconds: Int) -> String {
        if seconds < 60 { return "\(seconds) sec" }
        let extra = seconds % 60
        return "\(seconds / 60) min" + (extra == 0 ? "" : " \(extra) sec")
    }
    static func target(_ item: TrainingPrescription, metric: Bool) -> String {
        let work = item.seconds > 0 ? duration(item.seconds) : "\(item.reps) reps"
        return "\(item.sets) × \(work)" + (item.kg > 0 ? " · \(load(item.kg, metric: metric))" : "")
    }
    static func result(_ set: TrainingSet, metric: Bool) -> String {
        var fields = [set.seconds > 0 ? duration(set.seconds) : "\(set.reps) reps"]
        if set.kg > 0 { fields.append(load(set.kg, metric: metric)) }
        if set.meters > 0 {
            let value = set.meters / (metric ? 1000 : 1609.344)
            fields.append(value.formatted(.number.precision(.fractionLength(0...2))) + (metric ? " km" : " mi"))
        }
        fields.append("Effort \(set.effort)/10")
        return fields.joined(separator: " · ")
    }
}
