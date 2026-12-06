import Foundation

/// Pure deterministic state machine driving the immersive guided workout experience.
/// Never auto-records repetition sets as completed without explicit user confirmation.
public enum GuidedPhase: Equatable {
    case prepare(secondsLeft: Int, total: Int)
    case activeTimed(secondsLeft: Int, total: Int)
    case activeReps(targetReps: Int, pacedRep: Int, elapsedSeconds: Double, cadenceSeconds: Double)
    case recovery(secondsLeft: Int, total: Int, nextExerciseIndex: Int, nextSetNumber: Int)
    case completed
}

public enum GuidedCue: Equatable {
    case workoutIntro(title: String, exerciseCount: Int)
    case prepare(exerciseName: String, targetDescription: String, techniqueReminder: String?, isNewExercise: Bool)
    case countdown(Int)
    case begin
    case repCount(Int)
    case timeRemaining(Int)
    case setComplete
    case recovery(seconds: Int, nextExerciseName: String?)
    case workoutComplete
}

public struct GuidedTickResult: Equatable {
    public var cues: [GuidedCue] = []
    public var timedSetCompleted = false
    public init(cues: [GuidedCue] = [], timedSetCompleted: Bool = false) {
        self.cues = cues
        self.timedSetCompleted = timedSetCompleted
    }
}

public struct GuidedWorkoutMachine: Equatable {
    public var exerciseIndex: Int = 0
    public var setNumber: Int = 1 // 1-based set index within current exercise
    public var phase: GuidedPhase = .prepare(secondsLeft: 5, total: 5)
    public var isPaused: Bool = false
    public var repPacingEnabled: Bool = true
    public var selfPacedMode: Bool = false
    public var repCadenceSeconds: Double = 3.0
    public var setupEquipmentNote: String? = nil

    private var fractionalAccumulator: Double = 0
    private var announcedTenSeconds = false
    private var announcedHalfway = false
    private var announcedCountdown = Set<Int>()
    private var announcedIntro = false

    public init(repPacingEnabled: Bool = true, repCadenceSeconds: Double = 3.0) {
        self.repPacingEnabled = repPacingEnabled
        self.repCadenceSeconds = max(1.5, min(6.0, repCadenceSeconds))
    }

    public mutating func syncOrRestore(workout: TrainingWorkout, training: TrainingState, prepareSeconds: Int = 5) -> [GuidedCue] {
        guard !workout.items.isEmpty else {
            phase = .completed
            return []
        }
        isPaused = workout.pausedAt != nil

        // Locate the first exercise with remaining unconfirmed sets
        if let firstIncomplete = workout.items.firstIndex(where: { item in
            let done = workout.sets.filter { $0.exerciseID == item.exerciseID }.count
            return done < item.sets
        }) {
            exerciseIndex = firstIncomplete
            let item = workout.items[firstIncomplete]
            let done = workout.sets.filter { $0.exerciseID == item.exerciseID }.count
            setNumber = done + 1
            let prep = max(3, prepareSeconds)
            phase = .prepare(secondsLeft: prep, total: prep)
            resetTickFlags()

            var cues: [GuidedCue] = []
            if !announcedIntro && workout.sets.isEmpty {
                announcedIntro = true
                cues.append(.workoutIntro(title: workout.title, exerciseCount: workout.items.count))
            }
            if let ex = training.exercise(id: item.exerciseID) {
                cues.append(.prepare(
                    exerciseName: ex.name,
                    targetDescription: Self.targetSpeech(item: item, tracking: ex.tracking),
                    techniqueReminder: ex.mistake,
                    isNewExercise: done == 0
                ))
            }
            return cues
        } else {
            phase = .completed
            return []
        }
    }

    public func currentItem(in workout: TrainingWorkout) -> TrainingPrescription? {
        guard workout.items.indices.contains(exerciseIndex) else { return nil }
        return workout.items[exerciseIndex]
    }

    public func upcomingItem(in workout: TrainingWorkout) -> (item: TrainingPrescription, setNumber: Int)? {
        if case .recovery(_, _, let nextEx, let nextSet) = phase, workout.items.indices.contains(nextEx) {
            return (workout.items[nextEx], nextSet)
        }
        guard let current = currentItem(in: workout) else { return nil }
        if setNumber < current.sets {
            return (current, setNumber + 1)
        }
        let nextIdx = exerciseIndex + 1
        if workout.items.indices.contains(nextIdx) {
            return (workout.items[nextIdx], 1)
        }
        return nil
    }

