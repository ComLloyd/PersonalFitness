import Foundation

public extension TrainingState {
    func eligible(_ e: TrainingExercise) -> Bool {
        e.equipment.isSubset(of: profile.gear) && !profile.restricted.contains(e.movement) &&
        !profile.excluded.contains(e.id) && e.difficulty.rank <= profile.experience.rank
    }

    func substitutions(for id: String) -> [TrainingExercise] {
        guard let original = exercise(id: id) else { return [] }
        return exercises.filter { $0.id != id && eligible($0) && $0.movement == original.movement }.sorted {
            let a = $0.primaryMuscles.intersection(original.primaryMuscles).count
            let b = $1.primaryMuscles.intersection(original.primaryMuscles).count
            return a == b ? $0.name < $1.name : a > b
        }
    }

    mutating func refreshPlan(now: Date = Date(), calendar: Calendar = .current, context newContext: TrainingContext? = nil) {
        if let newContext { context = newContext }
        let start = calendar.startOfDay(for: now)
        overrides = overrides.filter { $0.key >= start }
        let available = exercises.filter(eligible)
        let goals = goalSequence
        var next: [TrainingPlanDay] = []
        let programMeta = programSummary(now: now, calendar: calendar)
        let isDeloadWeek = programMeta.phase == .deload
        for offset in 0..<7 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: start),
                  profile.weekdays.contains(calendar.component(.weekday, from: day)),
                  !history.contains(where: { calendar.isDate($0.planDate ?? $0.startedAt, inSameDayAs: day) })
            else { continue }
            let slot = sessionOrdinal(on: day, calendar: calendar)
            let goal = goals[slot % goals.count]
            let recentHard = history.contains { session in
                let hours = day.timeIntervalSince(session.startedAt) / 3600
                guard hours > -24, hours <= 30, !session.sets.isEmpty else { return false }
                return session.sets.contains { $0.effort >= 8 } || session.sets.count > 12
            }
            let adjacent = next.last.map { prior in
                calendar.date(byAdding: .day, value: 1, to: prior.date) == day &&
                prior.items.contains { exercise(id: $0.exerciseID)?.movement.isStrength == true }
            } ?? false
            let sleepDeficit: Bool
            if let sleep = context.sleepHours, let usual = context.baselineSleepHours, usual > 0 {
                sleepDeficit = sleep < usual * 0.8
            } else { sleepDeficit = false }
            let todayStrain = offset == 0 && (sleepDeficit || (context.readiness ?? 1) < 0.45 ||
                                              context.activityMinutesLast24h >= 75)
            let easy = recentHard || adjacent || todayStrain || isDeloadWeek
            let reason: String
            if todayStrain { reason = "A lighter session accounts for your recent activity or recovery check-in." }
            else if isDeloadWeek { reason = "Planned deload week trims volume so you shed fatigue and lock in progress." }
            else if recentHard { reason = "Recent logged effort calls for less volume today." }
            else if adjacent { reason = "A lower-load day separates closely scheduled strength sessions." }
            else { reason = "\(programMeta.phase.rawValue) phase · selected from your goals, equipment, time and recent sets." }
            let cap = min(120, max(5, profile.maxMinutes))
            var budget = easy ? max(5, cap * 55 / 100) : cap
            if todayStrain {
                // Anchor a recovery adjustment to the workout this person would
                // actually receive, even if their usual plan already fits well below the time cap.
                var reference = self
                reference.refreshPlan(now: now, calendar: calendar, context: TrainingContext())
                if let usual = reference.plan.first(where: { $0.date == day }) {
                    budget = min(budget, max(5, usual.minutes * 3 / 4))
                }
            }
            let patterns = patterns(for: goal, slot: slot, easy: easy)
            let scores = candidateScores(for: available, goal: goal, day: day, calendar: calendar)
            var chosen: [TrainingExercise] = []
            for group in patterns {
                let choices = available.filter { e in
                    group.contains(e.movement) && !chosen.contains(where: { $0.id == e.id }) &&
                    (goal != .bodyweight || e.equipment.isEmpty)
                }
                if let best = choices.max(by: { scores[$0.id, default: 0] < scores[$1.id, default: 0] }) {
                    chosen.append(best)
                }
            }
            if chosen.isEmpty, let alternative = available.first(where: { $0.movement == .walk || $0.movement == .mobility }) {
                chosen = [alternative]
            }
            var items: [TrainingPrescription] = []
            let fixed = min(300, max(60, budget * 12))
            var room = budget * 60 - fixed
            for original in chosen {
                var e = original
                if let swap = overrides[day]?.replacements[original.id],
                   let replacement = substitutions(for: original.id).first(where: { $0.id == swap }),
                   !chosen.contains(where: { $0.id == swap }), !items.contains(where: { $0.exerciseID == swap }) {
                    e = replacement
                }
                var p = prescription(for: e, goal: goal, easy: easy, minutes: budget, now: now)
                if e.movement.isEndurance { p.seconds = min(p.seconds, max(0, room - 10)) }
                while p.sets > 1 && estimatedSeconds(p) > room { p.sets -= 1 }
                guard room >= 30, estimatedSeconds(p) <= room else { continue }
                items.append(p)
                room -= estimatedSeconds(p)
            }
            guard !items.isEmpty else { continue }
            let total = min(budget, (budget * 60 - room + 59) / 60)
            let actual = items.compactMap { exercise(id: $0.exerciseID)?.movement }
            let title: String
            if actual.allSatisfy({ $0 == .mobility }) { title = "Mobility & Flexibility" }
            else if let first = actual.first, first.isEndurance {
                if first == .sport { title = easy ? "Light Conditioning" : "Athletic Conditioning" }
                else { title = first.rawValue + (easy ? " · Easy" : " Session") }
            }
            else if isDeloadWeek { title = "Deload Full-Body" }
            else if easy { title = "Light Recovery Session" }
            else if goal == .muscle {
                title = slot.isMultiple(of: 2) ? "Upper Hypertrophy" : "Lower & Posterior Focus"
            }
            else if goal == .strength {
                title = slot.isMultiple(of: 2) ? "Full-Body Strength" : "Power & Hinge Strength"
            }
            else if goal == .bodyweight {
                title = slot.isMultiple(of: 2) ? "Bodyweight Strength" : "Calisthenics & Core"
            }
            else {
                title = slot.isMultiple(of: 2) ? "Full-Body Strength" : "Balanced Conditioning"
            }
            var generated = TrainingPlanDay(date: day, title: title, minutes: total, items: items, reason: reason)
            if let limit = overrides[day]?.minuteCap { generated = capped(generated, minutes: min(limit, budget)) }
            next.append(generated)
        }
        plan = next
    }

    @discardableResult
    mutating func shortenNextSession(to minutes: Int, now: Date = Date(), calendar: Calendar = .current) -> Bool {
        let today = calendar.startOfDay(for: now)
        guard (5...120).contains(minutes), let i = plan.firstIndex(where: { $0.date >= today }),
              minutes < plan[i].minutes, active?.planDate != plan[i].date else { return false }
        let day = plan[i].date
        plan[i] = capped(plan[i], minutes: minutes)
        var edit = overrides[day] ?? TrainingOverride()
        edit.minuteCap = minutes
        overrides[day] = edit
        return true
    }

    @discardableResult
    mutating func substitute(planDate: Date, exerciseID: String, with replacementID: String) -> Bool {
        guard let d = plan.firstIndex(where: { $0.date == planDate }), active?.planDate != planDate,
              let i = plan[d].items.firstIndex(where: { $0.exerciseID == exerciseID }),
              !plan[d].items.contains(where: { $0.exerciseID == replacementID }),
              let e = substitutions(for: exerciseID).first(where: { $0.id == replacementID }) else { return false }
        let old = plan[d].items[i]
        var p = prescription(for: e, goal: .general, easy: false, minutes: plan[d].minutes, now: Date())
        p.sets = min(p.sets, old.sets)
        plan[d].items[i] = p
        var edit = overrides[planDate] ?? TrainingOverride()
        let original = edit.replacements.first(where: { $0.value == exerciseID })?.key ?? exerciseID
        edit.replacements[original] = replacementID
        overrides[planDate] = edit
        return true
    }

    func estimatedIntensity(for day: TrainingPlanDay) -> TrainingIntensity {
        guard !day.items.isEmpty else { return .low }
        let movements = day.items.compactMap { exercise(id: $0.exerciseID)?.movement }
        if movements.allSatisfy({ $0 == .mobility || $0 == .walk }) { return .low }
        if day.title.lowercased().contains("light") || day.title.lowercased().contains("easy") { return .low }
        let totalSets = day.items.map(\.sets).reduce(0, +)
        let strengthCount = movements.filter(\.isStrength).count
        if (strengthCount >= 4 && totalSets >= 12) || day.minutes >= 40 { return .high }
        if strengthCount >= 2 || day.minutes >= 20 { return .moderate }
        return .low
    }

    func programSummary(now: Date = Date(), calendar: Calendar = .current) -> TrainingProgramSummary {
        let sortedGoals = TrainingGoal.allCases
            .filter { (profile.goals[$0] ?? 0) > 0 }
            .sorted { (profile.goals[$0] ?? 0) > (profile.goals[$1] ?? 0) }
        let objectives = sortedGoals.isEmpty ? [.general] : sortedGoals
        let primary = objectives.first ?? .general
        let name: String
        switch primary {
        case .strength: name = objectives.count > 1 ? "Strength & Conditioning" : "Progressive Strength"
        case .muscle: name = "Hypertrophy & Balance"
        case .running: name = "Running Endurance"
        case .walking: name = "Daily Walking Base"
        case .cycling: name = "Cycling Conditioning"
        case .endurance: name = "Hybrid Endurance"
        case .mobility: name = "Mobility & Resilience"
        case .bodyweight: name = "Bodyweight Mastery"
        case .general: name = "Adaptive Fitness Block"
        }
        let totalWeeks = profile.experience == .beginner ? 6 : 8
        let earliest = history.map(\.startedAt).min() ?? now
        let weekDelta = max(0, (calendar.dateComponents([.day], from: calendar.startOfDay(for: earliest), to: calendar.startOfDay(for: now)).day ?? 0) / 7)
        let currentWeek = (weekDelta % totalWeeks) + 1
        let phase: TrainingPhase = {
            if currentWeek == totalWeeks { return .deload }
            if currentWeek <= 2 { return .foundation }
            if currentWeek == totalWeeks - 1 { return .peak }
            return .build
        }()
        let progressionStrategy: String = {
            switch primary {
            case .strength: return "Double-progression loading: add reps cleanly, then increase load by ~2.5% with automatic fatigue back-off."
            case .muscle: return "Controlled hypertrophy volume: build across 8–12 rep sets with balanced push, pull, and lower-body rotation."
            case .running, .walking, .cycling, .endurance: return "Gradual aerobic base build: extend comfortable duration ~5% after easy sessions and back off after high strain."
            case .mobility: return "Consistent low-strain joint range practice with daily recovery preservation."
            case .bodyweight: return "Leverage and repetition mastery across full-body calisthenics patterns."
            case .general: return "Balanced strength, conditioning, and mobility rotation adapting to daily readiness."
            }
        }()
        let outcomes: [String] = {
            var list: [String] = []
            for g in objectives.prefix(3) {
                switch g {
                case .strength: list.append("Build measurable multi-joint strength")
                case .muscle: list.append("Increase balanced muscular volume")
                case .running: list.append("Improve comfortable running stamina")
                case .walking: list.append("Strengthen daily aerobic walking base")
                case .cycling: list.append("Build steady cycling endurance")
                case .endurance: list.append("Raise overall cardiovascular conditioning")
                case .mobility: list.append("Expand pain-free joint mobility")
                case .bodyweight: list.append("Master controlled bodyweight strength")
                case .general: list.append("Stay consistent across strength & cardio")
                }
            }
            return list
        }()
        let weekInterval = calendar.dateInterval(of: .weekOfYear, for: now) ?? DateInterval(start: now, duration: 7 * 86_400)
        let completedThisWeek = Set(
            history.filter { $0.startedAt >= weekInterval.start && $0.startedAt < weekInterval.end }
                .map { calendar.startOfDay(for: $0.startedAt) }
        ).count
        let daysPerWeek = max(1, profile.weekdays.count)
        return TrainingProgramSummary(
            name: name,
            objectives: objectives,
            totalWeeks: totalWeeks,
            currentWeek: currentWeek,
            phase: phase,
            phaseDescription: phase.summary,
            progressionStrategy: progressionStrategy,
            outcomes: outcomes,
            daysPerWeek: daysPerWeek,
            completedThisWeek: completedThisWeek,
            targetThisWeek: daysPerWeek
        )
    }

    @discardableResult
    mutating func switchLocation(id: String, now: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard profile.locations.contains(where: { $0.id == id }), profile.locationID != id else { return false }
        profile.locationID = id
        refreshPlan(now: now, calendar: calendar)
        return true
    }

    @discardableResult
    mutating func rescheduleNextSession(toWeekday weekday: Int, now: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard (1...7).contains(weekday), !profile.weekdays.contains(weekday) else { return false }
        let today = calendar.startOfDay(for: now)
        guard let next = plan.first(where: { $0.date >= today }), active?.planDate != next.date else { return false }
        let oldWeekday = calendar.component(.weekday, from: next.date)
        profile.weekdays.remove(oldWeekday)
        profile.weekdays.insert(weekday)
        refreshPlan(now: now, calendar: calendar)
        return true
    }

    /// Deterministically projects a future week's training schedule without mutating current state.
    func projectedPlan(forWeekStarting weekStart: Date, calendar: Calendar = .current) -> [TrainingPlanDay] {
        var copy = self
        copy.overrides = [:]
        copy.refreshPlan(now: weekStart, calendar: calendar, context: TrainingContext())
        return copy.plan
    }
}

