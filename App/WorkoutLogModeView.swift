import SwiftUI
import Combine
import FitnessCore
#if canImport(UIKit)
import UIKit
#endif

/// Hevy / Strong-style full workout logger view embedded as the "Log" tab of TrainingLiveView.
/// Supports direct numeric weight/rep entry, 1-tap check & undo, live floating rest timer,
/// live volume & PR badges, in-workout exercise demos, exercise swapping, and adding sets/exercises.
struct WorkoutLogModeView: View {
    @EnvironmentObject var store: AppStore
    let workout: TrainingWorkout
    let metric: Bool
    let onSetLogged: (String) -> Void
    let onFinish: () -> Void

    @State private var showingAddExercise = false
    @State private var showingPlateCalc = false
    @State private var plateCalcWeight: Double = 60
    @State private var demoExercise: TrainingExercise? = nil
    @State private var editingField: ActiveNumericEdit? = nil

    @State private var draftReps: [String: Int] = [:]
    @State private var draftWeight: [String: Double] = [:]

    // Floating rest timer state
    @State private var restRemaining: Int = 0
    @State private var restTotal: Int = 0
    @State private var restRunning: Bool = false
    @State private var restLabel: String = ""

    private let restTicker = Timer.publish(every: 1.0, on: .main, in: .common).autoconnect()
    private var unit: String { metric ? "kg" : "lb" }

    private struct ActiveNumericEdit: Identifiable {
        let id = UUID()
        let key: String
        let title: String
        let isWeight: Bool
        let isTimed: Bool
        let initialValue: Double
    }

    var body: some View {
        let state = store.data.training
        ZStack(alignment: .bottom) {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    // Live Session Metrics Strip
                    liveMetricsStrip(state: state)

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
                .padding(.bottom, restRunning ? 108 : 32)
            }

            if restRunning && restRemaining > 0 {
                floatingRestBar
                    .padding(.horizontal, 16)
                    .padding(.bottom, 10)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: restRunning)
        .onReceive(restTicker) { _ in
            guard restRunning else { return }
            if restRemaining > 1 {
                restRemaining -= 1
                if restRemaining <= 3 {
                    AppSoundEngine.shared.play(.countdown, prefs: store.data.preferences.audioCoach)
                }
            } else {
                restRemaining = 0
                restRunning = false
                AppSoundEngine.shared.play(.begin, prefs: store.data.preferences.audioCoach)
                fireSuccessHaptic()
            }
        }
        .sheet(isPresented: $showingAddExercise) {
            MidWorkoutExercisePicker { chosen in
                store.update { data in
                    guard var active = data.training.active else { return }
                    guard !active.items.contains(where: { $0.exerciseID == chosen.id }) else { return }
                    let rx = data.training.prescription(
                        for: chosen,
                        goal: .muscle,
                        easy: false,
                        minutes: data.training.profile.maxMinutes,
                        now: Date()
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
        .sheet(item: $demoExercise) { ex in
            QuickExerciseDemoSheet(exercise: ex)
                .preferredColorScheme(.dark)
                .tint(Theme.mint)
        }
        .sheet(item: $editingField) { field in
            QuickNumericKeypadSheet(
                title: field.title,
                unit: field.isWeight ? unit : (field.isTimed ? "sec" : "reps"),
                isWeight: field.isWeight,
                metric: metric,
                initialValue: field.initialValue,
                onSave: { newValue in
                    if field.isWeight {
                        draftWeight[field.key] = max(0, newValue)
                    } else {
                        draftReps[field.key] = max(1, Int(newValue.rounded()))
                    }
                    editingField = nil
                },
                onOpenPlates: field.isWeight ? { val in
                    editingField = nil
                    plateCalcWeight = val
                    showingPlateCalc = true
                } : nil
            )
            .presentationDetents([.height(340)])
            .preferredColorScheme(.dark)
            .tint(Theme.mint)
        }
    }

    // MARK: - Live Metrics Strip

    private func liveMetricsStrip(state: TrainingState) -> some View {
        let volDisplay: String = {
            let kg = workout.totalVolumeKg
            guard kg > 0 else { return "—" }
            let val = metric ? kg : kg / 0.45359237
            return "\(Int(val.rounded()).formatted()) \(unit)"
        }()
        let completedExercises = workout.items.filter { item in
            workout.sets.filter { $0.exerciseID == item.exerciseID }.count >= item.sets
        }.count

        return HStack(spacing: 10) {
            metricPill(label: "VOLUME", value: volDisplay)
            metricPill(label: "SETS", value: "\(workout.completedCount)/\(workout.targetCount)")
            metricPill(label: "DONE", value: "\(completedExercises)/\(workout.items.count)")
        }
    }

    private func metricPill(label: String, value: String) -> some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.system(size: 9.5, weight: .bold))
                .tracking(0.8)
                .foregroundStyle(Theme.textTertiary)
            Text(value)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 9)
        .glassCard(cornerRadius: 14)
    }

    // MARK: - Exercise Block

    private func exerciseBlock(item: TrainingPrescription, exercise: TrainingExercise, state: TrainingState) -> some View {
        let loggedSets = workout.sets.filter { $0.exerciseID == item.exerciseID }
        let prevSets = state.history.reversed().first(where: { $0.sets.contains(where: { $0.exerciseID == item.exerciseID }) })?
            .sets.filter { $0.exerciseID == item.exerciseID } ?? []
        let totalRows = max(item.sets, loggedSets.count)
        let swaps = state.substitutions(for: item.exerciseID).filter { alt in
            !workout.items.contains(where: { $0.exerciseID == alt.id })
        }

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    demoExercise = exercise
                } label: {
                    HStack(spacing: 10) {
                        ExercisePictogram(exercise: exercise, size: 32)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(exercise.name)
                                    .font(.headline.weight(.bold))
                                    .foregroundStyle(Theme.textPrimary)
                                    .lineLimit(1)
                                Image(systemName: "play.circle")
                                    .font(.caption)
                                    .foregroundStyle(Theme.mint.opacity(0.85))
                            }
                            if let prev = prevSets.first {
                                Text("Last: \(TrainingFormat.result(prev, metric: metric)) · Rest \(item.rest)s")
                                    .font(.caption2)
                                    .foregroundStyle(Theme.textSecondary)
                            } else {
                                Text("Rest \(item.rest)s · Tap for demo & cues")
                                    .font(.caption2)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                        }
                    }
                }
                .buttonStyle(.plain)

