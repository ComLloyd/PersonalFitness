import SwiftUI
import Combine
import FitnessCore
#if canImport(UIKit)
import UIKit
#endif

/// Authentic Hevy / Strong / Fitbod-style active workout logger embedded as the "Log" view of TrainingLiveView.
/// Features:
/// - Exact SET | PREV | KG/LB | REPS | ✓ matrix layout
/// - Tap PREV to 1-tap prefill weight & reps from your last session
/// - Tap set badge to cycle Working (1,2,3) -> Warm-up (W) -> Drop (D) -> Failure (F)
/// - Direct numeric keypad + quick-adjust plate chips + inline -/+ steppers
/// - Automatic floating rest timer bar with -15s / +15s / Skip + audio/haptic alert
/// - Tap checkmark again to undo, live Volume/Sets/PR badges, and in-workout Demo & Form Cues sheet
struct WorkoutLogModeView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.scenePhase) private var scenePhase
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
    @State private var setTypes: [String: SetKind] = [:]
    @State private var supersetLeaders: Set<String> = []
    @State private var didAutoPairSupersets = false
    @State private var showInlineDemo = true
    @State private var scrollTargetID: String? = nil
    @State private var editingNoteExerciseID: String? = nil
    @State private var draftNoteText: String = ""

    // Floating wall-clock rest timer state (survives screen lock & app switching)
    @State private var restEndDate: Date? = nil
    @State private var restRemaining: Int = 0
    @State private var restTotal: Int = 0
    @State private var restRunning: Bool = false
    @State private var restLabel: String = ""
    @State private var prToast: String? = nil

    private let restTicker = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()
    private var unit: String { metric ? "kg" : "lb" }

    enum SetKind: String {
        case working
        case warmup
        case drop
        case failure

        func next() -> SetKind {
            switch self {
            case .working: return .warmup
            case .warmup: return .drop
            case .drop: return .failure
            case .failure: return .working
            }
        }
    }

    private struct ActiveNumericEdit: Identifiable {
        let id = UUID()
        let key: String
        let title: String
        let isWeight: Bool
        let isTimed: Bool
        let initialValue: Double
    }

    /// Computes the exact active exercise & set index, respecting Superset A1 -> B1 -> A2 -> B2 alternation.
    private var activePointer: (exerciseID: String, setIndex: Int)? {
        var i = 0
        while i < workout.items.count {
            let item = workout.items[i]
            let doneA = workout.sets.filter { $0.exerciseID == item.exerciseID }.count
            let isLeader = supersetLeaders.contains(item.exerciseID) && i + 1 < workout.items.count
            if isLeader {
                let partner = workout.items[i + 1]
                let doneB = workout.sets.filter { $0.exerciseID == partner.exerciseID }.count
                let aRem = doneA < item.sets
                let bRem = doneB < partner.sets
                if aRem || bRem {
                    if aRem && (!bRem || doneA <= doneB) {
                        return (item.exerciseID, doneA)
                    } else if bRem {
                        return (partner.exerciseID, doneB)
                    }
                }
                i += 2
                continue
            }
            if doneA < item.sets {
                return (item.exerciseID, doneA)
            }
            i += 1
        }
        return nil
    }

    /// Automatically pairs complementary trailing accessory exercises into a Superset
    /// so workouts flow naturally instead of feeling like 5 flat 3x12 blocks in a row.
    private func autoPairAccessoriesIfNeeded(state: TrainingState) {
        guard !didAutoPairSupersets else { return }
        didAutoPairSupersets = true
        guard workout.items.count >= 4, supersetLeaders.isEmpty else { return }
        let heavyCompoundIDs: Set<String> = [
            "bar-squat", "bar-bench", "bar-incline-bench", "bar-rdl", "bar-ohp", "bar-row",
            "treadmill-run", "treadmill-incline-walk", "rower-steady", "rower-intervals"
        ]
        var idx = 2
        while idx + 1 < workout.items.count {
            let a = workout.items[idx]
            let b = workout.items[idx + 1]
            if !heavyCompoundIDs.contains(a.exerciseID),
               !heavyCompoundIDs.contains(b.exerciseID),
               let exA = state.exercise(id: a.exerciseID),
               let exB = state.exercise(id: b.exerciseID),
               exA.primaryMuscles.isDisjoint(with: exB.primaryMuscles) {
                supersetLeaders.insert(a.exerciseID)
                idx += 2
            } else {
                idx += 1
            }
        }
    }

    var body: some View {
        let state = store.data.training
        let currentPointer = activePointer
        ZStack(alignment: .bottom) {
            ScrollViewReader { scrollProxy in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                    if workout.pausedAt != nil {
                        HStack(spacing: 10) {
                            Image(systemName: "pause.circle.fill")
                                .font(.title3)
                                .foregroundStyle(Color.orange)
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Workout Paused")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(Color.orange)
                                Text("Resume to keep the workout clock running.")
                                    .font(.caption2)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                            Spacer()
                            Button("Resume") {
                                store.update { $0.training.togglePause() }
                                fireLightHaptic()
                            }
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Theme.onAccent)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(Theme.mint))
                            .buttonStyle(.plain)
                        }
                        .padding(12)
                        .glassCard(cornerRadius: 16, highlighted: true)
                    }

                    if let prMessage = prToast {
                        HStack(spacing: 10) {
                            Image(systemName: "trophy.fill")
                                .font(.subheadline)
                                .foregroundStyle(Theme.onAccent)
                            Text(prMessage)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Theme.onAccent)
                            Spacer()
                            Button { prToast = nil } label: {
                                Image(systemName: "xmark")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(Theme.onAccent.opacity(0.8))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(Theme.accentGradient))
                        .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    liveMetricsStrip(state: state)

                    if workout.items.isEmpty {
                        VStack(spacing: 12) {
                            Image(systemName: "dumbbell.fill")
                                .font(.system(size: 36))
                                .foregroundStyle(Theme.mint)
                            Text("Freestyle Workout Ready")
                                .font(.headline.weight(.bold))
                                .foregroundStyle(Theme.textPrimary)
                            Text("Tap Add Exercise below to pick your first lift and log sets as you go.")
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 28)
                        .padding(.horizontal, 18)
                        .glassCard(cornerRadius: 18)
                    }

                    ForEach(Array(workout.items.enumerated()), id: \.element.id) { exIndex, item in
                        if let exercise = state.exercise(id: item.exerciseID) {
                            let isSupersetLeader = supersetLeaders.contains(item.exerciseID) && exIndex + 1 < workout.items.count
                            let isSupersetFollower = exIndex > 0 && supersetLeaders.contains(workout.items[exIndex - 1].exerciseID)
                            let partnerID: String? = isSupersetLeader
                                ? workout.items[exIndex + 1].exerciseID
                                : (isSupersetFollower ? workout.items[exIndex - 1].exerciseID : nil)
                            let isActiveExercise = currentPointer?.exerciseID == item.exerciseID
                            let activeSetIndex = isActiveExercise ? currentPointer?.setIndex : nil
                            exerciseBlock(
                                item: item,
                                exercise: exercise,
                                state: state,
                                exIndex: exIndex,
                                isSupersetLeader: isSupersetLeader,
                                isSupersetFollower: isSupersetFollower,
                                partnerExerciseID: partnerID,
                                isActiveExercise: isActiveExercise,
                                activeSetIndex: activeSetIndex
                            )
                            .id("ex-\(item.exerciseID)")
                        }
                    }

                    Button { showingAddExercise = true } label: {
                        Label("Add Exercise", systemImage: "plus")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.mint)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(Capsule().fill(Theme.mintTint))
                    }
                    .buttonStyle(.plain)

                    if !workout.sets.isEmpty {
                        Button(action: onFinish) {
                            Text("Finish Workout (\(workout.completedCount) sets)")
                                .font(.headline.weight(.bold))
                                .foregroundStyle(Theme.onAccent)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 15)
                                .background(Capsule().fill(Theme.accentGradient))
                        }
                        .buttonStyle(.plain)
                    }
                }
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                    .padding(.bottom, restRunning ? 108 : 32)
                }
                .onChange(of: scrollTargetID) { _, target in
                    guard let target else { return }
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.88)) {
                        scrollProxy.scrollTo(target, anchor: .center)
                    }
                    scrollTargetID = nil
                }
            }

            if restRunning && restRemaining > 0 {
                floatingRestBar
                    .padding(.horizontal, 16)
                    .padding(.bottom, 10)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: restRunning)
        .onAppear {
            autoPairAccessoriesIfNeeded(state: store.data.training)
        }
        .onReceive(restTicker) { now in
            syncWallClockRest(now: now)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                syncWallClockRest(now: Date())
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
            .tint(Theme.mint)
        }
        .sheet(isPresented: $showingPlateCalc) {
            PlateCalculatorSheet(metric: metric, targetWeight: max(metric ? 20 : 45, plateCalcWeight))
                .tint(Theme.mint)
        }
        .sheet(item: $demoExercise) { ex in
            QuickExerciseDemoSheet(exercise: ex, training: store.data.training, metric: metric)
                .tint(Theme.mint)
        }
        .alert("Exercise Note", isPresented: Binding(
            get: { editingNoteExerciseID != nil },
            set: { if !$0 { editingNoteExerciseID = nil } }
        )) {
            TextField("e.g. Seat pin #4, pause 1s at bottom", text: $draftNoteText)
            Button("Save") {
                if let exID = editingNoteExerciseID {
                    let clean = draftNoteText.trimmingCharacters(in: .whitespacesAndNewlines)
                    store.update { data in
                        if let i = data.training.active?.items.firstIndex(where: { $0.exerciseID == exID }) {
                            data.training.active?.items[i].note = clean
                        }
                    }
                }
                editingNoteExerciseID = nil
            }
            Button("Cancel", role: .cancel) { editingNoteExerciseID = nil }
        } message: {
            Text("Add a quick reminder for machine settings, grip, or tempo.")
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

        return VStack(spacing: 10) {
            HStack(spacing: 0) {
                metricPill(label: "VOLUME", value: volDisplay)
                Rectangle().fill(Theme.borderSubtle).frame(width: 1, height: 28)
                metricPill(label: "SETS", value: "\(workout.completedCount)/\(workout.targetCount)")
                Rectangle().fill(Theme.borderSubtle).frame(width: 1, height: 28)
                metricPill(label: "EXERCISES", value: "\(completedExercises)/\(workout.items.count)")
            }
            EditorialHairline()
        }
    }

    private func metricPill(label: String, value: String) -> some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.system(size: 9.5, weight: .bold))
                .tracking(1.0)
                .foregroundStyle(Theme.textTertiary)
            Text(value)
                .font(.system(size: 16, weight: .bold, design: .serif).monospacedDigit())
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
    }

    // MARK: - Exercise Block

    private func exerciseBlock(
        item: TrainingPrescription,
        exercise: TrainingExercise,
        state: TrainingState,
        exIndex: Int,
        isSupersetLeader: Bool,
        isSupersetFollower: Bool,
        partnerExerciseID: String?,
        isActiveExercise: Bool,
        activeSetIndex: Int?
    ) -> some View {
        let loggedSets = workout.sets.filter { $0.exerciseID == item.exerciseID }
        let prevSets = state.history.reversed().first(where: { $0.sets.contains(where: { $0.exerciseID == item.exerciseID }) })?
            .sets.filter { $0.exerciseID == item.exerciseID } ?? []
        let totalRows = max(item.sets, loggedSets.count)
        let swaps = state.substitutions(for: item.exerciseID).filter { alt in
            !workout.items.contains(where: { $0.exerciseID == alt.id })
        }
        let inSuperset = isSupersetLeader || isSupersetFollower

        return HStack(spacing: 0) {
            if inSuperset {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Theme.mint)
                    .frame(width: 3)
                    .padding(.vertical, 10)
                    .padding(.trailing, 8)
            }

            VStack(alignment: .leading, spacing: 10) {
                if inSuperset {
                    HStack(spacing: 5) {
                        Image(systemName: "link")
                            .font(.system(size: 9.5, weight: .bold))
                        Text(isSupersetLeader ? "SUPERSET A · ALTERNATE WITH NEXT (NO REST)" : "SUPERSET B · REST AFTER PAIR")
                            .font(.system(size: 9.5, weight: .bold))
                            .tracking(0.8)
                    }
                    .foregroundStyle(Theme.mint)
                }

                exerciseHeader(
                    item: item,
                    exercise: exercise,
                    loggedSets: loggedSets,
                    prevSets: prevSets,
                    swaps: swaps,
                    exIndex: exIndex,
                    canLinkSuperset: exIndex + 1 < workout.items.count,
                    isSupersetLeader: isSupersetLeader,
                    isActiveExercise: isActiveExercise
                )

                // Live 3D Human Athlete Demo embedded directly on the current active exercise
                if isActiveExercise && showInlineDemo {
                    ZStack(alignment: .topTrailing) {
                        TrainingDemo(
                            exercise: exercise,
                            showControls: false,
                            forcedPaused: workout.pausedAt != nil,
                            frameless: false,
                            canvasHeight: 162
                        )
                        .contentShape(Rectangle())
                        .onTapGesture {
                            demoExercise = exercise
                        }

                        HStack(spacing: 6) {
                            Button {
                                demoExercise = exercise
                            } label: {
                                Text("Form & Cues")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(Theme.textSecondary)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Capsule().fill(Theme.surfaceElevated.opacity(0.85)))
                            }
                            .buttonStyle(.plain)

                            Button {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                                    showInlineDemo = false
                                }
                            } label: {
                                Image(systemName: "chevron.up")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(Theme.textSecondary)
                                    .frame(width: 24, height: 24)
                                    .background(Circle().fill(Theme.surfaceElevated.opacity(0.85)))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Hide demo")
                        }
                        .padding(8)
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
                }

                // Progressive overload coaching cue or personal exercise note
                if let progCue = progressionCue(exercise: exercise, prevSets: prevSets) {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Theme.mint)
                        Text(progCue)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 2)
                }

                let isGenericPrescriptionNote = item.note.hasPrefix("Control the lowering phase")
                    || item.note.hasPrefix("Focus on full range")
                    || item.note.hasPrefix("Choose an effort")
                    || item.note.hasPrefix("Brace your trunk")
                    || item.note.hasPrefix("Move gently")
                if !item.note.isEmpty && !isGenericPrescriptionNote {
                    Button {
                        draftNoteText = item.note
                        editingNoteExerciseID = item.exerciseID
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "note.text")
                                .font(.caption2)
                                .foregroundStyle(Theme.mint.opacity(0.85))
                            Text(item.note)
                                .font(.caption2)
                                .foregroundStyle(Theme.textSecondary)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        }
                        .padding(.horizontal, 2)
                    }
                    .buttonStyle(.plain)
                } else if !exercise.mistake.isEmpty && !isActiveExercise {
                    Text(exercise.mistake)
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(2)
                        .padding(.horizontal, 2)
                }

                // Hevy / Strong 5-column Header: SET | PREV | KG/LB | REPS | ✓
                HStack(spacing: 6) {
                    Text("SET").frame(width: 30, alignment: .leading)
                    Text("PREV").frame(width: 66, alignment: .center)
                    if exercise.tracking == .loadReps {
                        Text(unit.uppercased()).frame(maxWidth: .infinity)
                    }
                    Text(exercise.tracking == .time ? "SEC" : "REPS").frame(maxWidth: .infinity)
                    Text("✓").frame(width: 38, alignment: .trailing)
                }
                .font(.system(size: 10, weight: .bold))
                .tracking(0.8)
                .foregroundStyle(Theme.textTertiary)
                .padding(.horizontal, 6)

                ForEach(0..<totalRows, id: \.self) { idx in
                    setRow(
                        idx: idx,
                        item: item,
                        exercise: exercise,
                        loggedSets: loggedSets,
                        prevSet: prevSets.indices.contains(idx) ? prevSets[idx] : prevSets.last,
                        state: state,
                        skipRestForSuperset: isSupersetLeader,
                        partnerExerciseID: partnerExerciseID,
                        isCurrentSet: activeSetIndex == idx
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
                .padding(.top, 4)

                EditorialHairline()
                    .padding(.top, 10)
            }
        }
        .padding(.vertical, 4)
    }

    private func progressionCue(exercise: TrainingExercise, prevSets: [TrainingSet]) -> String? {
        guard let best = prevSets.max(by: { ($0.kg * Double(max(1, $0.reps))) < ($1.kg * Double(max(1, $1.reps))) }) else {
            return nil
        }
        if exercise.tracking == .loadReps && best.kg > 0 {
            let prevW = metric ? best.kg : ((best.kg / 0.45359237) / 2.5).rounded() * 2.5
            let nextW = prevW + (metric ? 2.5 : 5.0)
            let prevStr = prevW.formatted(.number.precision(.fractionLength(0...1)))
            let nextStr = nextW.formatted(.number.precision(.fractionLength(0...1)))
            return "Last best: \(prevStr) \(unit) × \(best.reps) · Beat with \(nextStr) \(unit) or \(best.reps + 1) reps"
        } else if exercise.tracking == .reps && best.reps > 0 {
            return "Last best: \(best.reps) reps · Aim for \(best.reps + 1)+ crisp reps"
        }
        return nil
    }

    private func exerciseHeader(
        item: TrainingPrescription,
        exercise: TrainingExercise,
        loggedSets: [TrainingSet],
        prevSets: [TrainingSet],
        swaps: [TrainingExercise],
        exIndex: Int,
        canLinkSuperset: Bool,
        isSupersetLeader: Bool,
        isActiveExercise: Bool
    ) -> some View {
        HStack(spacing: 10) {
            Button {
                if isActiveExercise && !showInlineDemo {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                        showInlineDemo = true
                    }
                } else {
                    demoExercise = exercise
                }
            } label: {
                HStack(spacing: 10) {
                    ExercisePictogram(exercise: exercise, size: 32)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(exercise.name)
                                .font(.system(size: 19, weight: .bold, design: .serif))
                                .foregroundStyle(isActiveExercise ? Theme.mint : Theme.textPrimary)
                                .lineLimit(1)
                            Image(systemName: isActiveExercise && !showInlineDemo ? "figure.strengthtraining.traditional" : "play.circle")
                                .font(.caption)
                                .foregroundStyle(Theme.mint.opacity(0.8))
                        }
                        HStack(spacing: 6) {
                            if item.rest > 0 {
                                Button {
                                    startRestTimer(seconds: item.rest, label: exercise.name)
                                    fireLightHaptic()
                                } label: {
                                    HStack(spacing: 3) {
                                        Image(systemName: "timer")
                                            .font(.system(size: 9.5, weight: .semibold))
                                        Text("\(item.rest)s")
                                            .font(.caption2.weight(.semibold))
                                    }
                                    .foregroundStyle(Theme.mint)
                                }
                                .buttonStyle(.plain)
                                Text("·")
                                    .font(.caption2)
                                    .foregroundStyle(Theme.textTertiary)
                            }
                            Text(exercise.primaryMuscles.map { TrainingFormat.muscle($0) }.sorted().prefix(2).joined(separator: ", "))
                                .font(.caption2)
                                .foregroundStyle(Theme.textSecondary)
                                .lineLimit(1)
                        }
                    }
                }
            }
            .buttonStyle(.plain)

            Spacer(minLength: 4)

            Menu {
                Button("Demo, Form & History", systemImage: "figure.strengthtraining.traditional") {
                    demoExercise = exercise
                }
                Button(item.note.isEmpty ? "Add Exercise Note" : "Edit Exercise Note", systemImage: "note.text") {
                    draftNoteText = item.note
                    editingNoteExerciseID = item.exerciseID
                }
                if !prevSets.isEmpty {
                    Button("Prefill All from Last Session", systemImage: "clock.arrow.circlepath") {
                        for idx in 0..<item.sets {
                            let prev = prevSets.indices.contains(idx) ? prevSets[idx] : prevSets.last!
                            let key = "\(item.exerciseID)-\(idx)"
                            if exercise.tracking == .loadReps {
                                draftWeight[key] = metric ? prev.kg : ((prev.kg / 0.45359237) * 2).rounded() / 2
                            }
                            draftReps[key] = exercise.tracking == .time ? prev.seconds : prev.reps
                        }
                        fireMediumHaptic()
                    }
                }
                if exercise.tracking == .loadReps && loggedSets.isEmpty {
                    Button("Add 2 Warm-Up Sets (50% / 75%)", systemImage: "flame") {
                        addWarmupSets(for: item)
                    }
                }
                if exercise.tracking == .loadReps {
                    Button("Barbell Plate Calculator", systemImage: "circle.grid.cross") {
                        plateCalcWeight = metric ? item.kg : (item.kg / 0.45359237).rounded()
                        showingPlateCalc = true
                    }
                }
                Menu("Rest Timer (\(item.rest)s)") {
                    ForEach([30, 45, 60, 90, 120, 150, 180], id: \.self) { sec in
                        Button {
                            store.update { data in
                                if let i = data.training.active?.items.firstIndex(where: { $0.exerciseID == item.exerciseID }) {
                                    data.training.active?.items[i].rest = sec
                                }
                            }
                        } label: {
                            if item.rest == sec { Label("\(sec)s", systemImage: "checkmark") }
                            else { Text("\(sec)s") }
                        }
                    }
                }
                if canLinkSuperset {
                    Button(isSupersetLeader ? "Unlink Superset" : "Superset with Next Exercise", systemImage: "link") {
                        if isSupersetLeader {
                            supersetLeaders.remove(item.exerciseID)
                        } else {
                            supersetLeaders.insert(item.exerciseID)
                        }
                        fireLightHaptic()
                    }
                }
                if exIndex > 0 {
                    Button("Move Exercise Up", systemImage: "arrow.up") {
                        store.update { _ = $0.training.moveActiveExercise(from: exIndex, to: exIndex - 1) }
                        fireLightHaptic()
                    }
                }
                if exIndex + 1 < workout.items.count {
                    Button("Move Exercise Down", systemImage: "arrow.down") {
                        store.update { _ = $0.training.moveActiveExercise(from: exIndex, to: exIndex + 1) }
                        fireLightHaptic()
                    }
                }
                if item.sets > max(1, loggedSets.count) {
                    Button("Remove Last Set (-1)", systemImage: "minus.circle") {
                        store.update { _ = $0.training.removeUnloggedSet(for: item.exerciseID) }
                        fireLightHaptic()
                    }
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
                        supersetLeaders.remove(item.exerciseID)
                        store.update { _ = $0.training.skipActiveExercise(item.exerciseID) }
                    }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Theme.subtleFill))
            }
        }
    }

    private func addWarmupSets(for item: TrainingPrescription) {
        let workingDisplay = metric ? max(20, item.kg) : max(45, ((item.kg / 0.45359237) / 5).rounded() * 5)
        let w1 = metric ? ((workingDisplay * 0.5) / 2.5).rounded() * 2.5 : ((workingDisplay * 0.5) / 5).rounded() * 5
        let w2 = metric ? ((workingDisplay * 0.75) / 2.5).rounded() * 2.5 : ((workingDisplay * 0.75) / 5).rounded() * 5
        let prevCount = item.sets
        store.update { data in
            if let i = data.training.active?.items.firstIndex(where: { $0.exerciseID == item.exerciseID }) {
                data.training.active?.items[i].sets += 2
            }
        }
        // Shift existing working drafts down by 2 rows
        for idx in stride(from: prevCount - 1, through: 0, by: -1) {
            let oldKey = "\(item.exerciseID)-\(idx)"
            let newKey = "\(item.exerciseID)-\(idx + 2)"
            draftWeight[newKey] = draftWeight[oldKey] ?? workingDisplay
            draftReps[newKey] = draftReps[oldKey] ?? max(1, item.reps)
            setTypes[newKey] = setTypes[oldKey] ?? .working
        }
        draftWeight["\(item.exerciseID)-0"] = max(metric ? 10 : 20, w1)
        draftReps["\(item.exerciseID)-0"] = 8
        setTypes["\(item.exerciseID)-0"] = .warmup

        draftWeight["\(item.exerciseID)-1"] = max(metric ? 15 : 30, w2)
        draftReps["\(item.exerciseID)-1"] = 5
        setTypes["\(item.exerciseID)-1"] = .warmup
        fireMediumHaptic()
    }

    private func setRow(
        idx: Int,
        item: TrainingPrescription,
        exercise: TrainingExercise,
        loggedSets: [TrainingSet],
        prevSet: TrainingSet?,
        state: TrainingState,
        skipRestForSuperset: Bool = false,
        partnerExerciseID: String? = nil,
        isCurrentSet: Bool = false
    ) -> some View {
        let isDone = idx < loggedSets.count
        let loggedSet = isDone ? loggedSets[idx] : nil
        let isPR = loggedSet.map { state.isRecord($0) } ?? false
        let key = "\(item.exerciseID)-\(idx)"
        let kind = setTypes[key] ?? .working

        let baseKg = loggedSets.last?.kg ?? (item.kg > 0 ? item.kg : (prevSet?.kg ?? 0))
        let defaultWeight = metric ? baseKg : ((baseKg / 0.45359237) / 2.5).rounded() * 2.5
        let shownWeight = loggedSet.map { metric ? $0.kg : (($0.kg / 0.45359237) * 2).rounded() / 2 }
            ?? (draftWeight[key] ?? defaultWeight)

        let baseReps = loggedSets.last?.reps ?? (item.reps > 0 ? item.reps : (prevSet?.reps ?? 10))
        let baseSec = loggedSets.last?.seconds ?? (item.seconds > 0 ? item.seconds : (prevSet?.seconds ?? 30))
        let shownReps = loggedSet.map { exercise.tracking == .time ? $0.seconds : $0.reps }
            ?? (draftReps[key] ?? (exercise.tracking == .time ? max(10, baseSec) : max(1, baseReps)))

        return HStack(spacing: 6) {
            setBadgeButton(key: key, idx: idx, kind: kind, isDone: isDone, isPR: isPR)

            previousCell(key: key, prevSet: prevSet, exercise: exercise, isDone: isDone)

            if exercise.tracking == .loadReps {
                weightControls(key: key, exerciseName: exercise.name, isDone: isDone, shownWeight: shownWeight)
                    .frame(maxWidth: .infinity)
            }

            repControls(key: key, exerciseName: exercise.name, isDone: isDone, isTimed: exercise.tracking == .time, shownReps: shownReps)
                .frame(maxWidth: .infinity)

            Button {
                if let existing = loggedSet {
                    store.update { _ = $0.training.removeLoggedSet(existing.id) }
                    fireLightHaptic()
                } else {
                    let kg = exercise.tracking == .loadReps ? (metric ? shownWeight : shownWeight * 0.45359237) : 0
                    let repsVal = exercise.tracking == .time ? 0 : shownReps
                    let secVal = exercise.tracking == .time ? shownReps : 0
                    let effortVal = kind == .warmup ? 4 : (kind == .failure ? 10 : 7)
                    var ok = false
                    var hitPR = false
                    store.update { data in
                        if data.training.active?.pausedAt != nil {
                            data.training.togglePause()
                        }
                        ok = data.training.log(
                            exerciseID: item.exerciseID,
                            reps: repsVal,
                            kg: kg,
                            seconds: secVal,
                            meters: 0,
                            effort: effortVal,
                            expectedCount: nil
                        )
                        if ok, let justLogged = data.training.active?.sets.last {
                            hitPR = data.training.isRecord(justLogged)
                        }
                    }
                    if ok {
                        if hitPR {
                            AppSoundEngine.shared.play(.personalRecord, prefs: store.data.preferences.audioCoach)
                            fireSuccessHaptic()
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                prToast = "New PR · \(exercise.name)"
                            }
                        } else {
                            fireMediumHaptic()
                            onSetLogged(item.exerciseID)
                        }
                        if !skipRestForSuperset && item.rest > 0 {
                            startRestTimer(seconds: kind == .warmup ? max(30, item.rest / 2) : item.rest, label: exercise.name)
                        }
                        // Smoothly flow to Superset partner or next exercise when this block advances
                        if let partnerID = partnerExerciseID {
                            scrollTargetID = "ex-\(partnerID)"
                        } else if loggedSets.count + 1 >= item.sets {
                            if let curIdx = workout.items.firstIndex(where: { $0.exerciseID == item.exerciseID }),
                               curIdx + 1 < workout.items.count {
                                scrollTargetID = "ex-\(workout.items[curIdx + 1].exerciseID)"
                            }
                        }
                    }
                }
            } label: {
                Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(isDone ? Theme.mint : (isCurrentSet ? Theme.mint.opacity(0.85) : Theme.textTertiary))
            }
            .buttonStyle(.plain)
            .frame(width: 38, alignment: .trailing)
            .accessibilityLabel(isDone ? "Undo set \(idx + 1)" : "Complete set \(idx + 1)")
        }
        .padding(.vertical, 7)
        .padding(.horizontal, 6)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(isDone ? Theme.mint.opacity(0.11) : (isCurrentSet ? Theme.mintTint.opacity(0.65) : Theme.subtleFill))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(isCurrentSet && !isDone ? Theme.mint.opacity(0.45) : Color.clear, lineWidth: 1)
                )
        )
    }

    private func setBadgeButton(key: String, idx: Int, kind: SetKind, isDone: Bool, isPR: Bool) -> some View {
        let badgeLabel: String = {
            switch kind {
            case .working: return "\(idx + 1)"
            case .warmup: return "W"
            case .drop: return "D"
            case .failure: return "F"
            }
        }()
        let badgeColor: Color = {
            switch kind {
            case .working: return isDone ? Theme.mint : Theme.textSecondary
            case .warmup: return Color.orange
            case .drop: return Color.purple
            case .failure: return Color.red
            }
        }()
        return Button {
            guard !isDone else { return }
            setTypes[key] = kind.next()
            fireLightHaptic()
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(badgeColor.opacity(kind == .working ? 0.12 : 0.22))
                    .frame(width: 28, height: 26)
                Text(isPR ? "PR" : badgeLabel)
                    .font(.system(size: isPR ? 9.5 : 12, weight: .bold).monospacedDigit())
                    .foregroundStyle(isPR ? Theme.onAccent : badgeColor)
            }
            .background(isPR ? RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.mint) : nil)
        }
        .buttonStyle(.plain)
        .frame(width: 30, alignment: .leading)
    }

    private func previousCell(key: String, prevSet: TrainingSet?, exercise: TrainingExercise, isDone: Bool) -> some View {
        let prevText: String = {
            guard let prev = prevSet else { return "—" }
            if exercise.tracking == .time { return "\(prev.seconds)s" }
            if exercise.tracking == .loadReps && prev.kg > 0 {
                let w = metric ? prev.kg : ((prev.kg / 0.45359237) * 2).rounded() / 2
                return "\(w.formatted(.number.precision(.fractionLength(0...1))))×\(prev.reps)"
            }
            return "\(prev.reps) reps"
        }()

        return Button {
            guard !isDone, let prev = prevSet else { return }
            if exercise.tracking == .loadReps {
                let w = metric ? prev.kg : ((prev.kg / 0.45359237) * 2).rounded() / 2
                draftWeight[key] = w
            }
            draftReps[key] = exercise.tracking == .time ? prev.seconds : prev.reps
            fireLightHaptic()
        } label: {
            Text(prevText)
                .font(.caption2.weight(.medium).monospacedDigit())
                .foregroundStyle(prevSet != nil ? Theme.textSecondary : Theme.textTertiary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: 66, alignment: .center)
        }
        .buttonStyle(.plain)
    }

    private func weightControls(key: String, exerciseName: String, isDone: Bool, shownWeight: Double) -> some View {
        Button {
            if isDone {
                plateCalcWeight = shownWeight
                showingPlateCalc = true
            } else {
                editingField = ActiveNumericEdit(key: key, title: "\(exerciseName) Weight", isWeight: true, isTimed: false, initialValue: shownWeight)
            }
        } label: {
            Text(shownWeight.formatted(.number.precision(.fractionLength(0...1))))
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(Theme.textPrimary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(isDone ? Color.clear : Theme.subtleFill)
                )
        }
        .buttonStyle(.plain)
    }

    private func repControls(key: String, exerciseName: String, isDone: Bool, isTimed: Bool, shownReps: Int) -> some View {
        Button {
            guard !isDone else { return }
            editingField = ActiveNumericEdit(key: key, title: "\(exerciseName) \(isTimed ? "Seconds" : "Reps")", isWeight: false, isTimed: isTimed, initialValue: Double(shownReps))
        } label: {
            Text("\(shownReps)")
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(Theme.textPrimary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(isDone ? Color.clear : Theme.subtleFill)
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Floating Rest Timer

    private var floatingRestBar: some View {
        let progress = restTotal > 0 ? min(1, max(0, Double(restTotal - restRemaining) / Double(restTotal))) : 0
        return HStack(spacing: 10) {
            ZStack {
                Circle()
                    .stroke(Theme.border, lineWidth: 3.5)
                    .frame(width: 36, height: 36)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(Theme.mint, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 36, height: 36)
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
                adjustRestTimer(by: -15)
                fireLightHaptic()
            } label: {
                Text("-15s")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Theme.subtleFill))
            }
            .buttonStyle(.plain)

            Button {
                adjustRestTimer(by: 15)
                fireLightHaptic()
            } label: {
                Text("+15s")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Theme.border))
            }
            .buttonStyle(.plain)

            Button {
                clearRestTimer()
                fireLightHaptic()
            } label: {
                Text("Skip")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.onAccent)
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
                .fill(Theme.surfaceElevated.opacity(0.97))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.mint.opacity(0.45), lineWidth: 1))
                .shadow(color: Color.black.opacity(0.28), radius: 14, y: 6)
        )
    }

    private func startRestTimer(seconds: Int, label: String) {
        let dur = max(10, seconds)
        let target = Date().addingTimeInterval(TimeInterval(dur))
        restTotal = dur
        restRemaining = dur
        restEndDate = target
        restLabel = label
        restRunning = true
        store.update { $0.training.active?.restUntil = target }
    }

    private func adjustRestTimer(by delta: Int) {
        guard restRunning, let end = restEndDate else { return }
        let now = Date()
        let currentLeft = max(0, Int(ceil(end.timeIntervalSince(now))))
        let nextLeft = max(5, min(600, currentLeft + delta))
        let newEnd = now.addingTimeInterval(TimeInterval(nextLeft))
        restEndDate = newEnd
        restRemaining = nextLeft
        restTotal = max(restTotal, nextLeft)
        store.update { $0.training.active?.restUntil = newEnd }
    }

    private func clearRestTimer() {
        restRunning = false
        restRemaining = 0
        restEndDate = nil
        store.update { $0.training.active?.restUntil = nil }
    }

    private func syncWallClockRest(now: Date) {
        guard restRunning, let end = restEndDate else { return }
        let left = max(0, Int(ceil(end.timeIntervalSince(now))))
        if left != restRemaining {
            let prev = restRemaining
            restRemaining = left
            if left > 0 && left <= 3 && left < prev {
                AppSoundEngine.shared.play(.countdownTick, prefs: store.data.preferences.audioCoach)
            }
        }
        if left <= 0 {
            clearRestTimer()
            AppSoundEngine.shared.play(.recoveryEnd, prefs: store.data.preferences.audioCoach)
            fireSuccessHaptic()
        }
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

    private var parsedValue: Double {
        let minVal: Double = isWeight ? 0 : 1
        return max(minVal, Double(textValue) ?? initialValue)
    }

    private var quickDeltas: [Double] {
        if isWeight {
            return metric ? [-10, -5, -2.5, 2.5, 5, 10] : [-20, -10, -5, 5, 10, 20]
        }
        return [-5, -2, -1, 1, 2, 5]
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                valueInputRow
                deltaChipsRow
                if let onOpenPlates {
                    Button {
                        onOpenPlates(parsedValue)
                    } label: {
                        Label("Barbell Plate Calculator", systemImage: "circle.grid.cross")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.mint)
                    }
                    .buttonStyle(.plain)
                }
                applyButton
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

    private var valueInputRow: some View {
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
    }

    private var deltaChipsRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(quickDeltas, id: \.self) { delta in
                    deltaChip(delta)
                }
            }
            .padding(.horizontal, 18)
        }
    }

    private func deltaChip(_ delta: Double) -> some View {
        let minVal: Double = isWeight ? 0 : 1
        let isPositive = delta > 0
        let sign = isPositive ? "+" : ""
        return Button {
            let next = max(minVal, parsedValue + delta)
            textValue = formatNumber(next)
        } label: {
            Text("\(sign)\(formatNumber(delta))")
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(isPositive ? Theme.mint : Theme.textSecondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Capsule().fill(isPositive ? Theme.mintTint : Theme.subtleFill))
        }
        .buttonStyle(.plain)
    }

    private var applyButton: some View {
        Button {
            onSave(parsedValue)
        } label: {
            Text("Apply \(formatNumber(parsedValue)) \(unit)")
                .font(.headline.weight(.bold))
                .foregroundStyle(Theme.onAccent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Capsule().fill(Theme.mint))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 20)
    }

    private func formatNumber(_ v: Double) -> String {
        v.formatted(.number.precision(.fractionLength(0...1)))
    }
}

