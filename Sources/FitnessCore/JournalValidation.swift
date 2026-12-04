import Foundation

public extension TrainingState {
    var isValidForRestore: Bool {
        guard (5...120).contains(profile.maxMinutes),
              profile.weekdays.isSubset(of: Set(1...7)),
              profile.goals.values.allSatisfy({ (0...5).contains($0) }),
              (1...50).contains(profile.baselineSquats ?? 1),
              (1...120).contains(profile.comfortableWalkMinutes ?? 1),
              Set(profile.locations.map(\.id)).count == profile.locations.count,
              profile.locations.contains(where: { $0.id == profile.locationID }),
              Set(history.map(\.id)).count == history.count else { return false }
        var catalog = TrainingState()
        for exercise in customExercises where !catalog.addCustom(exercise) { return false }
        let catalogByID = Dictionary(uniqueKeysWithValues: catalog.exercises.map { ($0.id,$0) })
        func validSet(_ set: TrainingSet) -> Bool {
            guard let e = catalogByID[set.exerciseID] else { return false }
            return valid(set, for: e.tracking)
        }
        func validItems(_ items: [TrainingPrescription]) -> Bool {
            guard items.count <= 40, Set(items.map(\.id)).count == items.count else { return false }
            return items.allSatisfy { p in
                catalogByID[p.exerciseID] != nil && (1...20).contains(p.sets) && (0...1000).contains(p.reps)
                    && (0...1000).contains(p.kg) && (0...86400).contains(p.seconds) && (0...86400).contains(p.rest)
            }
        }
        guard plan.allSatisfy({ (1...120).contains($0.minutes) && validItems($0.items) }),
              history.allSatisfy({ $0.durationSeconds.isFinite && $0.durationSeconds >= 0 && $0.sets.allSatisfy(validSet) }) else { return false }
        if let active {
            guard active.pausedSeconds >= 0, validItems(active.items), active.sets.allSatisfy(validSet),
                  !history.contains(where: { $0.id == active.id }) else { return false }
        }
        return true
    }
}
public extension ActivityState {
    var isValidForRestore: Bool {
        guard Set(records.map(\.id)).count == records.count else { return false }
        for record in records {
            guard record.isValid, (record.meters ?? 0) < 100_000_000,
                  record.route.allSatisfy({ (-90...90).contains($0.latitude) && (-180...180).contains($0.longitude) }),
                  record.heart.allSatisfy({ (1...400).contains($0.bpm) }) else { return false }
        }
        return days.allSatisfy { day in
            (0...1_000_000).contains(day.steps ?? 0) && (0...24).contains(day.sleepHours ?? 0) &&
            (0...400).contains(day.restingPulse ?? 0) && (0...400).contains(day.meanPulse ?? 0) &&
            (0...5000).contains(day.variabilityMS ?? 0) && (0...10).contains(day.energy ?? 0)
        }
    }
}