                Spacer(minLength: 4)

                Menu {
                    Button("View Demo & Form Cues", systemImage: "figure.strengthtraining.traditional") {
                        demoExercise = exercise
                    }
                    if exercise.tracking == .loadReps {
                        Button("Barbell Plate Calculator", systemImage: "circle.grid.cross") {
                            plateCalcWeight = metric ? item.kg : (item.kg / 0.45359237).rounded()
                            showingPlateCalc = true
                        }
                    }
                    Button("Start \(max(30, item.rest))s Rest Timer", systemImage: "timer") {
                        startRestTimer(seconds: max(30, item.rest), label: exercise.name)
                    }
                    if !swaps.isEmpty && loggedSets.isEmpty {
                        Menu("Swap Exercise") {
                            ForEach(swaps.prefix(8)) { alt in
                                Button(alt.name) {
                                    store.update { _ = $0.training.substituteActive(item.exerciseID, with: alt.id) }
                                }
                            }
                        }
                    }
                    if loggedSets.isEmpty && workout.items.count > 1 {
                        Button("Remove Exercise", systemImage: "trash", role: .destructive) {
                            store.update { _ = $0.training.skipActiveExercise(item.exerciseID) }
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Color.white.opacity(0.06)))
                }
            }

            // Column Headers
            HStack(spacing: 8) {
                Text("SET").frame(width: 28, alignment: .leading)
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
                setRow(
                    idx: idx,
                    item: item,
                    exercise: exercise,
                    loggedSets: loggedSets,
                    prevSet: prevSets.indices.contains(idx) ? prevSets[idx] : prevSets.last,
                    state: state
                )
            }

            Button {
                store.update { data in
                    if let i = data.training.active?.items.firstIndex(where: { $0.exerciseID == item.exerciseID }) {
                        data.training.active?.items[i].sets += 1
                    }
                }
                fireLightHaptic()
            } label: {
                Label("Add Set", systemImage: "plus")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.mint)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.mintTint.opacity(0.75)))
            }
            .buttonStyle(.plain)
            .padding(.top, 2)
        }
        .padding(14)
        .glassCard(cornerRadius: 18)
    }

    private func setRow(
        idx: Int,
        item: TrainingPrescription,
        exercise: TrainingExercise,
        loggedSets: [TrainingSet],
        prevSet: TrainingSet?,
        state: TrainingState
    ) -> some View {
        let isDone = idx < loggedSets.count
        let loggedSet = isDone ? loggedSets[idx] : nil
        let isPR = loggedSet.map { state.isRecord($0) } ?? false
        let key = "\(item.exerciseID)-\(idx)"

        let baseKg = loggedSets.last?.kg ?? (item.kg > 0 ? item.kg : (prevSet?.kg ?? 0))
        let defaultWeight = metric ? baseKg : ((baseKg / 0.45359237) / 2.5).rounded() * 2.5
        let shownWeight = loggedSet.map { metric ? $0.kg : (($0.kg / 0.45359237) * 2).rounded() / 2 }
            ?? (draftWeight[key] ?? defaultWeight)

        let baseReps = loggedSets.last?.reps ?? (item.reps > 0 ? item.reps : (prevSet?.reps ?? 10))
        let baseSec = loggedSets.last?.seconds ?? (item.seconds > 0 ? item.seconds : (prevSet?.seconds ?? 30))
        let shownReps = loggedSet.map { exercise.tracking == .time ? $0.seconds : $0.reps }
            ?? (draftReps[key] ?? (exercise.tracking == .time ? max(10, baseSec) : max(1, baseReps)))

        return HStack(spacing: 8) {
            HStack(spacing: 3) {
                Text("\(idx + 1)")
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(isDone ? Theme.mint : Theme.textSecondary)
                if isPR {
                    Text("PR")
                        .font(.system(size: 8.5, weight: .black))
                        .foregroundStyle(Color.black)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(Theme.mint))
                }
            }
            .frame(width: isPR ? 44 : 28, alignment: .leading)

            if exercise.tracking == .loadReps {
                weightControls(key: key, exerciseName: exercise.name, isDone: isDone, shownWeight: shownWeight)
                    .frame(maxWidth: .infinity)
            }

            repControls(key: key, exerciseName: exercise.name, isDone: isDone, isTimed: exercise.tracking == .time, shownReps: shownReps)
                .frame(maxWidth: .infinity)

            Button {
                if let existing = loggedSet {
                    // Undo/uncheck logged set
                    store.update { _ = $0.training.removeLoggedSet(existing.id) }
                    fireLightHaptic()
                } else {
                    let kg = exercise.tracking == .loadReps ? (metric ? shownWeight : shownWeight * 0.45359237) : 0
                    let repsVal = exercise.tracking == .time ? 0 : shownReps
                    let secVal = exercise.tracking == .time ? shownReps : 0
                    var ok = false
                    store.update { data in
                        ok = data.training.log(
                            exerciseID: item.exerciseID,
                            reps: repsVal,
                            kg: kg,
                            seconds: secVal,
                            meters: 0,
                            effort: 7,
                            expectedCount: nil
                        )
                    }
                    if ok {
                        fireMediumHaptic()
                        onSetLogged(item.exerciseID)
                        if item.rest > 0 {
                            startRestTimer(seconds: item.rest, label: exercise.name)
                        }
                    }
                }
            } label: {
                Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(isDone ? Theme.mint : Theme.textTertiary)
            }
            .buttonStyle(.plain)
            .frame(width: 44, alignment: .trailing)
            .accessibilityLabel(isDone ? "Undo set \(idx + 1)" : "Complete set \(idx + 1)")
        }
        .padding(.vertical, 7)
        .padding(.horizontal, 8)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(isDone ? Theme.mint.opacity(0.10) : Color.white.opacity(0.03))
        )
    }

    private func weightControls(key: String, exerciseName: String, isDone: Bool, shownWeight: Double) -> some View {
        let step = metric ? 2.5 : 5.0
        return HStack(spacing: 4) {
            if !isDone {
                Button {
                    draftWeight[key] = max(0, shownWeight - step)
                    fireLightHaptic()
                } label: {
                    Image(systemName: "minus").font(.caption2.weight(.bold)).foregroundStyle(Theme.textSecondary)
                        .frame(width: 24, height: 24).background(Circle().fill(Color.white.opacity(0.06)))
                }
                .buttonStyle(.plain)
            }
            Button {
                guard !isDone else {
                    plateCalcWeight = shownWeight
                    showingPlateCalc = true
                    return
                }
                editingField = ActiveNumericEdit(key: key, title: "\(exerciseName) Weight", isWeight: true, isTimed: false, initialValue: shownWeight)
            } label: {
                Text(shownWeight.formatted(.number.precision(.fractionLength(0...1))))
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(Theme.textPrimary)
                    .frame(minWidth: 42)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(isDone ? Color.clear : Color.white.opacity(0.05))
                    )
            }
            .buttonStyle(.plain)
            if !isDone {
                Button {
                    draftWeight[key] = shownWeight + step
                    fireLightHaptic()
                } label: {
                    Image(systemName: "plus").font(.caption2.weight(.bold)).foregroundStyle(Theme.mint)
                        .frame(width: 24, height: 24).background(Circle().fill(Theme.mintTint))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func repControls(key: String, exerciseName: String, isDone: Bool, isTimed: Bool, shownReps: Int) -> some View {
        let step = isTimed ? 5 : 1
        return HStack(spacing: 4) {
            if !isDone {
                Button {
                    draftReps[key] = max(1, shownReps - step)
                    fireLightHaptic()
                } label: {
                    Image(systemName: "minus").font(.caption2.weight(.bold)).foregroundStyle(Theme.textSecondary)
                        .frame(width: 24, height: 24).background(Circle().fill(Color.white.opacity(0.06)))
                }
                .buttonStyle(.plain)
            }
            Button {
                guard !isDone else { return }
                editingField = ActiveNumericEdit(key: key, title: "\(exerciseName) \(isTimed ? "Seconds" : "Reps")", isWeight: false, isTimed: isTimed, initialValue: Double(shownReps))
            } label: {
                Text("\(shownReps)")
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(Theme.textPrimary)
                    .frame(minWidth: 34)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(isDone ? Color.clear : Color.white.opacity(0.05))
                    )
            }
            .buttonStyle(.plain)
            if !isDone {
                Button {
                    draftReps[key] = shownReps + step
                    fireLightHaptic()
                } label: {
                    Image(systemName: "plus").font(.caption2.weight(.bold)).foregroundStyle(Theme.mint)
                        .frame(width: 24, height: 24).background(Circle().fill(Theme.mintTint))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Floating Rest Timer

    private var floatingRestBar: some View {
        let progress = restTotal > 0 ? min(1, max(0, Double(restTotal - restRemaining) / Double(restTotal))) : 0
        return HStack(spacing: 12) {
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.12), lineWidth: 3.5)
                    .frame(width: 38, height: 38)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(Theme.mint, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 38, height: 38)
                    .animation(.linear(duration: 0.9), value: progress)
                Image(systemName: "timer")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.mint)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text("REST · \(restLabel)")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.7)
                    .foregroundStyle(Theme.mint)
                    .lineLimit(1)
                Text(formatClock(restRemaining))
                    .font(.title3.weight(.bold).monospacedDigit())
                    .foregroundStyle(Theme.textPrimary)
                    .contentTransition(.numericText())
            }

            Spacer()

            Button {
                restRemaining = max(5, restRemaining - 15)
                fireLightHaptic()
            } label: {
                Text("-15s")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Color.white.opacity(0.08)))
            }
            .buttonStyle(.plain)

            Button {
                restRemaining = min(600, restRemaining + 15)
                restTotal = max(restTotal, restRemaining)
                fireLightHaptic()
            } label: {
                Text("+15s")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Color.white.opacity(0.10)))
            }
            .buttonStyle(.plain)

            Button {
                restRunning = false
                restRemaining = 0
                fireLightHaptic()
            } label: {
                Text("Skip")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.black)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Theme.mint))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(red: 0.06, green: 0.09, blue: 0.08).opacity(0.96))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.mint.opacity(0.45), lineWidth: 1))
                .shadow(color: Color.black.opacity(0.6), radius: 16, y: 8)
        )
    }

    private func startRestTimer(seconds: Int, label: String) {
        restTotal = max(10, seconds)
        restRemaining = restTotal
        restLabel = label
        restRunning = true
    }

    private func formatClock(_ seconds: Int) -> String {
        let s = max(0, seconds)
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    private func fireLightHaptic() {
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
    }

    private func fireMediumHaptic() {
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        #endif
    }

    private func fireSuccessHaptic() {
        #if canImport(UIKit)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
    }
}