    public func currentPhaseProgress() -> Double {
        switch phase {
        case .prepare(let left, let total):
            return total > 0 ? min(1, max(0, Double(total - left) / Double(total))) : 1
        case .activeTimed(let left, let total):
            return total > 0 ? min(1, max(0, Double(total - left) / Double(total))) : 1
        case .activeReps(let target, let paced, _, _):
            return target > 0 ? min(1, max(0, Double(paced) / Double(target))) : 0
        case .recovery(let left, let total, _, _):
            return total > 0 ? min(1, max(0, Double(total - left) / Double(total))) : 1
        case .completed:
            return 1
        }
    }

    public mutating func tick(deltaSeconds: Double, workout: TrainingWorkout, training: TrainingState) -> GuidedTickResult {
        guard !isPaused, deltaSeconds > 0, let item = currentItem(in: workout), let ex = training.exercise(id: item.exerciseID) else {
            return GuidedTickResult()
        }
        var result = GuidedTickResult()

        switch phase {
        case .prepare(let left, let total):
            fractionalAccumulator += deltaSeconds
            var remaining = left
            while fractionalAccumulator >= 1.0 && remaining > 0 {
                fractionalAccumulator -= 1.0
                remaining -= 1
                if (1...3).contains(remaining) && announcedCountdown.insert(remaining).inserted {
                    result.cues.append(.countdown(remaining))
                }
            }
            if remaining <= 0 {
                result.cues.append(.begin)
                enterActivePhase(for: item, exercise: ex)
            } else {
                phase = .prepare(secondsLeft: remaining, total: total)
            }

        case .activeTimed(let left, let total):
            fractionalAccumulator += deltaSeconds
            var remaining = left
            while fractionalAccumulator >= 1.0 && remaining > 0 {
                fractionalAccumulator -= 1.0
                remaining -= 1
                if remaining == 10 && total >= 20 && !announcedTenSeconds {
                    announcedTenSeconds = true
                    result.cues.append(.timeRemaining(10))
                } else if total >= 30 && remaining == total / 2 && !announcedHalfway {
                    announcedHalfway = true
                    result.cues.append(.timeRemaining(remaining))
                }
                if (1...3).contains(remaining) && announcedCountdown.insert(remaining).inserted {
                    result.cues.append(.countdown(remaining))
                }
            }
            if remaining <= 0 {
                phase = .activeTimed(secondsLeft: 0, total: total)
                result.cues.append(.setComplete)
                result.timedSetCompleted = true
            } else {
                phase = .activeTimed(secondsLeft: remaining, total: total)
            }

        case .activeReps(let target, let paced, let elapsed, let cadence):
            let newElapsed = elapsed + deltaSeconds
            var newPaced = paced
            if repPacingEnabled && !selfPacedMode && target > 0 && newPaced < target {
                let expected = min(target, Int(floor(newElapsed / cadence)))
                if expected > newPaced {
                    newPaced = expected
                    result.cues.append(.repCount(newPaced))
                }
            }
            phase = .activeReps(targetReps: target, pacedRep: newPaced, elapsedSeconds: newElapsed, cadenceSeconds: cadence)

        case .recovery(let left, let total, let nextExIdx, let nextSet):
            fractionalAccumulator += deltaSeconds
            var remaining = left
            while fractionalAccumulator >= 1.0 && remaining > 0 {
                fractionalAccumulator -= 1.0
                remaining -= 1
                if remaining == 10 && total >= 25 && !announcedTenSeconds {
                    announcedTenSeconds = true
                    result.cues.append(.timeRemaining(10))
                }
                if (1...3).contains(remaining) && announcedCountdown.insert(remaining).inserted {
                    result.cues.append(.countdown(remaining))
                }
            }
            if remaining <= 0 {
                exerciseIndex = nextExIdx
                setNumber = nextSet
                if let nextItem = currentItem(in: workout), let nextEx = training.exercise(id: nextItem.exerciseID) {
                    result.cues.append(.begin)
                    enterActivePhase(for: nextItem, exercise: nextEx)
                } else {
                    phase = .completed
                    result.cues.append(.workoutComplete)
                }
            } else {
                phase = .recovery(secondsLeft: remaining, total: total, nextExerciseIndex: nextExIdx, nextSetNumber: nextSet)
            }

        case .completed:
            break
        }

        return result
    }

