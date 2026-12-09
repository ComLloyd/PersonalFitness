import SwiftUI
import Combine
import FitnessCore
#if canImport(UIKit)
import UIKit
#endif

struct TrainingLiveView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    let workout: TrainingWorkout
    var onClose: (() -> Void)? = nil

    @StateObject private var audio = WorkoutAudioCoach()
    @StateObject private var motionAssist = WorkoutMotionAssist()
    @State private var machine = GuidedWorkoutMachine()
    @State private var lastTick = Date()
    @State private var initialized = false
    @State private var adaptationBanner: String? = nil

    // Per-set editable parameters (for quick inline adjustment without leaving the session)
    @State private var adjustedReps = 8
    @State private var adjustedWeightDisplay = 0.0
    @State private var adjustedEffort = 7
    @State private var syncedExerciseID = ""

    private enum LiveDisplayMode: String, CaseIterable {
        case log = "Log"
        case guided = "Guided"
    }

    @State private var displayMode: LiveDisplayMode = .log
    // Secondary sheets & dialogs
    @State private var showAudioSettings = false
    @State private var showExerciseQueue = false
    @State private var showExactEditor = false
    @State private var showWeightKeypad = false
    @State private var showPlateCalculator = false
    @State private var showDiscardConfirm = false
    @State private var showEndEarlyConfirm = false
    @State private var completedSession: TrainingSession?

    private let ticker = Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()
    private var metric: Bool { store.data.preferences.metric }

    var body: some View {
        let state = store.data.training
        let paused = workout.pausedAt != nil

        ZStack {
            Theme.bg.ignoresSafeArea()

            if let finished = completedSession {
                WorkoutCompletionView(session: finished, training: state) {
                    audio.stopAll()
                    onClose?()
                }
            } else if case .completed = machine.phase, displayMode == .guided, !workout.items.isEmpty {
                finishPendingView(state: state)
            } else {
                VStack(spacing: 0) {
                    topBar(paused: paused, state: state)
                        .padding(.horizontal, 20)

                    SegmentedGlassControl(selection: $displayMode) { $0.rawValue }
                        .padding(.horizontal, 64)
                        .padding(.top, 10)
                        .padding(.bottom, 4)

                    if displayMode == .log {
                        WorkoutLogModeView(
                            workout: workout,
                            metric: metric,
                            onSetLogged: { _ in
                                AppSoundEngine.shared.play(.exerciseFinish, prefs: store.data.preferences.audioCoach)
                            },
                            onFinish: {
                                showEndEarlyConfirm = true
                            }
                        )
                    } else {
                        Spacer(minLength: 6)

                        Group {
                            switch machine.phase {
                            case .prepare(let left, _):
                                prepareContent(secondsLeft: left, paused: paused, state: state)
                            case .activeTimed(let left, let total):
                                activeTimedContent(secondsLeft: left, total: total, paused: paused, state: state)
                            case .activeReps(let target, let paced, let elapsed, let cadence):
                                activeRepsContent(target: target, paced: paced, elapsed: elapsed, cadence: cadence, paused: paused, state: state)
                            case .recovery(let left, let total, let nextExIdx, let nextSet):
                                recoveryContent(secondsLeft: left, total: total, nextExIdx: nextExIdx, nextSet: nextSet, paused: paused, state: state)
                            case .completed:
                                EmptyView()
                            }
                        }
                        .padding(.horizontal, 20)

                        Spacer(minLength: 8)
                    }
                }
                .padding(.bottom, 14)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            #if canImport(UIKit)
            UIApplication.shared.isIdleTimerDisabled = (workout.pausedAt == nil && completedSession == nil)
            #endif
            audio.configure(store.data.preferences.audioCoach)
            machine.repPacingEnabled = store.data.preferences.audioCoach.guidedRepPacing
            if !initialized {
                initialized = true
                lastTick = Date()
                // Smart default like Hevy/Strong vs Nike Training Club:
                // Strength/lifting workouts open directly into the Hevy/Strong Log sheet;
                // Timed/cardio/mobility workouts open in Guided timer mode.
                let isUITest = ProcessInfo.processInfo.arguments.contains("-UITestAuthSession")
                let hasStrengthLifts = workout.items.contains { item in
                    guard let ex = store.data.training.exercise(id: item.exerciseID) else { return false }
                    return ex.tracking == .loadReps || (ex.tracking == .reps && ex.movement.isStrength)
                }
                if workout.items.isEmpty || (!isUITest && hasStrengthLifts) {
                    displayMode = .log
                }
                let cues = machine.syncOrRestore(workout: workout, training: store.data.training, prepareSeconds: 3)
                skipPrepareIfStrength()
                syncControlsForCurrentExercise()
                if displayMode == .guided {
                    audio.handle(cues: cues, paused: workout.pausedAt != nil)
                }
            }
        }
        .onDisappear {
            #if canImport(UIKit)
            UIApplication.shared.isIdleTimerDisabled = false
            #endif
            audio.stopAll()
            motionAssist.stop()
        }
        .onChange(of: store.data.preferences.audioCoach) { _, newPrefs in
            audio.configure(newPrefs)
            machine.repPacingEnabled = newPrefs.guidedRepPacing
            syncMotionAssistState()
        }
        .onChange(of: workout.pausedAt) { _, pausedAt in
            #if canImport(UIKit)
            UIApplication.shared.isIdleTimerDisabled = (pausedAt == nil && completedSession == nil)
            #endif
            machine.isPaused = pausedAt != nil
            if pausedAt != nil {
                audio.stopAll()
                motionAssist.stop()
            } else {
                lastTick = Date()
                syncMotionAssistState()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                audio.stopAll()
                motionAssist.stop()
            } else if phase == .active {
                lastTick = Date()
                syncMotionAssistState()
            }
        }
        .onChange(of: machine.phase) { oldPhase, newPhase in
            syncMotionAssistState()
            if case .recovery = oldPhase, case .recovery = newPhase {
                // Still inside the same recovery countdown; no SQLite update needed per second.
            } else if case .recovery(let left, _, _, _) = newPhase {
                setLiveActivityRest(seconds: left)
            } else if case .recovery = oldPhase {
                setLiveActivityRest(seconds: nil)
            }
        }
        .onChange(of: displayMode) { _, newMode in
            if newMode == .log {
                audio.stopAll()
                motionAssist.stop()
            } else {
                lastTick = Date()
                _ = machine.syncOrRestore(workout: workout, training: store.data.training, prepareSeconds: 3)
                skipPrepareIfStrength()
                syncControlsForCurrentExercise()
                syncMotionAssistState()
            }
        }
        .onReceive(ticker) { now in
            guard completedSession == nil, displayMode == .guided else { return }
            let delta = min(1.5, max(0, now.timeIntervalSince(lastTick)))
            lastTick = now
            guard !machine.isPaused, workout.pausedAt == nil else { return }

            let result = machine.tick(deltaSeconds: delta, workout: workout, training: store.data.training)
            if !result.cues.isEmpty {
                audio.handle(cues: result.cues, paused: false)
            }
            if result.timedSetCompleted {
                autoConfirmTimedSet()
            }
            syncControlsIfNeeded()
        }
        .sheet(isPresented: $showAudioSettings) {
            NavigationStack {
                AudioCoachSettingsView()
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Done") { showAudioSettings = false } }
                    }
            }
            .tint(Theme.mint)
        }
        .sheet(isPresented: $showExerciseQueue) {
            NavigationStack {
                GuidedQueueSheet(
                    workout: workout,
                    training: store.data.training,
                    currentIndex: machine.exerciseIndex
                ) { selectedIndex in
                    showExerciseQueue = false
                    let cues = machine.jump(toExercise: selectedIndex, workout: workout, training: store.data.training, prepareSeconds: 3)
                    skipPrepareIfStrength()
                    syncControlsForCurrentExercise()
                    audio.handle(cues: cues, paused: workout.pausedAt != nil)
                }
            }
            .tint(Theme.mint)
        }
        .sheet(isPresented: $showExactEditor) {
            if let item = machine.currentItem(in: workout), let ex = store.data.training.exercise(id: item.exerciseID) {
                NavigationStack {
                    GuidedExactSetSheet(
                        exercise: ex,
                        item: item,
                        metric: metric,
                        reps: $adjustedReps,
                        weightDisplay: $adjustedWeightDisplay,
                        effort: $adjustedEffort
                    )
                }
                .tint(Theme.mint)
            }
        }
        .sheet(isPresented: $showPlateCalculator) {
            PlateCalculatorSheet(
                metric: metric,
                targetWeight: max(metric ? 20 : 45, adjustedWeightDisplay)
            )
            .tint(Theme.mint)
        }
        .sheet(isPresented: $showWeightKeypad) {
            let exName = machine.currentItem(in: workout).flatMap { store.data.training.exercise(id: $0.exerciseID)?.name } ?? "Weight"
            QuickNumericKeypadSheet(
                title: "\(exName) Weight",
                unit: metric ? "kg" : "lb",
                isWeight: true,
                metric: metric,
                initialValue: adjustedWeightDisplay,
                onSave: { newWeight in
                    adjustedWeightDisplay = max(0, newWeight)
                    showWeightKeypad = false
                },
                onOpenPlates: { val in
                    adjustedWeightDisplay = max(0, val)
                    showWeightKeypad = false
                    showPlateCalculator = true
                }
            )
            .presentationDetents([.height(340)])
            .tint(Theme.mint)
        }
        .confirmationDialog("Finish workout with \(workout.completedCount) confirmed sets?", isPresented: $showEndEarlyConfirm, titleVisibility: .visible) {
            Button("Save & Finish") { finalizeWorkout() }
        } message: {
            Text("Only your confirmed sets will be recorded in history.")
        }
        .confirmationDialog("Discard this workout?", isPresented: $showDiscardConfirm, titleVisibility: .visible) {
            Button("Discard workout", role: .destructive) {
                audio.stopAll()
                store.update { $0.training.active = nil }
                onClose?()
            }
        }
    }

    // MARK: - Top Bar

    private func topBar(paused: Bool, state: TrainingState) -> some View {
        let currentItem = machine.currentItem(in: workout)
        let swaps = currentItem.map { item in
            state.substitutions(for: item.exerciseID).filter { alt in !workout.items.contains { $0.exerciseID == alt.id } }
        } ?? []
        let overallProgress = Double(workout.completedCount) / Double(max(1, workout.targetCount))

        return VStack(spacing: 10) {
            HStack(spacing: 12) {
                Button {
                    audio.stopAll()
                    motionAssist.stop()
                    if let onClose { onClose() } else { dismiss() }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.textPrimary)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(Theme.subtleFill))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Minimize workout")

                VStack(alignment: .leading, spacing: 3) {
                    Text(workout.title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        Text("\(formatClock(Int(workout.elapsed(at: lastTick)))) · \(workout.completedCount)/\(workout.targetCount)")
                            .font(.caption2.weight(.semibold).monospacedDigit())
                            .foregroundStyle(Theme.mint)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Theme.subtleFill)
                                Capsule()
                                    .fill(Theme.mint)
                                    .frame(width: max(6, geo.size.width * overallProgress))
                                    .animation(.easeOut(duration: 0.25), value: overallProgress)
                            }
                        }
                        .frame(height: 4)
                    }
                }

                Button {
                    showAudioSettings = true
                } label: {
                    Image(systemName: store.data.preferences.audioCoach.enabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(store.data.preferences.audioCoach.enabled ? Theme.mint : Theme.textTertiary)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(Theme.subtleFill))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Audio coaching settings")

                if workout.completedCount > 0 {
                    Button {
                        showEndEarlyConfirm = true
                    } label: {
                        Text("Finish")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Theme.onAccent)
                            .padding(.horizontal, 13)
                            .frame(height: 36)
                            .background(Capsule().fill(Theme.accentGradient))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Finish workout")
                }

                Menu {
                    Button("Exercise queue (\(workout.items.count))", systemImage: "list.number") { showExerciseQueue = true }
                    if let item = currentItem, !swaps.isEmpty, !workout.sets.contains(where: { $0.exerciseID == item.exerciseID }) {
                        Menu("Swap exercise") {
                            ForEach(swaps) { alt in
                                Button(alt.name) {
                                    store.update { _ = $0.training.substituteActive(item.exerciseID, with: alt.id) }
                                    syncControlsForCurrentExercise()
                                }
                            }
                        }
                    }
                    Button("Adjust reps & weight…", systemImage: "slider.horizontal.3") { showExactEditor = true }
                    Button("Barbell plate calculator", systemImage: "circle.grid.cross") { showPlateCalculator = true }
                    if let item = currentItem {
                        Button("Add extra set (+1)", systemImage: "plus.circle") {
                            store.update { state in
                                if let idx = state.training.active?.items.firstIndex(where: { $0.exerciseID == item.exerciseID }) {
                                    state.training.active?.items[idx].sets += 1
                                }
                            }
                        }
                    }
                    if !workout.sets.isEmpty {
                        Button("Finish & save now", systemImage: "checkmark.circle") { showEndEarlyConfirm = true }
                    }
                    Button("Discard workout", systemImage: "trash", role: .destructive) { showDiscardConfirm = true }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.textPrimary)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(Theme.subtleFill))
                }
                .accessibilityLabel("Workout options")
            }
        }
        .padding(.top, 8)
    }

    // MARK: - Phase Views

    private func prepareContent(secondsLeft: Int, paused: Bool, state: TrainingState) -> some View {
        let item = machine.currentItem(in: workout)
        let exercise = item.flatMap { state.exercise(id: $0.exerciseID) }

        return VStack(spacing: 18) {
            VStack(spacing: 6) {
                Text("GET READY · SET \(machine.setNumber) OF \(item?.sets ?? 1)")
                    .font(.caption.weight(.bold))
                    .tracking(1.1)
                    .foregroundStyle(Theme.mint)

                Text(exercise?.name ?? "Next Exercise")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)

                if let item, let exercise {
                    Text(GuidedWorkoutMachine.targetSpeech(item: item, tracking: exercise.tracking).capitalized)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Theme.textSecondary)
                }
            }

            if let exercise {
                TrainingDemo(exercise: exercise, showControls: false, forcedPaused: paused, frameless: true, canvasHeight: 260)
            }

            ZStack {
                Circle()
                    .stroke(Theme.subtleFill, lineWidth: 5)
                    .frame(width: 102, height: 102)
                Circle()
                    .trim(from: 0, to: machine.currentPhaseProgress())
                    .stroke(Theme.mint, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 102, height: 102)
                    .animation(.linear(duration: 0.25), value: machine.currentPhaseProgress())
                Text("\(secondsLeft)")
                    .font(.system(size: 50, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.mint)
                    .contentTransition(.numericText())
            }

            phaseProgressBar

            if let mistake = exercise?.mistake {
                Text(mistake)
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }

            transportControls(
                paused: paused,
                primaryLabel: "Begin Now",
                primaryIcon: "play.fill",
                onPrimary: {
                    let cues = machine.startImmediately(workout: workout, training: state)
                    audio.handle(cues: cues, paused: paused)
                }
            )
        }
    }

    private func activeTimedContent(secondsLeft: Int, total: Int, paused: Bool, state: TrainingState) -> some View {
        let item = machine.currentItem(in: workout)
        let exercise = item.flatMap { state.exercise(id: $0.exerciseID) }

        return VStack(spacing: 18) {
            VStack(spacing: 6) {
                Text("SET \(machine.setNumber) OF \(item?.sets ?? 1) · EXERCISE \(machine.exerciseIndex + 1)/\(workout.items.count)")
                    .font(.caption.weight(.bold))
                    .tracking(0.9)
                    .foregroundStyle(Theme.mint)

                Text(exercise?.name ?? "Exercise")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }

            if let exercise {
                TrainingDemo(exercise: exercise, showControls: false, forcedPaused: paused, frameless: true, canvasHeight: 265)
            }

            Text(formatClock(secondsLeft))
                .font(.system(size: 62, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(paused ? Color.orange : Theme.textPrimary)
                .contentTransition(.numericText())

            phaseProgressBar

            transportControls(
                paused: paused,
                primaryLabel: "Complete Set",
                primaryIcon: "checkmark",
                onPrimary: {
                    confirmCurrentSet(timedElapsed: max(1, total - secondsLeft))
                }
            )
        }
    }

    private func activeRepsContent(target: Int, paced: Int, elapsed: Double, cadence: Double, paused: Bool, state: TrainingState) -> some View {
        let item = machine.currentItem(in: workout)
        let exercise = item.flatMap { state.exercise(id: $0.exerciseID) }
        let isGuided = machine.repPacingEnabled && !machine.selfPacedMode

        return VStack(spacing: 18) {
            VStack(spacing: 6) {
                Button {
                    showExerciseQueue = true
                } label: {
                    Text("SET \(machine.setNumber) OF \(item?.sets ?? 1)")
                        .font(.caption.weight(.bold))
                        .tracking(1.2)
                        .foregroundStyle(Theme.mint)
                }
                .buttonStyle(.plain)

                Text(exercise?.name ?? "Exercise")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)

                if let exID = item?.exerciseID,
                   let prev = state.history.reversed().flatMap(\.sets).first(where: { $0.exerciseID == exID }) {
                    Text("Last: \(TrainingFormat.result(prev, metric: metric))")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.textSecondary)
                }

                // Compact Set Progress Pills (shows completed vs current vs remaining sets)
                if let item, item.sets > 1 {
                    let doneCount = workout.sets.filter { $0.exerciseID == item.exerciseID }.count
                    HStack(spacing: 6) {
                        ForEach(1...item.sets, id: \.self) { num in
                            let done = num <= doneCount
                            let current = num == machine.setNumber
                            Capsule()
                                .fill(done ? Theme.mint : (current ? Theme.mint.opacity(0.45) : Theme.subtleFill))
                                .frame(width: current ? 24 : 14, height: 5)
                        }
                    }
                    .padding(.top, 2)
                }
            }

            if let exercise {
                TrainingDemo(exercise: exercise, showControls: false, forcedPaused: paused, frameless: true, canvasHeight: 235)
            }

            // Clean, giant distance-readable rep counter
            HStack(spacing: 28) {
                Button {
                    adjustedReps = max(1, adjustedReps - 1)
                    #if canImport(UIKit)
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    #endif
                } label: {
                    Image(systemName: "minus")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 42, height: 42)
                        .background(Circle().fill(Theme.subtleFill))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Decrease repetitions")

                Button {
                    machine.selfPacedMode.toggle()
                } label: {
                    if isGuided && paced > 0 {
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            Text("\(paced)")
                                .font(.system(size: 58, weight: .bold, design: .rounded))
                                .foregroundStyle(Theme.mint)
                                .monospacedDigit()
                            Text("/ \(adjustedReps)")
                                .font(.system(size: 26, weight: .semibold, design: .rounded))
                                .foregroundStyle(Theme.textSecondary)
                                .monospacedDigit()
                        }
                    } else {
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            Text("\(adjustedReps)")
                                .font(.system(size: 60, weight: .bold, design: .rounded))
                                .foregroundStyle(Theme.textPrimary)
                                .monospacedDigit()
                            Text("reps")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
                .buttonStyle(.plain)

                Button {
                    adjustedReps = min(200, adjustedReps + 1)
                    #if canImport(UIKit)
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    #endif
                } label: {
                    Image(systemName: "plus")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Theme.mint)
                        .frame(width: 42, height: 42)
                        .background(Circle().fill(Theme.mintTint))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Increase repetitions")
            }

            if exercise?.tracking == .loadReps {
                let step = metric ? 2.5 : 5.0
                HStack(spacing: 12) {
                    Button {
                        adjustedWeightDisplay = max(0, adjustedWeightDisplay - step)
                        #if canImport(UIKit)
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        #endif
                    } label: {
                        Image(systemName: "minus").font(.caption.weight(.bold)).frame(width: 32, height: 32).background(Circle().fill(Theme.subtleFill))
                    }
                    .buttonStyle(.plain)
                    Button { showWeightKeypad = true } label: {
                        Text("\(adjustedWeightDisplay.formatted(.number.precision(.fractionLength(0...1)))) \(metric ? "kg" : "lb")")
                            .font(.subheadline.weight(.bold).monospacedDigit())
                            .foregroundStyle(Theme.textPrimary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(Theme.subtleFill))
                    }
                    .buttonStyle(.plain)
                    Button {
                        adjustedWeightDisplay = min(metric ? 500 : 1100, adjustedWeightDisplay + step)
                        #if canImport(UIKit)
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        #endif
                    } label: {
                        Image(systemName: "plus").font(.caption.weight(.bold)).foregroundStyle(Theme.mint).frame(width: 32, height: 32).background(Circle().fill(Theme.mintTint))
                    }
                    .buttonStyle(.plain)
                    Button { showPlateCalculator = true } label: {
                        Image(systemName: "circle.grid.cross")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.mint)
                            .frame(width: 32, height: 32)
                            .background(Circle().fill(Theme.mintTint))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Plate calculator")
                }
            }

            effortQuickRow

            phaseProgressBar

            transportControls(
                paused: paused,
                primaryLabel: "Confirm \(adjustedReps) Reps",
                primaryIcon: "checkmark",
                onPrimary: {
                    #if canImport(UIKit)
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    #endif
                    confirmCurrentSet(timedElapsed: 0)
                }
            )
        }
    }

    private func recoveryContent(secondsLeft: Int, total: Int, nextExIdx: Int, nextSet: Int, paused: Bool, state: TrainingState) -> some View {
        let nextItem = workout.items.indices.contains(nextExIdx) ? workout.items[nextExIdx] : nil
        let nextExercise = nextItem.flatMap { state.exercise(id: $0.exerciseID) }

        return VStack(spacing: 18) {
            Text("RECOVERY")
                .font(.caption.weight(.bold))
                .tracking(1.4)
                .foregroundStyle(Theme.mint)

            ZStack {
                Circle()
                    .stroke(Theme.subtleFill, lineWidth: 6)
                    .frame(width: 132, height: 132)
                Circle()
                    .trim(from: 0, to: machine.currentPhaseProgress())
                    .stroke(Theme.mint, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 132, height: 132)
                    .animation(.linear(duration: 0.25), value: machine.currentPhaseProgress())
                Text(formatClock(secondsLeft))
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textPrimary)
                    .contentTransition(.numericText())
            }

            if let note = adaptationBanner {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.mint)
                    Text(note)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(2)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Theme.mintTint)
                )
            }

            // Upcoming exercise preview
            if let nextExercise, let nextItem {
                VStack(spacing: 10) {
                    if let setup = machine.setupEquipmentNote {
                        HStack(spacing: 6) {
                            Image(systemName: "dumbbell.fill")
                                .font(.caption2)
                                .foregroundStyle(Theme.mint)
                            Text(setup)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.mint)
                            Spacer()
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Theme.mintTint))
                    }
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("UP NEXT · SET \(nextSet) OF \(nextItem.sets)")
                                .font(.caption2.weight(.bold))
                                .tracking(0.8)
                                .foregroundStyle(Theme.mint)
                            Text(nextExercise.name)
                                .font(.headline)
                                .foregroundStyle(Theme.textPrimary)
                        }
                        Spacer()
                        Text(compactTargetBadge(item: nextItem, exercise: nextExercise))
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(Theme.mint)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(Theme.mintTint))
                    }

                    TrainingDemo(exercise: nextExercise, showControls: false, forcedPaused: paused, frameless: true, canvasHeight: 155)
                }
                .padding(14)
                .glassCard(cornerRadius: 20)
            }

            HStack(spacing: 10) {
                Button {
                    machine.extendRecovery(by: -15)
                    if case .recovery(let left, _, _, _) = machine.phase {
                        setLiveActivityRest(seconds: left)
                    }
                } label: {
                    Text("-15s")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.textSecondary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 14)
                        .background(Capsule().fill(Theme.subtleFill))
                }
                .buttonStyle(.plain)

                Button {
                    machine.extendRecovery(by: 15)
                    if case .recovery(let left, _, _, _) = machine.phase {
                        setLiveActivityRest(seconds: left)
                    }
                } label: {
                    Text("+15s")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.textPrimary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 14)
                        .background(Capsule().fill(Theme.subtleFill))
                }
                .buttonStyle(.plain)

                Button {
                    store.update { $0.training.togglePause() }
                } label: {
                    Image(systemName: paused ? "play.fill" : "pause.fill")
                        .font(.headline)
                        .foregroundStyle(Theme.textPrimary)
                        .frame(width: 50, height: 50)
                        .background(Circle().fill(Theme.subtleFill))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(paused ? "Resume rest" : "Pause rest")

                Button {
                    let cues = machine.skipRecovery(workout: workout, training: state)
                    syncControlsForCurrentExercise()
                    audio.handle(cues: cues, paused: paused)
                } label: {
                    Text("Skip Rest")
                        .font(.headline)
                        .foregroundStyle(Theme.onAccent)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Capsule().fill(Theme.mint))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func finishPendingView(state: TrainingState) -> some View {
        VStack(spacing: 20) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 58))
                .foregroundStyle(Theme.mint)
            Text("All Sets Completed")
                .font(.title.weight(.bold))
                .foregroundStyle(Theme.textPrimary)
            Text("\(workout.completedCount) confirmed sets across \(workout.items.count) exercises.")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
            Button {
                finalizeWorkout()
            } label: {
                Text("Save & View Summary")
                    .font(.headline)
                    .foregroundStyle(Theme.onAccent)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(Capsule().fill(Theme.mint))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 24)
        }
    }

    // MARK: - Reusable Guided Controls

    private var phaseProgressBar: some View {
        GeometryReader { geo in
            let progress = machine.currentPhaseProgress()
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.subtleFill)
                Capsule()
                    .fill(Theme.mint)
                    .frame(width: max(6, geo.size.width * progress))
                    .animation(.linear(duration: 0.25), value: progress)
            }
        }
        .frame(height: 6)
    }

    @ViewBuilder
    private func nextUpStrip(state: TrainingState) -> some View {
        if let upcoming = machine.upcomingItem(in: workout),
           let nextEx = state.exercise(id: upcoming.item.exerciseID) {
            HStack(spacing: 6) {
                Text("NEXT")
                    .font(.system(size: 9.5, weight: .bold))
                    .tracking(0.8)
                    .foregroundStyle(Theme.mint)
                Text(nextEx.name)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                Text("· Set \(upcoming.setNumber)/\(upcoming.item.sets)")
                    .font(.caption2)
                    .foregroundStyle(Theme.textTertiary)
            }
            .padding(.top, 2)
        }
    }

    private var effortQuickRow: some View {
        HStack(spacing: 8) {
            ForEach([(5, "Easy"), (7, "Moderate"), (9, "Hard")], id: \.0) { value, label in
                let selected = adjustedEffort == value
                Button {
                    adjustedEffort = value
                } label: {
                    Text("\(label) · \(value)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(selected ? Theme.onAccent : Theme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(selected ? Theme.mint : Theme.subtleFill))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func transportControls(paused: Bool, primaryLabel: String, primaryIcon: String, onPrimary: @escaping () -> Void) -> some View {
        VStack(spacing: 12) {
            Button(action: onPrimary) {
                Label(primaryLabel, systemImage: primaryIcon)
                    .font(.headline)
                    .foregroundStyle(paused ? Theme.textTertiary : Theme.onAccent)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(Capsule().fill(paused ? Theme.subtleFill : Theme.mint))
            }
            .buttonStyle(.plain)
            .disabled(paused)

            HStack(spacing: 14) {
                Button {
                    let targetIdx = max(0, machine.exerciseIndex - 1)
                    let cues = machine.jump(toExercise: targetIdx, workout: workout, training: store.data.training)
                    syncControlsForCurrentExercise()
                    audio.handle(cues: cues, paused: paused)
                } label: {
                    Image(systemName: "backward.end.fill")
                        .font(.headline)
                        .foregroundStyle(machine.exerciseIndex == 0 ? Theme.textTertiary : Theme.textPrimary)
                        .frame(width: 52, height: 52)
                        .background(Circle().fill(Theme.subtleFill))
                }
                .buttonStyle(.plain)
                .disabled(machine.exerciseIndex == 0)
                .accessibilityLabel("Previous exercise")

                Button {
                    store.update { $0.training.togglePause() }
                } label: {
                    Label(paused ? "Resume" : "Pause", systemImage: paused ? "play.fill" : "pause.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.textPrimary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .background(Capsule().fill(Theme.subtleFill))
                }
                .buttonStyle(.plain)

                Button {
                    skipExercise()
                } label: {
                    Image(systemName: "forward.end.fill")
                        .font(.headline)
                        .foregroundStyle(Theme.textPrimary)
                        .frame(width: 52, height: 52)
                        .background(Circle().fill(Theme.subtleFill))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Skip exercise")
            }
        }
    }

    // MARK: - Actions

    private func syncControlsIfNeeded() {
        let currentID = machine.currentItem(in: workout)?.exerciseID ?? ""
        if currentID != syncedExerciseID {
            syncControlsForCurrentExercise()
        }
    }

    /// Strength/rep lifts should never force a fake 5-second "GET READY" countdown;
    /// jump straight into the active lifting screen while keeping a crisp 3s countdown for timed intervals.
    private func skipPrepareIfStrength() {
        guard case .prepare = machine.phase,
              let item = machine.currentItem(in: workout),
              let ex = store.data.training.exercise(id: item.exerciseID),
              ex.tracking != .time else { return }
        _ = machine.startImmediately(workout: workout, training: store.data.training)
    }

    private func syncControlsForCurrentExercise() {
        guard let item = machine.currentItem(in: workout) else { return }
        syncedExerciseID = item.exerciseID
        adjustedReps = max(1, item.reps)
        adjustedWeightDisplay = metric ? item.kg : ((item.kg / 0.45359237) * 2).rounded() / 2
    }

    private func autoConfirmTimedSet() {
        guard let item = machine.currentItem(in: workout) else { return }
        confirmCurrentSet(timedElapsed: max(10, item.seconds))
    }

    private func confirmCurrentSet(timedElapsed: Int) {
        guard let item = machine.currentItem(in: workout),
              let exercise = store.data.training.exercise(id: item.exerciseID) else { return }
        let expected = workout.sets.filter { $0.exerciseID == exercise.id }.count
        let kgValue = exercise.tracking == .loadReps ? (metric ? adjustedWeightDisplay : adjustedWeightDisplay * 0.45359237) : 0
        let repsValue = [.reps, .loadReps].contains(exercise.tracking) ? adjustedReps : 0
        let secValue = [.time, .distanceTime].contains(exercise.tracking) ? max(1, timedElapsed) : 0

        var logged = false
        var adaptedNote: String? = nil
        store.update { data in
            logged = data.training.log(
                exerciseID: exercise.id,
                reps: repsValue,
                kg: kgValue,
                seconds: secValue,
                meters: 0,
                effort: adjustedEffort,
                expectedCount: expected
            )
            if logged {
                adaptedNote = data.training.adaptActiveAfterSet(exerciseID: exercise.id, effort: adjustedEffort)
            }
        }
        adaptationBanner = adaptedNote

        if logged, let updatedWorkout = store.data.training.active {
            let cues = machine.advanceAfterSetLogged(workout: updatedWorkout, training: store.data.training)
            syncControlsForCurrentExercise()
            audio.handle(cues: cues, paused: updatedWorkout.pausedAt != nil)
            if case .completed = machine.phase {
                finalizeWorkout()
            }
        }
    }

    private func skipExercise() {
        guard let item = machine.currentItem(in: workout) else { return }
        let hasLogged = workout.sets.contains { $0.exerciseID == item.exerciseID }
        if !hasLogged && (workout.items.count > 1 || !workout.sets.isEmpty) {
            store.update { _ = $0.training.skipActiveExercise(item.exerciseID) }
            if let updated = store.data.training.active {
                let nextIdx = min(machine.exerciseIndex, max(0, updated.items.count - 1))
                let cues = machine.jump(toExercise: nextIdx, workout: updated, training: store.data.training)
                syncControlsForCurrentExercise()
                audio.handle(cues: cues, paused: updated.pausedAt != nil)
            }
        } else if machine.exerciseIndex + 1 < workout.items.count {
            let cues = machine.jump(toExercise: machine.exerciseIndex + 1, workout: workout, training: store.data.training)
            syncControlsForCurrentExercise()
            audio.handle(cues: cues, paused: workout.pausedAt != nil)
        } else if !workout.sets.isEmpty {
            showEndEarlyConfirm = true
        }
    }

    private func finalizeWorkout() {
        var savedSession: TrainingSession?
        store.update { data in
            if data.training.finish() {
                data.refreshPlan(now: Date())
                savedSession = data.training.history.last
            }
        }
        if let savedSession {
            audio.handle(cues: [.workoutComplete], paused: false)
            completedSession = savedSession
        }
    }

    private func formatClock(_ seconds: Int) -> String {
        let s = max(0, seconds)
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    private func compactTargetBadge(item: TrainingPrescription, exercise: TrainingExercise) -> String {
        if exercise.tracking == .time || exercise.tracking == .distanceTime || item.seconds > 0 {
            return "\(max(10, item.seconds))s"
        }
        if exercise.tracking == .loadReps && item.kg > 0 {
            let val = metric ? item.kg : ((item.kg / 0.45359237) / 2.5).rounded() * 2.5
            let u = metric ? "kg" : "lb"
            return "\(max(1, item.reps)) reps · \(val.formatted(.number.precision(.fractionLength(0...1)))) \(u)"
        }
        return "\(max(1, item.reps)) reps"
    }

    private func syncMotionAssistState() {
        let wantsSensor = store.data.preferences.audioCoach.motionRepAssist
            && workout.pausedAt == nil
            && completedSession == nil
            && scenePhase == .active
        if wantsSensor, case .activeReps = machine.phase {
            if !motionAssist.isActive {
                motionAssist.start()
            }
        } else {
            motionAssist.stop()
        }
    }

    private func setLiveActivityRest(seconds: Int?) {
        guard store.data.training.active != nil else { return }
        let targetDate = seconds.map { Date().addingTimeInterval(TimeInterval($0)) }
        store.update { data in
            data.training.active?.restUntil = targetDate
        }
    }
}

private struct WorkoutCompletionView: View {
    @EnvironmentObject var store: AppStore
    let session: TrainingSession
    let training: TrainingState
    let onDone: () -> Void

    @State private var feedbackChoice: String? = nil
    @State private var routineSaved = false

    var body: some View {
        let exerciseIDs = session.sets.reduce(into: [String]()) { if !$0.contains($1.exerciseID) { $0.append($1.exerciseID) } }
        let muscles = Array(Set(session.sets.compactMap { training.exercise(id: $0.exerciseID) }.flatMap(\.primaryMuscles))).sorted()
        let prCount = session.sets.filter { training.isRecord($0) }.count
        let avgEffort: Double? = session.sets.isEmpty ? nil : Double(session.sets.map(\.effort).reduce(0, +)) / Double(session.sets.count)

        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                VStack(spacing: 8) {
                    Image(systemName: prCount > 0 ? "medal.fill" : "checkmark.circle.fill")
                        .font(.system(size: 54))
                        .foregroundStyle(Theme.mint)
                    Text("Workout Complete")
                        .font(.title.weight(.bold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(session.title)
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 24)

                HStack(spacing: 10) {
                    summaryStat("Duration", TrainingFormat.duration(Int(session.durationSeconds)))
                    summaryStat("Sets", "\(session.sets.count)")
                    if session.totalVolumeKg > 0 {
                        let vol = store.data.preferences.metric ? session.totalVolumeKg : (session.totalVolumeKg / 0.45359237)
                        summaryStat("Volume", "\(Int(vol.rounded()).formatted()) \(store.data.preferences.metric ? "kg" : "lb")")
                    } else {
                        summaryStat(prCount > 0 ? "New PRs" : "Exercises", prCount > 0 ? "\(prCount)" : "\(exerciseIDs.count)")
                    }
                }

                // Coach summary
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "sparkles")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.mint)
                        .padding(.top, 2)
                    Text(coachSummary(avgEffort: avgEffort, prCount: prCount))
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                        .lineSpacing(3)
                }
                .padding(14)
                .glassCard(cornerRadius: 16, highlighted: true)

                // Optional session difficulty reflection
                VStack(alignment: .leading, spacing: 8) {
                    Text("HOW DID THIS SESSION FEEL?")
                        .font(.caption2.weight(.semibold))
                        .tracking(0.8)
                        .foregroundStyle(Theme.textSecondary)
                    HStack(spacing: 8) {
                        ForEach(["Too Easy", "Just Right", "Very Hard"], id: \.self) { label in
                            let selected = feedbackChoice == label
                            Button {
                                feedbackChoice = label
                                AppSoundEngine.shared.play(.confirm, prefs: store.data.preferences.audioCoach)
                            } label: {
                                Text(label)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(selected ? Theme.onAccent : Theme.textSecondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(Capsule().fill(selected ? Theme.mint : Theme.subtleFill))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(14)
                .glassCard(cornerRadius: 18)

                if !muscles.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("MUSCLES TRAINED")
                            .font(.caption2.weight(.semibold))
                            .tracking(0.8)
                            .foregroundStyle(Theme.mint)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(muscles, id: \.self) { key in
                                    Text(ActivityAnatomy.names[key] ?? TrainingFormat.muscle(key))
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(Theme.textPrimary)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        .background(Capsule().fill(Theme.mintTint))
                                }
                            }
                        }
                    }
                    .padding(16)
                    .glassCard(cornerRadius: 20)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("RECORDED PERFORMANCE")
                        .font(.caption2.weight(.semibold))
                        .tracking(0.8)
                        .foregroundStyle(Theme.mint)

                    ForEach(exerciseIDs, id: \.self) { id in
                        let sets = session.sets.filter { $0.exerciseID == id }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(training.exercise(id: id)?.name ?? id)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.textPrimary)
                            Text(sets.map { TrainingFormat.result($0, metric: store.data.preferences.metric) }.joined(separator: "  ·  "))
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        if id != exerciseIDs.last {
                            Divider().overlay(Theme.subtleFill)
                        }
                    }
                }
                .padding(16)
                .glassCard(cornerRadius: 20)

                HStack(spacing: 10) {
                    Button {
                        store.update { data in
                            _ = data.training.saveRoutine(title: session.title, exerciseIDs: exerciseIDs)
                        }
                        routineSaved = true
                    } label: {
                        Label(routineSaved ? "Saved" : "Save Routine", systemImage: routineSaved ? "checkmark.circle.fill" : "bookmark.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(routineSaved ? Theme.mint : Theme.textPrimary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .glassCard(cornerRadius: 16, highlighted: routineSaved)
                    }
                    .buttonStyle(.plain)
                    .disabled(routineSaved)

                    ShareLink(item: training.shareSummary(for: session, metric: store.data.preferences.metric)) {
                        Label("Share", systemImage: "square.and.arrow.up")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.mint)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .glassCard(cornerRadius: 16, highlighted: true)
                    }
                    .buttonStyle(.plain)
                }

                Button(action: onDone) {
                    Text("Done")
                        .font(.headline)
                        .foregroundStyle(Theme.onAccent)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(Capsule().fill(Theme.mint))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
        }
    }

    private func summaryStat(_ title: String, _ value: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.title3.weight(.bold).monospacedDigit())
                .foregroundStyle(Theme.textPrimary)
            Text(title)
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .glassCard(cornerRadius: 16)
    }

    private func coachSummary(avgEffort: Double?, prCount: Int) -> String {
        if prCount > 0 {
            return "You set \(prCount) new personal \(prCount == 1 ? "record" : "records") today. Body recovery estimates and your next week's targets have updated automatically."
        }
        if let e = avgEffort, e >= 8.2 {
            return "High-effort session logged. Your planner will automatically account for this fatigue on your next scheduled day."
        }
        return "Logged cleanly to your consistency streak, Body muscle map, and adaptive progression engine."
    }
}

private struct GuidedExactSetSheet: View {
    @Environment(\.dismiss) private var dismiss
    let exercise: TrainingExercise
    let item: TrainingPrescription
    let metric: Bool
    @Binding var reps: Int
    @Binding var weightDisplay: Double
    @Binding var effort: Int

    var body: some View {
        Form {
            Section(exercise.name) {
                if [.reps, .loadReps].contains(exercise.tracking) {
                    LabeledContent("Repetitions") {
                        TextField("Reps", value: $reps, format: .number).keyboardType(.numberPad).multilineTextAlignment(.trailing)
                    }
                }
                if exercise.tracking == .loadReps {
                    LabeledContent(metric ? "Weight (kg)" : "Weight (lb)") {
                        TextField("Weight", value: $weightDisplay, format: .number.precision(.fractionLength(0...2))).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                    }
                }
                Picker("Perceived effort", selection: $effort) {
                    ForEach(1...10, id: \.self) { level in Text("\(level) / 10").tag(level) }
                }
            }
        }
        .darkListStyle()
        .navigationTitle("Adjust set")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
        }
    }
}

private struct GuidedQueueSheet: View {
    @Environment(\.dismiss) private var dismiss
    let workout: TrainingWorkout
    let training: TrainingState
    let currentIndex: Int
    let onSelect: (Int) -> Void

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 10) {
                ForEach(Array(workout.items.enumerated()), id: \.offset) { idx, item in
                    let done = workout.sets.filter { $0.exerciseID == item.exerciseID }.count
                    let isComplete = done >= item.sets
                    let isCurrent = idx == currentIndex
                    let name = training.exercise(id: item.exerciseID)?.name ?? item.exerciseID

                    Button {
                        onSelect(idx)
                    } label: {
                        HStack(spacing: 12) {
                            ZStack {
                                Circle()
                                    .fill(isComplete ? Theme.mint : (isCurrent ? Theme.mintTint : Theme.subtleFill))
                                    .frame(width: 32, height: 32)
                                if isComplete {
                                    Image(systemName: "checkmark")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(Theme.onAccent)
                                } else {
                                    Text("\(idx + 1)")
                                        .font(.caption.weight(.bold).monospacedDigit())
                                        .foregroundStyle(isCurrent ? Theme.mint : Theme.textSecondary)
                                }
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text(name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                Text("\(done)/\(item.sets) sets · \(item.seconds > 0 ? "\(item.seconds)s" : "\(item.reps) reps")")
                                    .font(.caption)
                                    .foregroundStyle(isCurrent ? Theme.mint : Theme.textSecondary)
                            }
                            Spacer()
                            if isCurrent {
                                Text("CURRENT")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(Theme.onAccent)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Capsule().fill(Theme.mint))
                            }
                        }
                        .padding(14)
                        .glassCard(cornerRadius: 16, highlighted: isCurrent)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
        }
        .darkScreenBackground()
        .navigationTitle("Workout queue")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
        }
    }
}
