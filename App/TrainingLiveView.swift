import SwiftUI
import FitnessCore

struct TrainingLiveView: View {
    @EnvironmentObject var store: AppStore
    let workout: TrainingWorkout
    var onClose: (() -> Void)? = nil

    @State private var detailEditor: TrainingPrescription?
    @State private var inspectExercise: TrainingExercise?
    @State private var ending = false
    @State private var discarding = false
    @State private var undoSet: TrainingSet?

    var body: some View {
        let state = store.data.training
        let paused = workout.pausedAt != nil
        let metric = store.data.preferences.metric

        ZStack(alignment: .top) {
            Theme.bg.ignoresSafeArea()

            VStack(spacing: 0) {
                liveHUD(paused: paused)

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {
                        if workout.sets.isEmpty {
                            HStack(spacing: 10) {
                                Image(systemName: "flame")
                                    .foregroundStyle(Theme.mint)
                                Text("Warm up with a few easy minutes of movement and a light rehearsal set before working weight.")
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                            .padding(14)
                            .glassCard(cornerRadius: 16)
                        }

                        ForEach(workout.items) { item in
                            if let exercise = state.exercise(id: item.exerciseID) {
                                LiveExerciseCard(
                                    workout: workout,
                                    item: item,
                                    exercise: exercise,
                                    state: state,
                                    metric: metric,
                                    paused: paused,
                                    onInspect: { inspectExercise = exercise },
                                    onOpenEditor: { detailEditor = item },
                                    onUndoSet: { undoSet = $0 }
                                )
                            }
                        }

                        // Cooldown & Finish Card
                        VStack(alignment: .leading, spacing: 12) {
                            Text("COOL DOWN")
                                .font(.caption2.weight(.semibold))
                                .tracking(0.8)
                                .foregroundStyle(Theme.mint)
                            Text("Ease into gentle movement and let your breathing settle before saving.")
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)

                            Button {
                                ending = true
                            } label: {
                                Label("Finish Workout (\(workout.completedCount) sets)", systemImage: "checkmark.circle.fill")
                                    .font(.headline)
                                    .foregroundStyle(workout.sets.isEmpty ? Theme.textTertiary : Color.black)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .background(Capsule().fill(workout.sets.isEmpty ? Color.white.opacity(0.08) : Theme.mint))
                            }
                            .buttonStyle(.plain)
                            .disabled(workout.sets.isEmpty)

                            Button("Discard workout", role: .destructive) { discarding = true }
                                .font(.footnote.weight(.medium))
                                .frame(maxWidth: .infinity)
                                .padding(.top, 2)
                        }
                        .padding(16)
                        .glassCard(cornerRadius: 20)
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 14)
                    .padding(.bottom, 40)
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sensoryFeedback(.success, trigger: workout.completedCount)
        .sheet(item: $inspectExercise) { exercise in
            NavigationStack {
                TrainingExerciseView(exercise: exercise)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Done") { inspectExercise = nil } }
                    }
            }
            .preferredColorScheme(.dark)
            .tint(Theme.mint)
        }
        .sheet(item: $detailEditor) { item in
            if let e = state.exercise(id: item.exerciseID) {
                NavigationStack {
                    TrainingSetEditor(
                        exercise: e,
                        item: item,
                        metric: metric,
                        expectedCount: workout.sets.filter { $0.exerciseID == e.id }.count
                    )
                }
                .preferredColorScheme(.dark)
                .tint(Theme.mint)
            }
        }
        .confirmationDialog("Finish with \(workout.completedCount) confirmed sets?", isPresented: $ending, titleVisibility: .visible) {
            Button("Save workout") {
                let finished = store.update { data in
                    if data.training.finish() { data.refreshPlan(now: Date()) }
                }
                if finished { onClose?() }
            }
        } message: {
            Text("Only your logged sets will be recorded in history.")
        }
        .confirmationDialog("Discard this workout and its logged sets?", isPresented: $discarding, titleVisibility: .visible) {
            Button("Discard workout", role: .destructive) {
                store.update { $0.training.active = nil }
                onClose?()
            }
        }
        .confirmationDialog(
            "Remove this logged set?",
            isPresented: Binding(get: { undoSet != nil }, set: { if !$0 { undoSet = nil } }),
            titleVisibility: .visible,
            presenting: undoSet
        ) { set in
            Button("Remove set", role: .destructive) {
                store.update { _ = $0.training.removeLoggedSet(set.id) }
            }
        }
    }

    private func liveHUD(paused: Bool) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { time in
            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    if let onClose {
                        Button(action: onClose) {
                            Image(systemName: "chevron.down")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(Theme.textPrimary)
                                .frame(width: 36, height: 36)
                                .background(Circle().fill(Color.white.opacity(0.08)))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Minimize workout")
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(workout.title)
                            .font(.headline)
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)
                        Text(paused ? "Paused · \(workout.completedCount)/\(workout.targetCount) sets" : "\(workout.completedCount) of \(workout.targetCount) sets logged")
                            .font(.caption)
                            .foregroundStyle(paused ? Color.orange : Theme.mint)
                    }

                    Spacer()

                    Text(clock(workout.elapsed(at: time.date)))
                        .font(.title3.weight(.bold).monospacedDigit())
                        .foregroundStyle(Theme.textPrimary)

                    Button {
                        store.update { $0.training.togglePause() }
                    } label: {
                        Image(systemName: paused ? "play.fill" : "pause.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(paused ? Color.black : Theme.mint)
                            .frame(width: 38, height: 38)
                            .background(Circle().fill(paused ? Theme.mint : Theme.mintTint))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(paused ? "Resume workout" : "Pause workout")
                }

                ProgressView(value: Double(workout.completedCount), total: Double(max(1, workout.targetCount)))
                    .tint(Theme.mint)

                if let end = workout.restUntil, end > (workout.pausedAt ?? time.date) {
                    HStack(spacing: 10) {
                        Label("Rest \(clock(end.timeIntervalSince(workout.pausedAt ?? time.date)))", systemImage: "timer")
                            .font(.subheadline.weight(.bold).monospacedDigit())
                            .foregroundStyle(Color.black)
                        Spacer()
                        Button("+15s") {
                            store.update {
                                if let current = $0.training.active?.restUntil {
                                    $0.training.active?.restUntil = current.addingTimeInterval(15)
                                }
                            }
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.black)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.black.opacity(0.14)))
                        .buttonStyle(.plain)

                        Button("Skip") {
                            store.update { $0.training.active?.restUntil = nil }
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.black)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.black.opacity(0.14)))
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.mint))
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(
                Color(red: 0.04, green: 0.062, blue: 0.056)
                    .overlay(alignment: .bottom) { Divider().overlay(Color.white.opacity(0.09)) }
            )
        }
    }

    private func clock(_ seconds: Double) -> String {
        let n = max(0, Int(seconds.rounded(.up)))
        return n >= 3600
            ? String(format: "%d:%02d:%02d", n / 3600, n / 60 % 60, n % 60)
            : String(format: "%d:%02d", n / 60, n % 60)
    }
}

