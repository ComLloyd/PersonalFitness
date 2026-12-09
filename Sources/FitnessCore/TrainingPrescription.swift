import Foundation

extension TrainingState {
    var goalSequence: [TrainingGoal] {
        let enabled = TrainingGoal.allCases.filter { (profile.goals[$0] ?? 0) > 0 }
        guard !enabled.isEmpty else { return [.general] }
        let weights = enabled.map { min(5, profile.goals[$0] ?? 1) }
        let count = weights.reduce(0,+)
        var deficits = Array(repeating: 0, count: enabled.count)
        return (0..<count).map { _ in
            for i in enabled.indices { deficits[i] += weights[i] }
            let i = enabled.indices.max { deficits[$0] < deficits[$1] } ?? 0
            deficits[i] -= count
            return enabled[i]
        }
    }

    func sessionOrdinal(on day: Date, calendar: Calendar) -> Int {
        let weekday = calendar.component(.weekday, from: day)
        let anchor = calendar.date(byAdding: .day, value: 1 - weekday, to: day) ?? day
        let week = (calendar.ordinality(of: .day, in: .era, for: anchor) ?? 1) / 7
        return max(0, week * profile.weekdays.count + profile.weekdays.filter { $0 < weekday }.count)
    }

    func effectiveSplit() -> TrainingSplit {
        if profile.split != .auto { return profile.split }
        let days = max(1, profile.weekdays.count)
        if days >= 5 { return .pushPullLegs }
        if days == 4 { return .upperLower }
        return .fullBody
    }

    func splitDayLabel(slot: Int) -> String {
        switch effectiveSplit() {
        case .pushPullLegs:
            switch slot % 3 {
            case 0: return "Push Day · Chest & Shoulders"
            case 1: return "Pull Day · Back & Biceps"
            default: return "Leg Day · Quads & Posterior"
            }
        case .upperLower:
            return slot.isMultiple(of: 2) ? "Upper Body Strength" : "Lower Body Strength"
        case .fullBody, .auto:
            switch slot % 3 {
            case 0: return "Full-Body Strength A"
            case 1: return "Full-Body Athletic B"
            default: return "Full-Body Power C"
            }
        }
    }

    func patterns(for goal: TrainingGoal, slot: Int, easy: Bool) -> [[TrainingMovement]] {
        if easy {
            switch goal {
            case .walking: return [[.walk], [.mobility]]
            case .cycling: return [[.cycle], [.mobility]]
            case .running, .endurance: return [[.walk, .cycle], [.mobility]]
            case .mobility: return Array(repeating: [.mobility], count: 4)
            default:
                // Keep real split structure on deload / lighter days (just trimmed volume & load),
                // instead of replacing a real workout with stretching only.
                switch effectiveSplit() {
                case .pushPullLegs:
                    switch slot % 3 {
                    case 0: return [[.push], [.overhead], [.isolation], [.core]]
                    case 1: return [[.pull], [.pull], [.isolation], [.core]]
                    default: return [[.squat], [.hinge], [.isolation], [.core]]
                    }
                case .upperLower:
                    return slot.isMultiple(of: 2)
                        ? [[.push], [.pull], [.overhead], [.isolation]]
                        : [[.squat], [.hinge], [.lunge], [.core]]
                case .fullBody, .auto:
                    return [[.squat, .lunge], [.push], [.pull], [.core]]
                }
            }
        }
        switch goal {
        case .running: return [[.run], [.mobility]]
        case .walking: return [[.walk], [.mobility]]
        case .cycling: return [[.cycle], [.mobility]]
        case .endurance: return [[.walk, .run, .cycle, .sport], [.mobility]]
        case .mobility: return Array(repeating: [.mobility], count: 5)
        case .fatLoss:
            if slot.isMultiple(of: 2) {
                return [[.squat, .lunge], [.push], [.pull], [.hinge], [.core], [.sport, .run]]
            } else {
                return [[.push], [.pull], [.squat], [.overhead], [.core], [.sport, .cycle, .run]]
            }
        case .general where slot % 3 == 1 && effectiveSplit() == .fullBody:
            return [[.squat, .lunge], [.push], [.pull], [.core], [.sport, .walk, .cycle]]
        default:
            switch effectiveSplit() {
            case .pushPullLegs:
                switch slot % 3 {
                case 0: // Push
                    return [[.push], [.overhead], [.push], [.isolation], [.isolation], [.core]]
                case 1: // Pull
                    return [[.pull], [.pull], [.hinge, .pull], [.isolation], [.isolation], [.core]]
                default: // Legs
                    return [[.squat], [.hinge], [.lunge], [.isolation], [.core]]
                }
            case .upperLower:
                if slot.isMultiple(of: 2) {
                    return [[.push], [.pull], [.overhead], [.pull, .push], [.isolation], [.isolation]]
                } else {
                    return [[.squat], [.hinge], [.lunge], [.isolation], [.core]]
                }
            case .fullBody, .auto:
                let lower: [TrainingMovement] = slot.isMultiple(of: 2) ? [.squat] : [.hinge]
                let other: [TrainingMovement] = slot.isMultiple(of: 2) ? [.hinge, .lunge] : [.squat, .lunge]
                return [lower, [.push], [.pull], other, [.overhead, .isolation], [.core]]
            }
        }
    }

