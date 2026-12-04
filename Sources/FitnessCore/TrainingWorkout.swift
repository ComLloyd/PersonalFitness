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
}