struct TrainingOverride: Codable, Equatable {
    var minuteCap: Int?
    var replacements: [String: String] = [:]
}

private extension TrainingState {
    func candidateScores(for available: [TrainingExercise], goal: TrainingGoal, day: Date, calendar: Calendar) -> [String: Double] {
        var load: [String: Double] = [:]
        var familiar = Set<String>()
        for session in history {
            let age = day.timeIntervalSince(session.startedAt) / 86400
            guard age >= 0, age < 14 else { continue }
            for set in session.sets {
                familiar.insert(set.exerciseID)
                for (muscle, part) in exercise(id: set.exerciseID)?.muscles ?? [:] {
                    load[muscle, default: 0] += part * Double(set.effort) * exp(-age / 2)
                }
            }
        }
        let ordinal = calendar.ordinality(of: .day, in: .era, for: day) ?? 0
        var scores: [String: Double] = [:]
        for e in available {
            let fatigue = e.muscles.reduce(0.0) { $0 + $1.value * (load[$1.key] ?? 0) }
            let prefer = profile.preferred.contains(e.id) ? 25.0 : 0.0
            let continuity = familiar.contains(e.id) ? 2.0 : 0.0
            let rotation = e.id.utf8.reduce(ordinal / 7 % 997) { ($0 * 31 + Int($1)) % 997 }
            let strength = goal == .strength && e.tracking == .loadReps ? 4.0 : 0.0
            scores[e.id] = prefer + continuity + strength - fatigue + Double(rotation) / 997
        }
        return scores
    }
}