    func estimatedSeconds(_ p: TrainingPrescription) -> Int {
        let work = p.seconds > 0 ? p.seconds : max(15, p.reps * 4)
        return work * p.sets + p.rest * max(0, p.sets - 1) + 10
    }

    func capped(_ day: TrainingPlanDay, minutes: Int) -> TrainingPlanDay {
        var result = day
        var left = max(90, minutes * 60 - min(180, minutes * 12))
        result.items = []
        for item in day.items {
            var p = item
            while p.sets > 1 && estimatedSeconds(p) > left { p.sets -= 1 }
            if p.seconds > 0 { p.seconds = min(p.seconds, max(0, left - 10)) }
            guard left >= 30, estimatedSeconds(p) <= left else { continue }
            result.items.append(p)
            left -= estimatedSeconds(p)
        }
        result.minutes = min(minutes, day.minutes)
        return result
    }

    func suggestedStartingKg(for e: TrainingExercise) -> Double {
        guard e.tracking == .loadReps else { return 0 }
        let expScale: Double = {
            switch profile.experience {
            case .beginner: return 0.7
            case .intermediate: return 1.0
            case .advanced: return 1.35
            }
        }()
        let isBarbell = e.equipment.contains(.barbell)
        let isDumbbell = e.equipment.contains(.dumbbells)
        let isKettlebell = e.equipment.contains(.kettlebell)
        let isCable = e.equipment.contains(.cable)
        let lowerID = e.id.lowercased()
        let baseKg: Double
        switch e.movement {
        case .squat:
            baseKg = isBarbell ? 60 : (isKettlebell ? 16 : (isDumbbell ? 20 : 40))
        case .hinge:
            baseKg = isBarbell ? 70 : (isKettlebell ? 20 : (isDumbbell ? 24 : 40))
        case .lunge:
            baseKg = isBarbell ? 40 : (isDumbbell ? 16 : 16)
        case .push:
            baseKg = isBarbell ? 50 : (isDumbbell ? 16 : (isCable ? 25 : 30))
        case .pull:
            baseKg = isBarbell ? 50 : (isCable ? 40 : (isDumbbell ? 18 : 30))
        case .overhead:
            baseKg = isBarbell ? 35 : (isDumbbell ? 12 : (isKettlebell ? 12 : 20))
        case .isolation:
            if lowerID.contains("lateral") || lowerID.contains("rear-delt") || lowerID.contains("fly") {
                baseKg = isCable ? 10 : 7.5
            } else if lowerID.contains("leg-extension") || lowerID.contains("leg-curl") || lowerID.contains("calf") {
                baseKg = 35
            } else if lowerID.contains("pressdown") || lowerID.contains("tricep") || lowerID.contains("curl") {
                baseKg = isCable ? 20 : (isBarbell ? 25 : 10)
            } else {
                baseKg = isCable ? 20 : 12.5
            }
        case .core:
            baseKg = isCable ? 25 : (isDumbbell ? 16 : 12)
        default:
            baseKg = 15
        }
        let raw = max(isBarbell ? 20.0 : 5.0, baseKg * expScale)
        return (raw / 2.5).rounded() * 2.5
    }

