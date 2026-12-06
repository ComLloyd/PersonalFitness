import Foundation

public extension TrainingState {
    @discardableResult
    mutating func addCustom(_ e: TrainingExercise) -> Bool {
        guard exercise(id: e.id) == nil, !e.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !e.instructions.isEmpty, !e.primaryMuscles.isEmpty, !e.muscles.isEmpty,
              e.primaryMuscles.isSubset(of: Set(e.muscles.keys)), Set(e.muscles.keys).isSubset(of: TrainingLibrary.muscleIDs),
              e.muscles.values.allSatisfy({ $0.isFinite && $0 > 0 }),
              abs(e.muscles.values.reduce(0,+) - 1) < 0.001 else { return false }
        customExercises.append(e)
        return true
    }

    /// Returns true if an unfinished active workout was started on a prior calendar day.
    func isStaleActive(asOf now: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard let active else { return false }
        return !calendar.isDate(active.startedAt, inSameDayAs: now)
    }

    /// Starts ANY planned or projected workout day immediately, regardless of whether it is scheduled for today.
    /// Optionally scales sets/reps/duration via `preset` and clears stale unfinished sessions from previous days.
    @discardableResult
    mutating func startDay(
        _ day: TrainingPlanDay,
        preset: LiveIntensityPreset = .normal,
        forceReplaceActive: Bool = false,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> Bool {
        if active != nil {
            if forceReplaceActive || (isStaleActive(asOf: now, calendar: calendar) && active?.sets.isEmpty == true) {
                active = nil
            } else {
                return false
            }
        }
        let validItems = day.items.filter { item in exercise(id: item.exerciseID) != nil }
        guard !validItems.isEmpty else { return false }
        let scaled = validItems.map { scalePrescription($0, preset: preset) }
        let planLink = calendar.isDate(day.date, inSameDayAs: now) ? day.date : nil
        active = TrainingWorkout(title: day.title, startedAt: now, planDate: planLink, items: scaled)
        return true
    }

    /// Generates and immediately launches a real adaptive workout tailored to the user's equipment,
    /// restrictions, muscle recovery state, and requested focus/duration.
    @discardableResult
    mutating func startAdaptiveSession(
        focus: AdaptiveFocus,
        minutes: Int? = nil,
        preset: LiveIntensityPreset = .normal,
        forceReplaceActive: Bool = false,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> Bool {
        if active != nil {
            if forceReplaceActive || (isStaleActive(asOf: now, calendar: calendar) && active?.sets.isEmpty == true) {
                active = nil
            } else {
                return false
            }
        }
        let generated = buildAdaptiveDay(focus: focus, minutes: minutes ?? profile.maxMinutes, preset: preset, date: calendar.startOfDay(for: now), now: now, calendar: calendar)
        guard !generated.items.isEmpty else { return false }
        active = TrainingWorkout(title: generated.title, startedAt: now, planDate: nil, items: generated.items)
        return true
    }

    /// Live intra-workout adaptation: adjusts remaining sets of the current exercise based on just-confirmed effort.
    /// Returns a concise human-readable note when an adaptation occurs.
    @discardableResult
    mutating func adaptActiveAfterSet(exerciseID: String, effort: Int) -> String? {
        guard var workout = active,
              let idx = workout.items.firstIndex(where: { $0.exerciseID == exerciseID }),
              let ex = exercise(id: exerciseID) else { return nil }
        let done = workout.sets.filter { $0.exerciseID == exerciseID }.count
        guard done < workout.items[idx].sets else { return nil }

        var item = workout.items[idx]
        if effort <= 5 {
            // Felt easy -> gently step up next set challenge
            if ex.tracking == .loadReps && item.kg > 0 {
                item.kg = ((item.kg * 1.05) * 2).rounded() / 2
                item.rest = max(30, item.rest - 10)
                workout.items[idx] = item
                active = workout
                return "Easy effort · nudged next set load up slightly."
            } else if [.reps, .loadReps].contains(ex.tracking) {
                item.reps = min(30, item.reps + 2)
                item.rest = max(30, item.rest - 10)
                workout.items[idx] = item
                active = workout
                return "Easy effort · bumped next set to \(item.reps) reps."
            } else if item.seconds > 0 {
                item.seconds = min(180, item.seconds + 10)
                workout.items[idx] = item
                active = workout
                return "Easy effort · extended next hold to \(item.seconds)s."
            }
        } else if effort >= 9 {
            // Felt very hard -> protect form and recovery on next set
            if ex.tracking == .loadReps && item.kg > 0 {
                item.kg = max(0, ((item.kg * 0.925) * 2).rounded() / 2)
                item.rest = min(180, item.rest + 15)
                workout.items[idx] = item
                active = workout
                return "High effort · eased next set load and added +15s rest."
            } else if [.reps, .loadReps].contains(ex.tracking) {
                item.reps = max(4, item.reps - 2)
                item.rest = min(180, item.rest + 15)
                workout.items[idx] = item
                active = workout
                return "High effort · eased next set to \(item.reps) reps (+15s rest)."
            } else if item.seconds > 0 {
                item.seconds = max(15, item.seconds - 5)
                item.rest = min(180, item.rest + 15)
                workout.items[idx] = item
                active = workout
                return "High effort · trimmed next interval to \(item.seconds)s (+15s rest)."
            }
        }
        return nil
    }

    func scalePrescription(_ item: TrainingPrescription, preset: LiveIntensityPreset) -> TrainingPrescription {
        guard preset != .normal else { return item }
        var copy = item
        switch preset {
        case .lighter:
            copy.sets = max(1, item.sets - (item.sets >= 3 ? 1 : 0))
            if copy.reps > 0 { copy.reps = max(4, Int((Double(item.reps) * 0.85).rounded())) }
            if copy.seconds > 0 { copy.seconds = max(15, Int((Double(item.seconds) * 0.8).rounded())) }
            if copy.kg > 0 { copy.kg = ((item.kg * 0.9) * 2).rounded() / 2 }
            copy.rest = min(180, item.rest + 15)
        case .normal:
            break
        case .harder:
            copy.sets = min(6, item.sets + 1)
            if copy.reps > 0 { copy.reps = min(30, Int((Double(item.reps) * 1.15).rounded())) }
            if copy.seconds > 0 { copy.seconds = min(300, Int((Double(item.seconds) * 1.15).rounded())) }
            if copy.kg > 0 { copy.kg = ((item.kg * 1.05) * 2).rounded() / 2 }
            copy.rest = max(30, item.rest - 10)
        }
        return copy
    }

    @discardableResult
    mutating func startPlanned(on date: Date, now: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard active == nil, calendar.isDate(date, inSameDayAs: now),
              let day = plan.first(where: { $0.date == date }),
              !history.contains(where: { $0.planDate == date }),
              !day.items.isEmpty, day.items.allSatisfy({ item in exercise(id: item.exerciseID).map(eligible) == true })
        else { return false }
        active = TrainingWorkout(title: day.title, startedAt: now, planDate: date, items: day.items)
        return true
    }

    @discardableResult
    mutating func startEmptyWorkout(
        title: String = "Freestyle Workout",
        forceReplaceActive: Bool = false,
        now: Date = Date()
    ) -> Bool {
        if active != nil {
            if forceReplaceActive || isStaleActive(asOf: now) {
                active = nil
            } else {
                return false
            }
        }
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        active = TrainingWorkout(title: clean.isEmpty ? "Freestyle Workout" : clean, startedAt: now, planDate: nil, items: [], sets: [])
        return true
    }

    @discardableResult
    mutating func moveActiveExercise(from sourceIndex: Int, to destinationIndex: Int) -> Bool {
        guard var w = active,
              w.items.indices.contains(sourceIndex),
              w.items.indices.contains(destinationIndex),
              sourceIndex != destinationIndex else { return false }
        let moved = w.items.remove(at: sourceIndex)
        w.items.insert(moved, at: destinationIndex)
        active = w
        return true
    }

    @discardableResult
    mutating func removeUnloggedSet(for exerciseID: String) -> Bool {
        guard let i = active?.items.firstIndex(where: { $0.exerciseID == exerciseID }),
              let w = active else { return false }
        let loggedCount = w.sets.filter { $0.exerciseID == exerciseID }.count
        guard w.items[i].sets > max(1, loggedCount) else { return false }
        active?.items[i].sets -= 1
        return true
    }

    @discardableResult
    mutating func startManual(ids: [String], title: String = "Manual workout", now: Date = Date()) -> Bool {
        guard active == nil, !ids.isEmpty, ids.count <= 40, Set(ids).count == ids.count else { return false }
        let selected = ids.compactMap { exercise(id: $0) }
        guard selected.count == ids.count, selected.allSatisfy(eligible) else { return false }
        let items = selected.map { prescription(for: $0, goal: .general, easy: false, minutes: profile.maxMinutes, now: now) }
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        active = TrainingWorkout(title: name.isEmpty ? "Manual workout" : name, startedAt: now, items: items)
        return true
    }

    @discardableResult
    mutating func log(exerciseID: String, reps: Int, kg: Double, seconds: Int, meters: Double, effort: Int,
                      expectedCount: Int? = nil, now: Date = Date()) -> Bool {
        guard var workout = active, workout.pausedAt == nil, now >= workout.startedAt,
              let item = workout.items.first(where: { $0.exerciseID == exerciseID }),
              let e = exercise(id: exerciseID), (1...10).contains(effort) else { return false }
        let count = workout.sets.filter { $0.exerciseID == exerciseID }.count
        guard count < item.sets, expectedCount == nil || expectedCount == count else { return false }
        let set = TrainingSet(exerciseID: exerciseID, reps: reps, kg: kg, seconds: seconds, meters: meters,
                              effort: effort, completedAt: now)
        guard valid(set, for: e.tracking) else { return false }
        workout.sets.append(set)
        workout.restUntil = item.rest > 0 && workout.completedCount < workout.targetCount ? now.addingTimeInterval(Double(item.rest)) : nil
        active = workout
        return true
    }

    func valid(_ set: TrainingSet, for tracking: TrainingTracking) -> Bool {
        guard set.kg.isFinite, set.meters.isFinite, (1...10).contains(set.effort),
              (0...1000).contains(set.kg), (0...1000).contains(set.reps),
              (0...86400).contains(set.seconds), (0...1_000_000).contains(set.meters) else { return false }
        switch tracking {
        case .reps: return set.reps > 0 && set.kg == 0 && set.seconds == 0 && set.meters == 0
        case .loadReps: return set.reps > 0 && set.seconds == 0 && set.meters == 0
        case .time: return set.seconds > 0 && set.reps == 0 && set.kg == 0 && set.meters == 0
        case .distanceTime: return set.seconds > 0 && set.reps == 0 && set.kg == 0
        }
    }

    @discardableResult
    mutating func addSet(for exerciseID: String) -> Bool {
        guard let i = active?.items.firstIndex(where: { $0.exerciseID == exerciseID }),
              let count = active?.items[i].sets, count < 20, active?.pausedAt == nil else { return false }
        active?.items[i].sets += 1
        return true
    }

    @discardableResult
    mutating func removeLoggedSet(_ id: UUID) -> Bool {
        guard let i = active?.sets.firstIndex(where: { $0.id == id }) else { return false }
        active?.sets.remove(at: i)
        active?.restUntil = nil
        return true
    }

    @discardableResult
    mutating func substituteActive(_ exerciseID: String, with replacementID: String, now: Date = Date()) -> Bool {
        guard var workout = active, workout.pausedAt == nil,
              let i = workout.items.firstIndex(where: { $0.exerciseID == exerciseID }),
              !workout.sets.contains(where: { $0.exerciseID == exerciseID }),
              !workout.items.contains(where: { $0.exerciseID == replacementID }),
              let e = substitutions(for: exerciseID).first(where: { $0.id == replacementID }) else { return false }
        let old = workout.items[i]
        var p = prescription(for: e, goal: .general, easy: false, minutes: profile.maxMinutes, now: now)
        p.sets = min(old.sets, p.sets)
        workout.items[i] = p
        active = workout
        return true
    }

    @discardableResult
    mutating func skipActiveExercise(_ exerciseID: String) -> Bool {
        guard var workout = active, workout.pausedAt == nil,
              workout.items.count > 1 || !workout.sets.isEmpty,
              let i = workout.items.firstIndex(where: { $0.exerciseID == exerciseID }),
              !workout.sets.contains(where: { $0.exerciseID == exerciseID }) else { return false }
        workout.items.remove(at: i)
        active = workout
        return true
    }

    mutating func togglePause(now: Date = Date()) {
        guard var w = active, now >= w.startedAt else { return }
        if let paused = w.pausedAt {
            let delta = max(0, now.timeIntervalSince(paused))
            w.pausedSeconds += delta
            if let end = w.restUntil { w.restUntil = end.addingTimeInterval(delta) }
            w.pausedAt = nil
        } else { w.pausedAt = now }
        active = w
    }

    @discardableResult
    mutating func finish(now: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard let w = active, !w.sets.isEmpty, now >= (w.sets.last?.completedAt ?? w.startedAt),
              !history.contains(where: { $0.id == w.id }) else { return false }
        history.append(TrainingSession(id: w.id, title: w.title, startedAt: w.startedAt,
                         durationSeconds: w.elapsed(at: now), sets: w.sets, planDate: w.planDate))
        active = nil
        refreshPlan(now: now, calendar: calendar)
        return true
    }

    /// Compare confirmed sets with prior completed sessions and earlier sets in the current workout.
    func isRecord(_ set: TrainingSet) -> Bool {
        guard let e = exercise(id: set.exerciseID) else { return false }
        let prior = (history.flatMap(\.sets) + (active?.sets ?? [])).filter {
            $0.exerciseID == set.exerciseID && $0.completedAt < set.completedAt && $0.id != set.id
        }
        guard !prior.isEmpty else { return false }
        switch e.tracking {
        case .loadReps: return set.kg > (prior.map(\.kg).max() ?? set.kg)
        case .reps: return set.reps > (prior.map(\.reps).max() ?? set.reps)
        case .time: return set.seconds > (prior.map(\.seconds).max() ?? set.seconds)
        case .distanceTime: return set.meters > (prior.map(\.meters).max() ?? set.meters)
        }
    }

    // MARK: - Saved Routines ("My Routines")

    @discardableResult
    mutating func saveRoutine(title: String, exerciseIDs: [String], now: Date = Date()) -> SavedRoutine? {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let valid = exerciseIDs.filter { exercise(id: $0) != nil }
        guard !cleanTitle.isEmpty, !valid.isEmpty else { return nil }
        if let idx = savedRoutines.firstIndex(where: { $0.title.caseInsensitiveCompare(cleanTitle) == .orderedSame }) {
            savedRoutines[idx].exerciseIDs = valid
            return savedRoutines[idx]
        }
        let routine = SavedRoutine(title: cleanTitle, exerciseIDs: valid, createdAt: now)
        savedRoutines.insert(routine, at: 0)
        return routine
    }

    mutating func deleteRoutine(id: UUID) {
        savedRoutines.removeAll { $0.id == id }
    }

    @discardableResult
    mutating func startRoutine(
        _ routine: SavedRoutine,
        preset: LiveIntensityPreset = .normal,
        forceReplaceActive: Bool = false,
        now: Date = Date()
    ) -> Bool {
        if active != nil {
            if forceReplaceActive || isStaleActive(asOf: now) {
                active = nil
            } else {
                return false
            }
        }
        let items = routine.exerciseIDs.compactMap { id -> TrainingPrescription? in
            guard let ex = exercise(id: id) else { return nil }
            let base = prescription(for: ex, goal: .muscle, easy: preset == .lighter, minutes: profile.maxMinutes, now: now)
            return scalePrescription(base, preset: preset)
        }
        guard !items.isEmpty else { return false }
        active = TrainingWorkout(title: routine.title, startedAt: now, planDate: nil, items: items, sets: [])
        return true
    }

    // MARK: - Exercise Analytics (Epley 1RM & History)

    /// Epley estimated 1-Rep Max in kg for a loaded exercise across recorded history.
    func estimatedOneRepMaxKg(for exerciseID: String) -> Double? {
        let sets = history.flatMap(\.sets).filter { $0.exerciseID == exerciseID && $0.kg > 0 && $0.reps > 0 }
        guard !sets.isEmpty else { return nil }
        return sets.map { s in
            s.reps == 1 ? s.kg : s.kg * (1.0 + Double(min(15, s.reps)) / 30.0)
        }.max()
    }

    /// Best single set for an exercise across recorded history.
    func bestSet(for exerciseID: String) -> TrainingSet? {
        guard let ex = exercise(id: exerciseID) else { return nil }
        let sets = history.flatMap(\.sets).filter { $0.exerciseID == exerciseID }
        switch ex.tracking {
        case .loadReps: return sets.max { ($0.kg * Double(max(1, $0.reps))) < ($1.kg * Double(max(1, $1.reps))) }
        case .reps: return sets.max { $0.reps < $1.reps }
        case .time: return sets.max { $0.seconds < $1.seconds }
        case .distanceTime: return sets.max { $0.meters < $1.meters }
        }
    }

    /// Most recent sessions containing a given exercise.
    func recentExerciseHistory(for exerciseID: String, limit: Int = 4) -> [(date: Date, sets: [TrainingSet])] {
        history
            .sorted { $0.startedAt > $1.startedAt }
            .compactMap { session in
                let matched = session.sets.filter { $0.exerciseID == exerciseID }
                return matched.isEmpty ? nil : (session.startedAt, matched)
            }
            .prefix(limit)
            .map { $0 }
    }
}