    public mutating func advanceAfterSetLogged(workout: TrainingWorkout, training: TrainingState, prepareSeconds: Int = 5) -> [GuidedCue] {
        guard let current = currentItem(in: workout) else {
            phase = .completed
            return [.workoutComplete]
        }
        let loggedForCurrent = workout.sets.filter { $0.exerciseID == current.exerciseID }.count
        let nextTarget: (exIdx: Int, setNum: Int, isNewExercise: Bool)?
        if loggedForCurrent < current.sets {
            nextTarget = (exerciseIndex, loggedForCurrent + 1, false)
        } else if let nextIdx = workout.items.indices.first(where: { idx in
            idx > exerciseIndex && workout.sets.filter { $0.exerciseID == workout.items[idx].exerciseID }.count < workout.items[idx].sets
        }) {
            let done = workout.sets.filter { $0.exerciseID == workout.items[nextIdx].exerciseID }.count
            nextTarget = (nextIdx, done + 1, true)
        } else if let wrapIdx = workout.items.indices.first(where: { idx in
            workout.sets.filter { $0.exerciseID == workout.items[idx].exerciseID }.count < workout.items[idx].sets
        }) {
            let done = workout.sets.filter { $0.exerciseID == workout.items[wrapIdx].exerciseID }.count
            nextTarget = (wrapIdx, done + 1, true)
        } else {
            nextTarget = nil
        }

        guard let target = nextTarget else {
            phase = .completed
            return [.workoutComplete]
        }

        let rest = current.rest
        let nextItem = workout.items[target.exIdx]
        let nextExercise = training.exercise(id: nextItem.exerciseID)
        resetTickFlags()

        if rest > 0 {
            if target.isNewExercise, let nextExercise, !nextExercise.equipment.isEmpty,
               training.exercise(id: current.exerciseID)?.equipment != nextExercise.equipment {
                setupEquipmentNote = "Set up: " + nextExercise.equipment.map(\.rawValue).sorted().joined(separator: ", ")
            } else {
                setupEquipmentNote = nil
            }
            phase = .recovery(secondsLeft: rest, total: rest, nextExerciseIndex: target.exIdx, nextSetNumber: target.setNum)
            return [.recovery(seconds: rest, nextExerciseName: target.isNewExercise ? nextExercise?.name : nil)]
        } else {
            exerciseIndex = target.exIdx
            setNumber = target.setNum
            let prep = max(3, prepareSeconds)
            phase = .prepare(secondsLeft: prep, total: prep)
            if let nextExercise {
                return [.prepare(
                    exerciseName: nextExercise.name,
                    targetDescription: Self.targetSpeech(item: nextItem, tracking: nextExercise.tracking),
                    techniqueReminder: target.isNewExercise ? nextExercise.mistake : nil,
                    isNewExercise: target.isNewExercise
                )]
            }
            return []
        }
    }

    public mutating func extendRecovery(by extraSeconds: Int) {
        guard case .recovery(let left, let total, let nextEx, let nextSet) = phase, extraSeconds != 0 else { return }
        let updatedLeft = max(5, min(600, left + extraSeconds))
        phase = .recovery(secondsLeft: updatedLeft, total: max(total, updatedLeft), nextExerciseIndex: nextEx, nextSetNumber: nextSet)
        if updatedLeft > 10 { announcedTenSeconds = false }
        if updatedLeft > 3 { announcedCountdown.removeAll() }
    }

    public mutating func skipRecovery(workout: TrainingWorkout, training: TrainingState) -> [GuidedCue] {
        guard case .recovery(_, _, let nextEx, let nextSet) = phase else { return [] }
        exerciseIndex = nextEx
        setNumber = nextSet
        guard let item = currentItem(in: workout), let ex = training.exercise(id: item.exerciseID) else {
            phase = .completed
            return [.workoutComplete]
        }
        enterActivePhase(for: item, exercise: ex)
        return [.begin]
    }

    public mutating func startImmediately(workout: TrainingWorkout, training: TrainingState) -> [GuidedCue] {
        guard case .prepare = phase, let item = currentItem(in: workout), let ex = training.exercise(id: item.exerciseID) else { return [] }
        enterActivePhase(for: item, exercise: ex)
        return [.begin]
    }

