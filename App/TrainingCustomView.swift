import SwiftUI
import FitnessCore

struct TrainingCustomView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    @State private var name = ""
    @State private var alias = ""
    @State private var movement = TrainingMovement.squat
    @State private var tracking = TrainingTracking.reps
    @State private var difficulty = TrainingExperience.beginner
    @State private var primary = "quadriceps"
    @State private var secondary = Set<String>()
    @State private var required = Set<TrainingGear>()
    @State private var instructions = ""
    @State private var cue = ""
    var body: some View {
        Form {
            Section("Exercise") {
                TextField("Name", text: $name)
                TextField("Alternative names, comma separated", text: $alias)
                Picker("Movement", selection: $movement) {
                    ForEach(TrainingMovement.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                Picker("Track", selection: $tracking) {
                    ForEach(TrainingTracking.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                Picker("Experience", selection: $difficulty) {
                    ForEach(TrainingExperience.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
            }
            Section("Muscles") {
                Picker("Primary muscle", selection: $primary) {
                    ForEach(TrainingLibrary.muscleIDs.sorted(), id: \.self) { Text(TrainingFormat.muscle($0)).tag($0) }
                }
                NavigationLink("Secondary muscles") {
                    List(TrainingLibrary.muscleIDs.sorted().filter { $0 != primary }, id: \.self) { key in
                        Toggle(TrainingFormat.muscle(key), isOn: member($secondary, key))
                    }.navigationTitle("Secondary muscles")
                }
            }
            Section("Equipment") {
                NavigationLink(required.isEmpty ? "Bodyweight" : required.map(\.rawValue).sorted().joined(separator: ", ")) {
                    List(TrainingGear.allCases, id: \.self) { gear in
                        Toggle(gear.rawValue, isOn: member($required, gear))
                    }.navigationTitle("Required equipment")
                }
            }
            Section("Technique") {
                TextField("Movement instructions", text: $instructions, axis: .vertical)
                TextField("Common mistake or form cue", text: $cue, axis: .vertical)
            }
        }
        .darkListStyle()
        .navigationTitle("Create exercise")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save", action: save).disabled([name, instructions, cue].contains { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
            }
        }
    }

    private func member<T: Hashable>(_ set: Binding<Set<T>>, _ item: T) -> Binding<Bool> {
        Binding(get: { set.wrappedValue.contains(item) }, set: { on in
            if on { set.wrappedValue.insert(item) } else { set.wrappedValue.remove(item) }
        })
    }

    private func save() {
        let indirect = secondary.subtracting([primary])
        var muscles = [primary: indirect.isEmpty ? 1.0 : 0.7]
        for key in indirect { muscles[key] = 0.3 / Double(indirect.count) }
        let exercise = TrainingExercise(id: "custom-" + UUID().uuidString, name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            aliases: alias.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }, movement: movement,
            equipment: required, primaryMuscles: [primary], muscles: muscles, difficulty: difficulty, instructions: instructions,
            mistake: cue, tracking: tracking)
        var accepted = false
        let saved = store.update { data in
            accepted = data.training.addCustom(exercise)
            if accepted { data.refreshPlan(now: Date()) }
        }
        if saved && accepted { dismiss() }
    }
}
