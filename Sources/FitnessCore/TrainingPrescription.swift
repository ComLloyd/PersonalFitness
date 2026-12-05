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
            default: return [[.mobility], [.core], [.mobility]]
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

    func prescription(for e: TrainingExercise, goal: TrainingGoal, easy: Bool,
                      minutes: Int, now: Date) -> TrainingPrescription {
        var sets = easy ? 2 : (profile.experience == .advanced ? 4 : 3)
        var reps = goal == .strength ? 6 : goal == .muscle ? 10 : 10
        var rest = goal == .strength ? 90 : 60
        var seconds = 0
        var kg = 0.0
        var note = "Choose an effort that leaves several good repetitions available."
        let recent = history.filter { $0.startedAt <= now && now.timeIntervalSince($0.startedAt) <= 86400 * 90 }
            .sorted { $0.startedAt > $1.startedAt }.compactMap { session -> [TrainingSet]? in
                let sets = session.sets.filter { $0.exerciseID == e.id }
                return sets.isEmpty ? nil : sets
            }
        if e.movement == .squat, let base = profile.baselineSquats { reps = max(2, min(reps, base)) }
        if e.tracking == .time || e.tracking == .distanceTime {
            seconds = e.movement.isEndurance ? min(1800, max(60, (minutes - 3) * 45)) : 25
            if e.movement.isEndurance {
                sets = 1
                rest = 0
                if let base = profile.comfortableWalkMinutes, [.run, .walk].contains(e.movement) {
                    seconds = min(seconds, max(60, base * 60))
                }
            }
            if let last = recent.first?.first, last.seconds > 0 {
                let scale = last.effort >= 8 || easy ? 0.85 : last.effort <= 6 ? 1.05 : 1
                seconds = min(seconds, max(10, Int(Double(last.seconds) * scale)))
            }
            reps = 0
            note = e.movement.isEndurance ? "Settle into a conversational pace." : "Breathe steadily through the hold."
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