// MARK: - Quick Numeric Keypad Sheet

struct QuickNumericKeypadSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let unit: String
    let isWeight: Bool
    let metric: Bool
    let initialValue: Double
    let onSave: (Double) -> Void
    var onOpenPlates: ((Double) -> Void)? = nil

    @State private var textValue: String = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        let parsed = Double(textValue) ?? initialValue
        let deltas: [Double] = isWeight ? (metric ? [-10, -5, -2.5, 2.5, 5, 10] : [-20, -10, -5, 5, 10, 20]) : [-5, -2, -1, 1, 2, 5]

        NavigationStack {
            VStack(spacing: 18) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    TextField("0", text: $textValue)
                        .keyboardType(isWeight ? .decimalPad : .numberPad)
                        .font(.system(size: 46, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Theme.textPrimary)
                        .focused($isFocused)
                        .frame(maxWidth: 180)
                    Text(unit)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Theme.mint)
                }
                .padding(.top, 8)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(deltas, id: \.self) { delta in
                            Button {
                                let next = max(isWeight ? 0 : 1, parsed + delta)
                                textValue = formatNumber(next)
                            } label: {
                                Text("\(delta > 0 ? "+" : "")\(formatNumber(delta))")
                                    .font(.caption.weight(.bold).monospacedDigit())
                                    .foregroundStyle(delta > 0 ? Theme.mint : Theme.textSecondary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(Capsule().fill(delta > 0 ? Theme.mintTint : Color.white.opacity(0.07)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 18)
                }

                if let onOpenPlates {
                    Button {
                        onOpenPlates(max(0, parsed))
                    } label: {
                        Label("Barbell Plate Calculator", systemImage: "circle.grid.cross")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.mint)
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    onSave(max(isWeight ? 0 : 1, parsed))
                } label: {
                    Text("Apply \(formatNumber(max(isWeight ? 0 : 1, parsed))) \(unit)")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(Color.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Capsule().fill(Theme.mint))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 20)

                Spacer()
            }
            .darkScreenBackground()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .onAppear {
                textValue = formatNumber(initialValue)
                isFocused = true
            }
        }
    }

    private func formatNumber(_ v: Double) -> String {
        v.formatted(.number.precision(.fractionLength(0...1)))
    }
}

