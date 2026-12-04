import SwiftUI
import FitnessCore

struct TrainingLiveView: View {
    @EnvironmentObject var store: AppStore
    let workout: TrainingWorkout
    @State private var editor: TrainingPrescription?
    @State private var ending = false
    @State private var discarding = false
    @State private var undoSet: TrainingSet?
    var body: some View {
        let state = store.data.training
        let paused = workout.pausedAt != nil
        List {
            Section {
                TimelineView(.periodic(from: .now, by: 1)) { time in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(paused ? "Paused" : "In progress").font(.headline)
                            Spacer()
                            Text(clock(workout.elapsed(at: time.date))).font(.title2.monospacedDigit().weight(.medium))
                        }
                        ProgressView(value: Double(workout.completedCount), total: Double(max(1, workout.targetCount)))
                        Text("\(workout.completedCount) of \(workout.targetCount) sets logged").font(.subheadline).foregroundStyle(.secondary)
                        if let end = workout.restUntil, end > (workout.pausedAt ?? time.date) {
                            HStack {
                                Label("Rest \(clock(end.timeIntervalSince(workout.pausedAt ?? time.date)))", systemImage: "timer")
                                Spacer()
                                Button("Skip rest") { store.update { $0.training.active?.restUntil = nil } }
                                    .buttonStyle(.borderless)
                            }
                        }
                    }.padding(.vertical, 4)
                }
                Button(paused ? "Resume workout" : "Pause workout", systemImage: paused ? "play" : "pause") {
                    store.update { $0.training.togglePause() }
                }
            }
            if workout.sets.isEmpty {
                Section("Warm up") {
                    Text("Begin with a few easy minutes of movement you find comfortable. Rehearse the first exercise with a light load.")
                }
            }
            ForEach(workout.items) { item in
                if let e = state.exercise(id: item.exerciseID) {
                    Section {
                        NavigationLink { TrainingExerciseView(exercise: e) } label: {
                            Label("Technique and history", systemImage: "figure.strengthtraining.functional")
                        }.font(.subheadline)
                        Text(item.note).font(.callout).foregroundStyle(.secondary)
                        let prior = state.history.sorted { $0.startedAt > $1.startedAt }.lazy
                            .compactMap { $0.sets.last(where: { $0.exerciseID == e.id }) }.first
                        if let prior {
                            Text("Previous · " + TrainingFormat.result(prior, metric: store.data.preferences.metric)).font(.caption).foregroundStyle(.secondary)
                        }
                        let confirmed = workout.sets.filter { $0.exerciseID == e.id }
                        ForEach(confirmed) { set in
                            HStack {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor)
                                VStack(alignment: .leading) {
                                    Text(TrainingFormat.result(set, metric: store.data.preferences.metric)).font(.subheadline)
                                    if state.isRecord(set) { Label("Personal record", systemImage: "medal").font(.caption) }
                                }
                            }
                            .accessibilityElement(children: .combine)
                            .swipeActions { Button("Undo", role: .destructive) { undoSet = set } }
                        }
                        if confirmed.count < item.sets {
                            Button {
                                editor = item
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Label("Log set \(confirmed.count + 1)", systemImage: "circle")
                                    let work = item.seconds > 0 ? TrainingFormat.duration(item.seconds) : "\(item.reps) reps"
                                    Text("Planned · \(work)" + (item.kg > 0 ? " · " + TrainingFormat.load(item.kg, metric: store.data.preferences.metric) : ""))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }.disabled(paused)
                        } else if item.sets < 20 {
                            Button("Add another set", systemImage: "plus") {
                                store.update { _ = $0.training.addSet(for: e.id) }
                            }.disabled(paused)
                        }
                        let swaps = state.substitutions(for: e.id).filter { alt in !workout.items.contains { $0.exerciseID == alt.id } }
                        if confirmed.isEmpty && !swaps.isEmpty {
                            Menu("Swap exercise") {
                                ForEach(swaps) { alt in
                                    Button(alt.name) { store.update { _ = $0.training.substituteActive(e.id, with: alt.id) } }
                                }
                            }.disabled(paused)
                        }
                    } header: { Text(e.name) }
                }
            }
            Section {
                Text("Finish with comfortable movement and let your breathing settle.").foregroundStyle(.secondary)
                Button("Finish workout", systemImage: "checkmark.circle") { ending = true }.disabled(workout.sets.isEmpty)
                Button("Discard workout", role: .destructive) { discarding = true }
            } header: { Text("Cool down") }
        }
        .navigationTitle(workout.title)
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.success, trigger: workout.completedCount)
        .sheet(item: $editor) { item in
            if let e = state.exercise(id: item.exerciseID) {
                NavigationStack {
                    TrainingSetEditor(exercise: e, item: item, metric: store.data.preferences.metric,
                                      expectedCount: workout.sets.filter { $0.exerciseID == e.id }.count)
                }
            }
        }
        .confirmationDialog("Finish with \(workout.completedCount) confirmed sets?", isPresented: $ending, titleVisibility: .visible) {
            Button("Save workout") { store.update { data in if data.training.finish() { data.refreshPlan(now: Date()) } } }
        } message: { Text("Only your logged sets will be included in history.") }
        .confirmationDialog("Discard this workout and its logged sets?", isPresented: $discarding, titleVisibility: .visible) {
            Button("Discard workout", role: .destructive) { store.update { $0.training.active = nil } }
        }
        .confirmationDialog("Remove this logged set?", isPresented: Binding(get: { undoSet != nil }, set: { if !$0 { undoSet = nil } }),
                            titleVisibility: .visible, presenting: undoSet) { set in
            Button("Remove set", role: .destructive) { store.update { _ = $0.training.removeLoggedSet(set.id) } }
        }
    }

    private func clock(_ seconds: Double) -> String {
        let n = max(0, Int(seconds.rounded(.up)))
        return n >= 3600 ? String(format: "%d:%02d:%02d", n / 3600, n / 60 % 60, n % 60)
                         : String(format: "%d:%02d", n / 60, n % 60)
    }
}