    public mutating func jump(toExercise index: Int, workout: TrainingWorkout, training: TrainingState, prepareSeconds: Int = 5) -> [GuidedCue] {
        guard workout.items.indices.contains(index) else { return [] }
        exerciseIndex = index
        let item = workout.items[index]
        let done = workout.sets.filter { $0.exerciseID == item.exerciseID }.count
        setNumber = min(item.sets, done + 1)
        let prep = max(3, prepareSeconds)
        phase = .prepare(secondsLeft: prep, total: prep)
        resetTickFlags()
        if let ex = training.exercise(id: item.exerciseID) {
            return [.prepare(
                exerciseName: ex.name,
                targetDescription: Self.targetSpeech(item: item, tracking: ex.tracking),
                techniqueReminder: ex.mistake,
                isNewExercise: true
            )]
        }
        return []
    }

    private mutating func enterActivePhase(for item: TrainingPrescription, exercise: TrainingExercise) {
        resetTickFlags()
        setupEquipmentNote = nil
        if exercise.tracking == .time || exercise.tracking == .distanceTime || item.seconds > 0 {
            let duration = max(10, item.seconds)
            phase = .activeTimed(secondsLeft: duration, total: duration)
        } else {
            let reps = max(1, item.reps)
            // Loaded strength lifts always default to self-paced athlete mode (users can opt into tempo pacing).
            // Bodyweight/conditioning exercises respect the user's guided rep pacing preference.
            selfPacedMode = exercise.tracking == .loadReps || !repPacingEnabled
            phase = .activeReps(targetReps: reps, pacedRep: 0, elapsedSeconds: 0, cadenceSeconds: repCadenceSeconds)
        }
    }

    private mutating func resetTickFlags() {
        fractionalAccumulator = 0
        announcedTenSeconds = false
        announcedHalfway = false
        announcedCountdown.removeAll()
    }

    public static func targetSpeech(item: TrainingPrescription, tracking: TrainingTracking) -> String {
        if tracking == .time || tracking == .distanceTime || item.seconds > 0 {
            let sec = max(10, item.seconds)
            if sec >= 60 && sec % 60 == 0 {
                let m = sec / 60
                return "\(m) \(m == 1 ? "minute" : "minutes")"
            }
            return "\(sec) seconds"
        }
        let r = max(1, item.reps)
        return "\(r) \(r == 1 ? "repetition" : "repetitions")"
    }
}

/// Deterministic vertical-acceleration repetition cycle detector for optional sensor-assisted counting.
/// Uses exponential smoothing, dual-threshold hysteresis, and a refractory window to reject jitter.
/// Detected counts are advisory only and never auto-logged without explicit user confirmation.
public struct MotionRepDetector: Equatable {
    private enum CycleState: Equatable {
        case neutral
        case troughReached
        case peakReached
    }

    public private(set) var detectedReps: Int = 0
    public var thresholdG: Double
    public var minCycleSeconds: Double

    private var filteredG: Double = 0
    private var state: CycleState = .neutral
    private var lastRepTimestamp: Double = -100
    private var hasInitialSample = false

    public init(thresholdG: Double = 0.22, minCycleSeconds: Double = 1.1) {
        self.thresholdG = max(0.08, thresholdG)
        self.minCycleSeconds = max(0.5, minCycleSeconds)
    }

    public mutating func reset() {
        detectedReps = 0
        filteredG = 0
        state = .neutral
        lastRepTimestamp = -100
        hasInitialSample = false
    }

    @discardableResult
    public mutating func process(verticalG: Double, timestamp: Double) -> Bool {
        guard verticalG.isFinite, timestamp.isFinite else { return false }
        if !hasInitialSample {
            filteredG = verticalG
            hasInitialSample = true
            return false
        }
        filteredG = 0.28 * verticalG + 0.72 * filteredG

        switch state {
        case .neutral:
            if filteredG <= -thresholdG {
                state = .troughReached
            }
            return false
        case .troughReached:
            if filteredG >= thresholdG {
                state = .peakReached
            }
            return false
        case .peakReached:
            if abs(filteredG) < thresholdG * 0.45 {
                state = .neutral
                if timestamp - lastRepTimestamp >= minCycleSeconds {
                    lastRepTimestamp = timestamp
                    detectedReps += 1
                    return true
                }
            }
            return false
        }
    }
}
