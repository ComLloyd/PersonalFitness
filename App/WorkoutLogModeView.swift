import SwiftUI
import FitnessCore

/// Hevy / Strong-style full workout logger view embedded as the "Log" tab of TrainingLiveView.
/// Lets athletes see every exercise, edit weight/reps inline, check off sets in any order,
/// add extra sets, add new exercises mid-workout, and finish cleanly.
struct WorkoutLogModeView: View {
    @EnvironmentObject var store: AppStore
    let workout: TrainingWorkout
    let metric: Bool
    let onSetLogged: (String) -> Void
    let onFinish: () -> Void

    @State private var showingAddExercise = false
    @State private var showingPlateCalc = false
    @State private var plateCalcWeight: Double = 60
    @State private var draftReps: [String: Int] = [:]
    @State private var draftWeight: [String: Double] = [:]

    private var unit: String { metric ? "kg" : "lb" }

    var body: some View {
        let state = store.data.training
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                ForEach(workout.items) { item in
                    if let exercise = state.exercise(id: item.exerciseID) {
                        exerciseBlock(item: item, exercise: exercise, state: state)
                    }
                }

                // Add Exercise mid-workout
                Button { showingAddExercise = true } label: {
                    Label("Add Exercise", systemImage: "plus.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.mint)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .glassCard(cornerRadius: 16, highlighted: true)
                }
                .buttonStyle(.plain)

                if !workout.sets.isEmpty {
                    Button(action: onFinish) {
                        Text("Finish Workout (\(workout.completedCount) sets)")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(Color.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(Capsule().fill(Theme.mint))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 32)
        }
        .sheet(isPresented: $showingAddExercise) {
            MidWorkoutExercisePicker { chosen in
                store.update { data in
                    guard var active = data.training.active else { return }
                    guard !active.items.contains(where: { $0.exerciseID == chosen.id }) else { return }
                    let rx = TrainingPrescription(
                        exerciseID: chosen.id,
                        sets: 3,
                        reps: chosen.tracking == .time ? 0 : 10,
                        kg: 0,
                        seconds: chosen.tracking == .time ? 30 : 0,
                        rest: 60,
                        note: ""
                    )
                    active.items.append(rx)
                    data.training.active = active
                }
                showingAddExercise = false
            }
            .preferredColorScheme(.dark)
            .tint(Theme.mint)
        }
        .sheet(isPresented: $showingPlateCalc) {
            PlateCalculatorSheet(metric: metric, targetWeight: max(metric ? 20 : 45, plateCalcWeight))
                .preferredColorScheme(.dark)
                .tint(Theme.mint)
        }
    }

    private func exerciseBlock(item: TrainingPrescription, exercise: TrainingExercise, state: TrainingState) -> some View {
        let loggedSets = workout.sets.filter { $0.exerciseID == item.exerciseID }
        let prevSet = state.history.reversed().flatMap(\.sets).first(where: { $0.exerciseID == item.exerciseID })
        let totalRows = max(item.sets, loggedSets.count)

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                ExercisePictogram(exercise: exercise, size: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(exercise.name)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(Theme.textPrimary)
                    if let prev = prevSet {
                        Text("Last: \(TrainingFormat.result(prev, metric: metric))")
                            .font(.caption2)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                Spacer()
                Button {
                    store.update { data in
                        if let i = data.training.active?.items.firstIndex(where: { $0.exerciseID == item.exerciseID }) {
                            data.training.active?.items[i].sets += 1
                        }
                    }
                } label: {
                    Text("+ Set")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.mint)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Theme.mintTint))
                }
                .buttonStyle(.plain)
            }

            // Column Headers
            HStack(spacing: 8) {
                Text("SET").frame(width: 30, alignment: .leading)
                if exercise.tracking == .loadReps {
                    Text(unit.uppercased()).frame(maxWidth: .infinity)
                }
                Text(exercise.tracking == .time ? "SEC" : "REPS").frame(maxWidth: .infinity)
                Text("DONE").frame(width: 44, alignment: .trailing)
            }
            .font(.system(size: 10, weight: .bold))
            .tracking(0.8)
            .foregroundStyle(Theme.textTertiary)
            .padding(.horizontal, 4)

            ForEach(0..<totalRows, id: \.self) { idx in
                let isDone = idx < loggedSets.count
                let key = "\(item.exerciseID)-\(idx)"
                let defaultWeight = metric ? item.kg : (item.kg / 0.45359237).rounded()
                let shownWeight = isDone
                    ? (metric ? loggedSets[idx].kg : (loggedSets[idx].kg / 0.45359237).rounded())
                    : (draftWeight[key] ?? defaultWeight)
                let shownReps = isDone
                    ? (exercise.tracking == .time ? loggedSets[idx].seconds : loggedSets[idx].reps)
                    : (draftReps[key] ?? (exercise.tracking == .time ? max(15, item.seconds) : max(1, item.reps)))

                HStack(spacing: 8) {
                    Text("\(idx + 1)")
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(isDone ? Theme.mint : Theme.textSecondary)
                        .frame(width: 30, alignment: .leading)

                    if exercise.tracking == .loadReps {
                        HStack(spacing: 4) {
                            let step = metric ? 2.5 : 5.0
                            if !isDone {
                                Button {
                                    draftWeight[key] = max(0, shownWeight - step)
                                } label: {
                                    Image(systemName: "minus").font(.caption2.weight(.bold)).foregroundStyle(Theme.textSecondary)
                                        .frame(width: 24, height: 24).background(Circle().fill(Color.white.opacity(0.06)))
                                }
                                .buttonStyle(.plain)
                            }
                            Button {
                                plateCalcWeight = shownWeight
                                showingPlateCalc = true
                            } label: {
                                Text(shownWeight.formatted(.number.precision(.fractionLength(0...1))))
                                    .font(.subheadline.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(Theme.textPrimary)
                                    .frame(minWidth: 36)
                            }
                            .buttonStyle(.plain)
                            if !isDone {
                                Button {
                                    draftWeight[key] = shownWeight + step
                                } label: {
                                    Image(systemName: "plus").font(.caption2.weight(.bold)).foregroundStyle(Theme.mint)
                                        .frame(width: 24, height: 24).background(Circle().fill(Theme.mintTint))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }

                    HStack(spacing: 4) {
                        if !isDone {
                            Button {
                                draftReps[key] = max(1, shownReps - (exercise.tracking == .time ? 5 : 1))
                            } label: {
                                Image(systemName: "minus").font(.caption2.weight(.bold)).foregroundStyle(Theme.textSecondary)
                                    .frame(width: 24, height: 24).background(Circle().fill(Color.white.opacity(0.06)))
                            }
                            .buttonStyle(.plain)
                        }
                        Text("\(shownReps)")
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(Theme.textPrimary)
                            .frame(minWidth: 30)
                        if !isDone {
                            Button {
                                draftReps[key] = shownReps + (exercise.tracking == .time ? 5 : 1)
                            } label: {
                                Image(systemName: "plus").font(.caption2.weight(.bold)).foregroundStyle(Theme.mint)
                                    .frame(width: 24, height: 24).background(Circle().fill(Theme.mintTint))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .frame(maxWidth: .infinity)

                    Button {
                        guard !isDone else { return }
                        let kg = exercise.tracking == .loadReps ? (metric ? shownWeight : shownWeight * 0.45359237) : 0
                        let repsVal = exercise.tracking == .time ? 0 : shownReps
                        let secVal = exercise.tracking == .time ? shownReps : 0
                        store.update { data in
                            _ = data.training.confirmSet(
                                exerciseID: item.exerciseID,
                                reps: repsVal,
                                kg: kg,
                                seconds: secVal,
                                meters: 0,
                                effort: 7
                            )
                        }
                        onSetLogged(item.exerciseID)
                    } label: {
                        Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(isDone ? Theme.mint : Theme.textTertiary)
                    }
                    .buttonStyle(.plain)
                    .frame(width: 44, alignment: .trailing)
                }
                .padding(.vertical, 6)
                .padding(.horizontal, 6)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(isDone ? Theme.mint.opacity(0.08) : Color.white.opacity(0.025))
                )
            }
        }
        .padding(14)
        .glassCard(cornerRadius: 18)
    }
}

private struct MidWorkoutExercisePicker: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let onSelect: (TrainingExercise) -> Void
    @State private var search = ""

    var body: some View {
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let pool: [TrainingExercise] = {
            if q.isEmpty {
                return TrainingLibrary.coreExercises
            }
            let coreMatches = TrainingLibrary.coreExercises.filter { $0.name.localizedCaseInsensitiveContains(q) }
            let extraMatches = ExerciseEncyclopedia.expandedExercises.filter { $0.name.localizedCaseInsensitiveContains(q) }.prefix(60)
            return coreMatches + extraMatches
        }()

        NavigationStack {
            List(pool) { ex in
                Button {
                    onSelect(ex)
                } label: {
                    HStack(spacing: 12) {
                        ExercisePictogram(exercise: ex, size: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(ex.name)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.textPrimary)
                            Text(ex.primaryMuscles.map { TrainingFormat.muscle($0) }.sorted().joined(separator: " · "))
                                .font(.caption2)
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
            }
            .darkListStyle()
            .searchable(text: $search, prompt: "Search 2,100+ exercises")
            .navigationTitle("Add Exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
    }
}