private struct TrainingSetEditor: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    let exercise: TrainingExercise
    let item: TrainingPrescription
    let metric: Bool
    let expectedCount: Int
    @State private var reps: Int
    @State private var weight: Double
    @State private var minutes: Int
    @State private var seconds: Int
    @State private var distance = 0.0
    @State private var effort: Int?
    init(exercise: TrainingExercise, item: TrainingPrescription, metric: Bool, expectedCount: Int) {
        self.exercise = exercise
        self.item = item
        self.metric = metric
        self.expectedCount = expectedCount
        _reps = State(initialValue: item.reps)
        let initialWeight = metric ? item.kg : ((item.kg / 0.45359237) * 2).rounded() / 2
        _weight = State(initialValue: initialWeight)
        _minutes = State(initialValue: item.seconds / 60)
        _seconds = State(initialValue: item.seconds % 60)
    }

    private var result: TrainingSet {
        TrainingSet(exerciseID: exercise.id, reps: reps, kg: metric ? weight : weight * 0.45359237,
                    seconds: min(1441, max(0, minutes)) * 60 + min(60, max(0, seconds)),
                    meters: distance * (metric ? 1000 : 1609.344), effort: effort ?? 0)
    }

    var body: some View {
        Form {
            Section(exercise.name) {
                if [.reps, .loadReps].contains(exercise.tracking) {
                    LabeledContent("Repetitions") { TextField("Reps", value: $reps, format: .number).keyboardType(.numberPad) }
                }
                if exercise.tracking == .loadReps {
                    LabeledContent(metric ? "Weight (kg)" : "Weight (lb)") {
                        TextField("Weight", value: $weight, format: .number.precision(.fractionLength(0...2))).keyboardType(.decimalPad)
                    }
                }
                if [.time, .distanceTime].contains(exercise.tracking) {
                    LabeledContent("Minutes") { TextField("Minutes", value: $minutes, format: .number).keyboardType(.numberPad) }
                    LabeledContent("Seconds") { TextField("Seconds", value: $seconds, format: .number).keyboardType(.numberPad) }
                }
                if exercise.tracking == .distanceTime {
                    LabeledContent(metric ? "Distance (km)" : "Distance (mi)") {
                        TextField("Optional", value: $distance, format: .number.precision(.fractionLength(0...3))).keyboardType(.decimalPad)
                    }
                }
            }.multilineTextAlignment(.trailing)
            Section {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                    ForEach(1...10, id: \.self) { level in
                        Button {
                            effort = level
                        } label: {
                            Text("\(level)")
                                .font(.headline.monospacedDigit())
                                .frame(maxWidth: .infinity, minHeight: 38)
                                .background(effort == level ? Color.accentColor : Color.secondary.opacity(0.14),
                                            in: RoundedRectangle(cornerRadius: 8))
                                .foregroundStyle(effort == level ? Color.white : Color.primary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Effort \(level) of 10")
                        .accessibilityAddTraits(effort == level ? .isSelected : [])
                    }
                }
                .padding(.vertical, 4)
            } header: { Text("Perceived effort") } footer: {
                Text(effort == nil ? "Tap a rating from 1 (very easy) to 10 (maximum effort) to confirm this set."
                                   : "Rated \(effort ?? 0) of 10 · 1 is very easy, 5 is moderate, 10 is maximum effort.")
            }
        }
        .navigationTitle("Confirm set \(expectedCount + 1)")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Log set") {
                    let set = result
                    var accepted = false
                    let saved = store.update { data in
                        accepted = data.training.log(exerciseID: set.exerciseID, reps: set.reps, kg: set.kg,
                                      seconds: set.seconds, meters: set.meters, effort: set.effort, expectedCount: expectedCount)
                    }
                    if accepted && saved { dismiss() }
                }.disabled(!(0...59).contains(seconds) || !(0...1440).contains(minutes) || !store.data.training.valid(result, for: exercise.tracking))
            }
        }
    }
}