    public func prescription(for e: TrainingExercise, goal: TrainingGoal, easy: Bool,
                      minutes: Int, now: Date) -> TrainingPrescription {
        let isPrimaryCompound = [.squat, .hinge, .push, .pull, .overhead].contains(e.movement)
        let isBarbellCompound = isPrimaryCompound && e.equipment.contains(.barbell)
        let isLoadedCompound = isPrimaryCompound && e.tracking == .loadReps
        let isExplosive = e.id.contains("jump") || e.name.localizedCaseInsensitiveContains("jump")
        let isRowerMachine = e.equipment.contains(.rower)
        let isCalfOrSmallIso = e.id.contains("calf") || e.id.contains("lateral") || e.id.contains("rear-delt") || e.id.contains("face-pull") || e.id.contains("bridge")

        var sets: Int = {
            if easy { return 2 }
            if isRowerMachine { return e.tracking == .distanceTime ? 1 : 4 }
            if isBarbellCompound { return profile.experience == .beginner ? 3 : 4 }
            if goal == .strength && isLoadedCompound { return profile.experience == .beginner ? 3 : 4 }
            if goal == .muscle && isPrimaryCompound { return profile.experience == .advanced ? 4 : 3 }
            if e.movement == .isolation || e.movement == .core { return 3 }
            return profile.experience == .advanced ? 4 : 3
        }()

        var reps: Int = {
            if isExplosive { return 6 }
            if e.tracking == .reps {
                if e.id == "pullup" || e.id == "chinup" || e.id == "dips" {
                    return profile.experience == .beginner ? 6 : 10
                }
                if isCalfOrSmallIso { return 15 }
                if e.movement == .lunge { return 10 }
                return goal == .fatLoss ? 15 : 12
            }
            switch goal {
            case .strength:
                if isBarbellCompound { return 5 }
                if isLoadedCompound { return 6 }
                if isCalfOrSmallIso { return 15 }
                return e.movement == .isolation ? 10 : 8
            case .muscle:
                if isBarbellCompound { return 8 }
                if isLoadedCompound { return 10 }
                if isCalfOrSmallIso { return 15 }
                return e.movement == .isolation ? 12 : 10
            case .fatLoss:
                if isLoadedCompound { return 12 }
                return 15
            case .bodyweight:
                return isCalfOrSmallIso ? 15 : 12
            default:
                if isBarbellCompound { return 6 }
                if isLoadedCompound { return 8 }
                if isCalfOrSmallIso { return 15 }
                return e.movement == .isolation ? 12 : 10
            }
        }()

        var rest: Int = {
            if isRowerMachine { return e.tracking == .distanceTime ? 0 : 60 }
            if isExplosive { return 90 }
            if goal == .fatLoss { return isLoadedCompound ? 60 : 45 }
            if isBarbellCompound { return goal == .strength ? 150 : 120 }
            if isLoadedCompound { return 90 }
            if e.movement == .lunge { return 75 }
            if isCalfOrSmallIso { return 45 }
            if e.movement == .isolation || e.movement == .core { return 60 }
            return 60
        }()

        var seconds = 0
        var kg = e.tracking == .loadReps ? suggestedStartingKg(for: e) : 0.0
        var note = isPrimaryCompound
            ? "Control the lowering phase and drive powerfully with 2 reps in reserve."
            : "Focus on full range of motion and steady tension."
        let recent = history.filter { $0.startedAt <= now && now.timeIntervalSince($0.startedAt) <= 86400 * 90 }
            .sorted { $0.startedAt > $1.startedAt }.compactMap { session -> [TrainingSet]? in
                let sets = session.sets.filter { $0.exerciseID == e.id }
                return sets.isEmpty ? nil : sets
            }
        if e.movement == .squat, let base = profile.baselineSquats { reps = max(2, min(reps, base)) }
        if e.tracking == .time || e.tracking == .distanceTime {
            let coreHoldSeconds = profile.experience == .advanced ? 60 : (profile.experience == .intermediate ? 45 : 30)
            let conditioningSeconds = goal == .fatLoss ? 40 : 30
            seconds = e.movement.isEndurance
                ? min(1800, max(60, (minutes - 3) * 45))
                : (e.movement == .core ? coreHoldSeconds : conditioningSeconds)
            if e.movement.isEndurance {
                sets = 1
                rest = 0
                if let base = profile.comfortableWalkMinutes, [.run, .walk].contains(e.movement) {
                    seconds = min(seconds, max(60, base * 60))
                }
            } else if e.movement == .core {
                rest = 45
            }
            if let last = recent.first?.first, last.seconds > 0 {
                let scale = last.effort >= 8 || easy ? 0.85 : last.effort <= 6 ? 1.05 : 1
                seconds = min(seconds, max(10, Int(Double(last.seconds) * scale)))
            }
            reps = 0
            note = e.movement.isEndurance ? "Settle into a steady aerobic pace." : "Brace your trunk and breathe steadily through the hold."
        } else if let last = recent.first, let reference = last.min(by: { $0.reps < $1.reps }) {
            kg = e.tracking == .loadReps ? reference.kg : 0
            reps = max(1, min(20, reference.reps))
            let peak = last.map(\.effort).max() ?? 6
            let plateau = recent.count >= 3 && recent.prefix(3).allSatisfy { session in
                session.allSatisfy { $0.effort >= 8 && $0.reps <= reps && $0.kg == reference.kg }
            }
            if easy || peak >= 9 || plateau {
                kg = (kg * 0.9 * 10).rounded(.down) / 10
                reps = max(1, reps - 1)
                sets = min(2, sets)
                note = "Back off after demanding work and rebuild gradually."
            } else if last.count >= 2 && peak <= 7 {
                if e.tracking == .loadReps, kg > 0, reps >= (goal == .strength ? 8 : 12) {
                    kg = (kg * 1.025 * 10).rounded() / 10
                    reps = max(4, reps - 2)
                    note = "Recent sets were comfortable. Choose the nearest available load you can control."
                } else {
                    reps = min(20, reps + 1)
                    note = "Recent sets were comfortable. Try one more repetition if form holds."
                }
            } else {
                note = "Repeat your recent working set and reassess how it feels."
            }
        }
        if e.movement == .mobility {
            sets = 1
            rest = 15
            if reps > 0 { reps = min(reps, 8) }
            note = "Move gently within a comfortable range."
        }
        return TrainingPrescription(exerciseID: e.id, sets: sets, reps: reps, kg: kg, seconds: seconds,
                                    rest: rest, note: note)
    }
}