private struct LiveExerciseCard: View {
    @EnvironmentObject var store: AppStore
    let workout: TrainingWorkout
    let item: TrainingPrescription
    let exercise: TrainingExercise
    let state: TrainingState
    let metric: Bool
    let paused: Bool
    let onInspect: () -> Void
    let onOpenEditor: () -> Void
    let onUndoSet: (TrainingSet) -> Void

    @State private var reps: Int
    @State private var weightDisplay: Double
    @State private var durationSeconds: Int
    @State private var effort: Int = 7

    init(
        workout: TrainingWorkout,
        item: TrainingPrescription,
        exercise: TrainingExercise,
        state: TrainingState,
        metric: Bool,
        paused: Bool,
        onInspect: @escaping () -> Void,
        onOpenEditor: @escaping () -> Void,
        onUndoSet: @escaping (TrainingSet) -> Void
    ) {
        self.workout = workout
        self.item = item
        self.exercise = exercise
        self.state = state
        self.metric = metric
        self.paused = paused
        self.onInspect = onInspect
        self.onOpenEditor = onOpenEditor
        self.onUndoSet = onUndoSet
        _reps = State(initialValue: max(1, item.reps))
        let displayKg = metric ? item.kg : ((item.kg / 0.45359237) * 2).rounded() / 2
        _weightDisplay = State(initialValue: displayKg)
        _durationSeconds = State(initialValue: max(10, item.seconds))
    }