// MARK: - Quick Exercise Demo Sheet (Inside Active Workout)

private struct QuickExerciseDemoSheet: View {
    @Environment(\.dismiss) private var dismiss
    let exercise: TrainingExercise
    let training: TrainingState
    let metric: Bool

    var body: some View {
        let est1RM = training.estimatedOneRepMaxKg(for: exercise.id)
        let best = training.bestSet(for: exercise.id)
        let recent = training.recentExerciseHistory(for: exercise.id, limit: 3)

        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    TrainingDemo(exercise: exercise, showControls: true, frameless: true, canvasHeight: 240)
                        .frame(maxWidth: .infinity)

                    if est1RM != nil || best != nil {
                        HStack(spacing: 10) {
                            if let orm = est1RM {
                                let val = metric ? orm : (orm / 0.45359237)
                                statCard(title: "EST. 1RM", value: "\(Int(val.rounded())) \(metric ? "kg" : "lb")")
                            }
                            if let best {
                                statCard(title: "BEST SET", value: TrainingFormat.result(best, metric: metric))
                            }
                        }
                    }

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
                        let steps = exercise.instructions
                            .split(separator: ".")
                            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                            .filter { !$0.isEmpty }
                        ForEach(Array(steps.enumerated()), id: \.offset) { i, step in
                            HStack(alignment: .top, spacing: 10) {
                                Text("\(i + 1)")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(Theme.onAccent)
                                    .frame(width: 22, height: 22)
                                    .background(Circle().fill(Theme.mint))
                                Text("\(step).")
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
                    if !recent.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("RECENT HISTORY")
                                .font(.caption2.weight(.bold))
                                .tracking(0.9)
                                .foregroundStyle(Theme.mint)
                            ForEach(Array(recent.enumerated()), id: \.offset) { _, entry in
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(entry.date.formatted(.dateTime.month(.abbreviated).day().year()))
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(Theme.textPrimary)
                                    Text(entry.sets.map { TrainingFormat.result($0, metric: metric) }.joined(separator: "  ·  "))
                                        .font(.caption)
                                        .foregroundStyle(Theme.textSecondary)
                                }
                            }
                        }
                        .padding(16)
                        .glassCard(cornerRadius: 18)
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

    private func statCard(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 9.5, weight: .bold))
                .tracking(0.8)
                .foregroundStyle(Theme.mint)
            Text(value)
                .font(.headline.weight(.bold).monospacedDigit())
                .foregroundStyle(Theme.textPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .glassCard(cornerRadius: 14, highlighted: true)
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