// MARK: - Quick Exercise Demo Sheet (Inside Active Workout)

private struct QuickExerciseDemoSheet: View {
    @Environment(\.dismiss) private var dismiss
    let exercise: TrainingExercise

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    TrainingDemo(exercise: exercise, showControls: true, frameless: true, canvasHeight: 250)
                        .frame(maxWidth: .infinity)

                    if !exercise.primaryMuscles.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(Array(exercise.primaryMuscles).sorted(), id: \.self) { m in
                                    Text(TrainingFormat.muscle(m))
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(Theme.mint)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        .background(Capsule().fill(Theme.mintTint))
                                }
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("FORM CUES")
                            .font(.caption2.weight(.bold))
                            .tracking(0.9)
                            .foregroundStyle(Theme.mint)
                        ForEach(Array(exercise.instructions.enumerated()), id: \.offset) { i, step in
                            HStack(alignment: .top, spacing: 10) {
                                Text("\(i + 1)")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(Color.black)
                                    .frame(width: 22, height: 22)
                                    .background(Circle().fill(Theme.mint))
                                Text(step)
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.textPrimary)
                            }
                        }
                    }
                    .padding(16)
                    .glassCard(cornerRadius: 18)

                    if !exercise.mistake.isEmpty {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(Color.orange)
                                .padding(.top, 2)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("COMMON MISTAKE")
                                    .font(.caption2.weight(.bold))
                                    .tracking(0.8)
                                    .foregroundStyle(Color.orange)
                                Text(exercise.mistake)
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                        }
                        .padding(14)
                        .glassCard(cornerRadius: 16)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 28)
            }
            .darkScreenBackground()
            .navigationTitle(exercise.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}

// MARK: - Mid-Workout Exercise Picker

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