    var body: some View {
        let confirmed = workout.sets.filter { $0.exerciseID == exercise.id }
        let prior = state.history.sorted { $0.startedAt > $1.startedAt }.lazy
            .compactMap { $0.sets.last(where: { $0.exerciseID == exercise.id }) }.first
        let swaps = state.substitutions(for: exercise.id).filter { alt in !workout.items.contains { $0.exerciseID == alt.id } }
        let canSkip = confirmed.isEmpty && (workout.items.count > 1 || !workout.sets.isEmpty)

        VStack(alignment: .leading, spacing: 12) {
            // Card header
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(exercise.name)
                        .font(.headline)
                        .foregroundStyle(Theme.textPrimary)
                    Text(item.note)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(2)
                    if let prior {
                        Text("Previous · " + TrainingFormat.result(prior, metric: metric))
                            .font(.caption2)
                            .foregroundStyle(Theme.mint)
                    }
                }
                Spacer()

                Button(action: onInspect) {
                    Image(systemName: "figure.strengthtraining.functional")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.mint)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color.white.opacity(0.06)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Exercise technique and demo")

                Menu {
                    if !swaps.isEmpty && confirmed.isEmpty {
                        Menu("Swap exercise") {
                            ForEach(swaps) { alt in
                                Button(alt.name) {
                                    store.update { _ = $0.training.substituteActive(exercise.id, with: alt.id) }
                                }
                            }
                        }
                    }
                    if item.sets < 20 {
                        Button("Add another set", systemImage: "plus") {
                            store.update { _ = $0.training.addSet(for: exercise.id) }
                        }
                    }
                    Button("Custom set entry…", systemImage: "slider.horizontal.3", action: onOpenEditor)
                    if canSkip {
                        Button("Skip exercise", systemImage: "forward.end", role: .destructive) {
                            store.update { _ = $0.training.skipActiveExercise(exercise.id) }
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color.white.opacity(0.06)))
                }
                .disabled(paused)
            }

