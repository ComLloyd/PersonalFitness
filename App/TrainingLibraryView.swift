import SwiftUI
import FitnessCore

struct TrainingLibraryView: View {
    @EnvironmentObject var store: AppStore
    @State private var query = ""
    @State private var eligibleOnly = false
    @State private var add = false
    var body: some View {
        let state = store.data.training
        let matches = state.exercises.filter { e in
            (!eligibleOnly || state.eligible(e)) && (query.isEmpty || ([e.name] + e.aliases + [e.movement.rawValue])
                .contains(where: { $0.localizedCaseInsensitiveContains(query) }))
        }.sorted { $0.name < $1.name }
        List {
            Toggle("Available in my plan", isOn: $eligibleOnly)
            ForEach(matches) { e in
                NavigationLink {
                    TrainingExerciseView(exercise: e)
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(e.name)
                        Text("\(e.movement.rawValue) · \(e.difficulty.rawValue)").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            if matches.isEmpty { ContentUnavailableView.search(text: query) }
        }
        .navigationTitle("Exercise library")
        .searchable(text: $query, prompt: "Name, alternative or movement")
        .toolbar { Button { add = true } label: { Label("Create exercise", systemImage: "plus") } }
        .sheet(isPresented: $add) { NavigationStack { TrainingCustomView() } }
    }
}

struct TrainingExerciseView: View {
    @EnvironmentObject var store: AppStore
    let exercise: TrainingExercise

    var body: some View {
        let state = store.data.training
        let history = state.history.sorted { $0.startedAt > $1.startedAt }
            .filter { $0.sets.contains(where: { $0.exerciseID == exercise.id }) }
        List {
            Section {
                if TrainingDemo.supported.contains(exercise.id) { TrainingDemo(exerciseID: exercise.id) }
                Text(exercise.instructions)
                Label(exercise.mistake, systemImage: "eye").font(.callout).foregroundStyle(.secondary)
            } header: { Text("Technique") }
            Section("Exercise details") {
                if !exercise.aliases.isEmpty { LabeledContent("Also called", value: exercise.aliases.joined(separator: ", ")) }
                LabeledContent("Movement", value: exercise.movement.rawValue)
                LabeledContent("Experience", value: exercise.difficulty.rawValue)
                LabeledContent("Equipment", value: exercise.equipment.isEmpty ? "Bodyweight" : exercise.equipment.map(\.rawValue).sorted().joined(separator: ", "))
                LabeledContent("Tracking", value: exercise.tracking.rawValue)
            }
            Section {
                ForEach(exercise.muscles.keys.sorted(), id: \.self) { key in
                    LabeledContent(TrainingFormat.muscle(key)) {
                        Text((exercise.primaryMuscles.contains(key) ? "Direct · " : "Indirect · ") +
                             (exercise.muscles[key] ?? 0).formatted(.percent.precision(.fractionLength(0))))
                    }
                }
            } header: { Text("Muscle contributions") } footer: { Text("Weights distribute training volume for estimates.") }
            Section("Plan preference") {
                Picker("Include exercise", selection: Binding(get: {
                    state.profile.excluded.contains(exercise.id) ? 2 : state.profile.preferred.contains(exercise.id) ? 1 : 0
                }, set: { value in
                    store.update { data in
                        data.training.profile.preferred.remove(exercise.id)
                        data.training.profile.excluded.remove(exercise.id)
                        if value == 1 { data.training.profile.preferred.insert(exercise.id) }
                        if value == 2 { data.training.profile.excluded.insert(exercise.id) }
                        data.refreshPlan(now: Date())
                    }
                })) {
                    Text("Standard").tag(0)
                    Text("Prefer").tag(1)
                    Text("Avoid").tag(2)
                }
            }
            let alternatives = state.substitutions(for: exercise.id)
            if !alternatives.isEmpty {
                Section("Available alternatives") { ForEach(alternatives) { e in Text(e.name) } }
            }
            if !history.isEmpty {
                Section("Performance history") {
                    ForEach(history) { session in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(session.startedAt, format: .dateTime.month().day().year()).font(.headline)
                            ForEach(session.sets.filter { $0.exerciseID == exercise.id }) { set in
                                Text(TrainingFormat.result(set, metric: store.data.preferences.metric)).font(.subheadline)
                            }
                        }
                    }
                }
            }
        }.navigationTitle(exercise.name)
    }
}