            // Confirmed sets
            if !confirmed.isEmpty {
                VStack(spacing: 6) {
                    ForEach(Array(confirmed.enumerated()), id: \.element.id) { idx, set in
                        HStack(spacing: 10) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(Theme.mint)
                            Text("Set \(idx + 1) · \(TrainingFormat.result(set, metric: metric))")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(Theme.textPrimary.opacity(0.92))
                            Spacer()
                            if state.isRecord(set) {
                                Text("PR")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(Color.black)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Theme.mint))
                            }
                            Button {
                                onUndoSet(set)
                            } label: {
                                Image(systemName: "arrow.uturn.backward")
                                    .font(.caption2)
                                    .foregroundStyle(Theme.textTertiary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Undo set \(idx + 1)")
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.mint.opacity(0.09)))
                    }
                }
            }

            // Inline quick-log controls for next planned set
            if confirmed.count < item.sets {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("NEXT · SET \(confirmed.count + 1) OF \(item.sets)")
                            .font(.caption2.weight(.bold))
                            .tracking(0.6)
                            .foregroundStyle(Theme.mint)
                        Spacer()
                        Button("Exact input", action: onOpenEditor)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Theme.textSecondary)
                            .buttonStyle(.plain)
                    }

                    HStack(spacing: 10) {
                        if [.reps, .loadReps].contains(exercise.tracking) {
                            inlineStepper(
                                title: "Reps",
                                valueText: "\(reps)",
                                onMinus: { reps = max(1, reps - 1) },
                                onPlus: { reps = min(200, reps + 1) }
                            )
                        }
                        if exercise.tracking == .loadReps {
                            let step = metric ? 2.5 : 5.0
                            inlineStepper(
                                title: metric ? "Weight (kg)" : "Weight (lb)",
                                valueText: weightDisplay.formatted(.number.precision(.fractionLength(0...1))),
                                onMinus: { weightDisplay = max(0, weightDisplay - step) },
                                onPlus: { weightDisplay = min(metric ? 500 : 1100, weightDisplay + step) }
                            )
                        }
                        if [.time, .distanceTime].contains(exercise.tracking) {
                            inlineStepper(
                                title: "Duration",
                                valueText: TrainingFormat.duration(durationSeconds),
                                onMinus: { durationSeconds = max(10, durationSeconds - 15) },
                                onPlus: { durationSeconds = min(7200, durationSeconds + 15) }
                            )
                        }
                    }

                    // Compact 1-tap RPE strip
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text("Effort (RPE)")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(Theme.textSecondary)
                            Spacer()
                            Text("\(effort) / 10")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(Theme.mint)
                        }
                        HStack(spacing: 4) {
                            ForEach(1...10, id: \.self) { level in
                                Button {
                                    effort = level
                                } label: {
                                    Text("\(level)")
                                        .font(.caption2.weight(.bold).monospacedDigit())
                                        .frame(maxWidth: .infinity, minHeight: 30)
                                        .background(
                                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                .fill(effort == level ? Theme.mint : Color.white.opacity(0.06))
                                        )
                                        .foregroundStyle(effort == level ? Color.black : Theme.textSecondary)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Effort \(level) of 10")
                            }
                        }
                    }

                    Button {
                        logInlineSet(expectedCount: confirmed.count)
                    } label: {
                        Label("Confirm Set \(confirmed.count + 1)", systemImage: "checkmark")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(paused ? Theme.textTertiary : Color.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Capsule().fill(paused ? Color.white.opacity(0.08) : Theme.mint))
                    }
                    .buttonStyle(.plain)
                    .disabled(paused)
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.035)))
            } else if item.sets < 20 {
                Button {
                    store.update { _ = $0.training.addSet(for: exercise.id) }
                } label: {
                    Label("Add another set", systemImage: "plus")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.mint)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(Capsule().fill(Theme.mintTint))
                }
                .buttonStyle(.plain)
                .disabled(paused)
            }
        }
        .padding(16)
        .glassCard(cornerRadius: 20, highlighted: confirmed.count < item.sets)
    }

    private func inlineStepper(title: String, valueText: String, onMinus: @escaping () -> Void, onPlus: @escaping () -> Void) -> some View {
        VStack(spacing: 6) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(Theme.textTertiary)
            HStack(spacing: 8) {
                Button(action: onMinus) {
                    Image(systemName: "minus")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.textPrimary)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)

                Text(valueText)
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(Theme.textPrimary)
                    .frame(minWidth: 40)

                Button(action: onPlus) {
                    Image(systemName: "plus")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.mint)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(Theme.mintTint))
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .padding(.horizontal, 6)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.04)))
    }

    private func logInlineSet(expectedCount: Int) {
        let kgValue = exercise.tracking == .loadReps ? (metric ? weightDisplay : weightDisplay * 0.45359237) : 0
        let repsValue = [.reps, .loadReps].contains(exercise.tracking) ? reps : 0
        let secValue = [.time, .distanceTime].contains(exercise.tracking) ? durationSeconds : 0
        store.update { data in
            _ = data.training.log(
                exerciseID: exercise.id,
                reps: repsValue,
                kg: kgValue,
                seconds: secValue,
                meters: 0,
                effort: effort,
                expectedCount: expectedCount
            )
        }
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
    @State private var effort: Int? = 7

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
        TrainingSet(
            exerciseID: exercise.id,
            reps: reps,
            kg: metric ? weight : weight * 0.45359237,
            seconds: min(1441, max(0, minutes)) * 60 + min(60, max(0, seconds)),
            meters: distance * (metric ? 1000 : 1609.344),
            effort: effort ?? 0
        )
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
                                .background(effort == level ? Theme.mint : Color.white.opacity(0.08),
                                            in: RoundedRectangle(cornerRadius: 8))
                                .foregroundStyle(effort == level ? Color.black : Theme.textPrimary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Effort \(level) of 10")
                        .accessibilityAddTraits(effort == level ? .isSelected : [])
                    }
                }
                .padding(.vertical, 4)
            } header: { Text("Perceived effort") } footer: {
                Text("1 is very easy, 5 is moderate and 10 is your maximum effort.")
            }
        }
        .darkListStyle()
        .navigationTitle("Confirm set \(expectedCount + 1)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Log set") {
                    let set = result
                    var accepted = false
                    let saved = store.update { data in
                        accepted = data.training.log(
                            exerciseID: set.exerciseID,
                            reps: set.reps,
                            kg: set.kg,
                            seconds: set.seconds,
                            meters: set.meters,
                            effort: set.effort,
                            expectedCount: expectedCount
                        )
                    }
                    if accepted && saved { dismiss() }
                }
                .disabled(!(0...59).contains(seconds) || !(0...1440).contains(minutes) || !store.data.training.valid(result, for: exercise.tracking))
            }
        }
    }
}
