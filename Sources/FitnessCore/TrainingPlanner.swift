import Foundation

public extension TrainingState {
    func eligible(_ e: TrainingExercise) -> Bool {
        e.equipment.isSubset(of: profile.gear) && !profile.restricted.contains(e.movement) &&
        !profile.excluded.contains(e.id) && e.difficulty.rank <= profile.experience.rank
    }

    func eligible(_ e: TrainingExercise, forWeekday weekday: Int) -> Bool {
        let allowedGear = profile.gear(forWeekday: weekday)
        return e.equipment.isSubset(of: allowedGear) && !profile.restricted.contains(e.movement) &&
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
        let flagshipPool = TrainingLibrary.coreExercises + customExercises
        let available = flagshipPool.filter(eligible)
        let goals = goalSequence
        var next: [TrainingPlanDay] = []
        let programMeta = programSummary(now: now, calendar: calendar)
        let isDeloadWeek = programMeta.phase == .deload
        for offset in 0..<7 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: start) else { continue }
            let weekday = calendar.component(.weekday, from: day)
            guard profile.weekdays.contains(weekday),
                  !profile.unavailableWeekdays.contains(weekday),
                  !history.contains(where: { calendar.isDate($0.planDate ?? $0.startedAt, inSameDayAs: day) })
            else { continue }
            let dayAvailable = flagshipPool.filter { eligible($0, forWeekday: weekday) }
            let effectiveAvailable = dayAvailable.isEmpty ? available : dayAvailable
            let slot = sessionOrdinal(on: day, calendar: calendar)
            let goal = goals[slot % goals.count]
            let recentHard = history.contains { session in
                let hours = day.timeIntervalSince(session.startedAt) / 3600
                guard hours > -24, hours <= 30, !session.sets.isEmpty else { return false }
                return session.sets.contains { $0.effort >= 8 } || session.sets.count > 12
            }
            let isFullBodySplit = effectiveSplit() == .fullBody
            let adjacent = isFullBodySplit && (next.last.map { prior in
                calendar.date(byAdding: .day, value: 1, to: prior.date) == day &&
                prior.items.contains { exercise(id: $0.exerciseID)?.movement.isStrength == true }
            } ?? false)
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
            let cap = profile.minutes(forWeekday: weekday)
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
            let scores = candidateScores(for: effectiveAvailable, goal: goal, day: day, calendar: calendar)
            var chosen: [TrainingExercise] = []
            for group in patterns {
                let choices = effectiveAvailable.filter { e in
                    group.contains(e.movement) && !chosen.contains(where: { $0.id == e.id }) &&
                    (goal != .bodyweight || e.equipment.isEmpty)
                }
                if let best = choices.max(by: { scores[$0.id, default: 0] < scores[$1.id, default: 0] }) {
                    chosen.append(best)
                }
            }
            if chosen.isEmpty, let alternative = effectiveAvailable.first(where: { $0.movement == .walk || $0.movement == .mobility }) {
                chosen = [alternative]
            }
            // Enforce logical workout flow: primary compounds -> unilateral -> isolation -> core -> conditioning -> mobility
            chosen.sort { a, b in
                func order(_ m: TrainingMovement) -> Int {
                    switch m {
                    case .squat, .hinge, .push, .pull, .overhead: return 0
                    case .lunge: return 1
                    case .isolation: return 2
                    case .core: return 3
                    case .sport, .run, .cycle, .walk: return 4
                    case .mobility: return 5
                    }
                }
                return order(a.movement) < order(b.movement)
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
            else if goal == .bodyweight {
                title = slot.isMultiple(of: 2) ? "Bodyweight Strength" : "Calisthenics & Core"
            }
            else {
                title = splitDayLabel(slot: slot)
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
        case .fatLoss: name = "Fat Loss & Metabolic Conditioning"
        case .running: name = "Running Endurance"
        case .walking: name = "Daily Walking Base"
        case .cycling: name = "Cycling Conditioning"
        case .endurance: name = "Hybrid Endurance"
        case .mobility: name = "Mobility & Resilience"
        case .bodyweight: name = "Bodyweight Mastery"
        case .general: name = "Adaptive Fitness Block"
        }
        let computedWeeks: Int = {
            if let override = profile.programWeeksOverride { return max(4, min(16, override)) }
            switch (primary, profile.experience) {
            case (.mobility, _), (.walking, .beginner): return 4
            case (.running, .advanced), (.endurance, .advanced), (.muscle, .advanced): return 12
            case (_, .beginner): return 6
            default: return 8
            }
        }()
        let totalWeeks = computedWeeks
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
            case .fatLoss: return "Metabolic strength + conditioning: preserve lean muscle with compound lifts paired with high-output conditioning finishers."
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
                case .fatLoss: list.append("Burn energy while preserving lean muscle")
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

    /// Returns a complete 7-day schedule dictionary for any week (including earlier days of the current week),
    /// so a weekly calendar always shows the actual scheduled session on every training weekday.
    func weekCalendarPlan(forWeekStarting weekStart: Date, now: Date = Date(), calendar: Calendar = .current) -> [Date: TrainingPlanDay] {
        var map: [Date: TrainingPlanDay] = [:]
        let start = calendar.startOfDay(for: weekStart)
        let projected = projectedPlan(forWeekStarting: start, calendar: calendar)
        for day in projected {
            map[calendar.startOfDay(for: day.date)] = day
        }
        // Live current plan (with user swaps/shortening/readiness adaptations) takes priority where present.
        for day in plan {
            let key = calendar.startOfDay(for: day.date)
            if key >= start, let end = calendar.date(byAdding: .day, value: 7, to: start), key < end {
                map[key] = day
            }
        }
        return map
    }

    /// Generates an on-demand adaptive workout tailored to a requested focus, equipment, restrictions, and fatigue.
    func buildAdaptiveDay(
        focus: AdaptiveFocus,
        minutes: Int,
        preset: LiveIntensityPreset = .normal,
        date: Date = Date(),
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> TrainingPlanDay {
        let budget = min(90, max(10, minutes))
        let available = (TrainingLibrary.coreExercises + customExercises).filter(eligible)
        let body = BodyAnalytics.analyze(self, asOf: now, calendar: calendar)

        // Pick automatic focus if `.recommended`: avoid the most fatigued body half
        let resolvedFocus: AdaptiveFocus = {
            guard focus == .recommended else { return focus }
            let lowerKeys = ["quadriceps", "hamstrings", "glutes"]
            let upperKeys = ["chest", "lats", "frontDelts", "biceps", "triceps"]
            let lowerAvg = lowerKeys.compactMap { body[$0]?.recoveryPercent }.reduce(0, +) / max(1, lowerKeys.compactMap { body[$0]?.recoveryPercent }.count)
            let upperAvg = upperKeys.compactMap { body[$0]?.recoveryPercent }.reduce(0, +) / max(1, upperKeys.compactMap { body[$0]?.recoveryPercent }.count)
            if !body.isEmpty {
                if lowerAvg < 60 && upperAvg >= 70 { return .upper }
                if upperAvg < 60 && lowerAvg >= 70 { return .lower }
                if lowerAvg < 55 && upperAvg < 55 { return .mobility }
            }
            return .fullBody
        }()

        let patternGroups: [[TrainingMovement]]
        let goal: TrainingGoal
        let title: String
        switch resolvedFocus {
        case .upper:
            patternGroups = [[.push], [.pull], [.overhead], [.push, .pull], [.isolation], [.core]]
            goal = .muscle
            title = "Adaptive Upper Body"
        case .lower:
            patternGroups = [[.squat], [.hinge], [.lunge], [.squat, .hinge], [.core], [.mobility]]
            goal = .strength
            title = "Adaptive Lower Body"
        case .fullBody, .recommended:
            patternGroups = [[.squat, .lunge], [.push], [.pull], [.hinge], [.core], [.isolation]]
            goal = .general
            title = "Adaptive Full Body"
        case .conditioning:
            patternGroups = [[.sport, .run, .cycle], [.squat, .lunge], [.core], [.push], [.sport, .walk], [.mobility]]
            goal = .endurance
            title = "Adaptive Conditioning"
        case .core:
            patternGroups = [[.core], [.core], [.core], [.mobility], [.core]]
            goal = .bodyweight
            title = "Adaptive Core & Stability"
        case .mobility:
            patternGroups = Array(repeating: [.mobility], count: 5)
            goal = .mobility
            title = "Adaptive Mobility Flow"
        }

        let scores = candidateScores(for: available, goal: goal, day: date, calendar: calendar)
        var chosen: [TrainingExercise] = []
        for group in patternGroups {
            let candidates = available.filter { e in
                group.contains(e.movement) && !chosen.contains(where: { $0.id == e.id })
            }
            if let best = candidates.max(by: { scores[$0.id, default: 0] < scores[$1.id, default: 0] }) {
                chosen.append(best)
            }
        }
        if chosen.isEmpty {
            chosen = Array(available.prefix(4))
        }

        var items: [TrainingPrescription] = []
        let easy = preset == .lighter
        var room = max(180, budget * 60 - 90)
        for e in chosen {
            var p = scalePrescription(prescription(for: e, goal: goal, easy: easy, minutes: budget, now: now), preset: preset)
            while p.sets > 1 && estimatedSeconds(p) > room { p.sets -= 1 }
            guard room >= 30, estimatedSeconds(p) <= room else { continue }
            items.append(p)
            room -= estimatedSeconds(p)
        }
        if items.isEmpty, let first = chosen.first {
            items = [prescription(for: first, goal: goal, easy: easy, minutes: budget, now: now)]
        }
        let estMinutes = max(5, min(budget, (budget * 60 - room + 59) / 60))
        return TrainingPlanDay(
            date: calendar.startOfDay(for: date),
            title: title,
            minutes: estMinutes,
            items: items,
            reason: "Dynamically adapted to your recovery, equipment, and \(budget)-minute target."
        )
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
        let rehabOrGentle: Set<String> = ["wall-push", "chair-squat", "toe-lift", "hip-hinge", "prone-w", "march", "knee-push", "knee-side-plank", "ankle-rock"]
        let coreIDs = Set(TrainingLibrary.coreExercises.map(\.id))
        let prefersGentle = !profile.restricted.isEmpty || goal == .mobility
        for e in available {
            let fatigue = e.muscles.reduce(0.0) { $0 + $1.value * (load[$1.key] ?? 0) }
            let prefer = profile.preferred.contains(e.id) ? 25.0 : 0.0
            let coreStaple = coreIDs.contains(e.id) ? 6.5 : 0.0
            let continuity = familiar.contains(e.id) ? 2.0 : 0.0
            let rotation = e.id.utf8.reduce(ordinal / 7 % 997) { ($0 * 31 + Int($1)) % 997 }
            let strength = (goal == .strength || goal == .muscle) && e.tracking == .loadReps ? 5.0 : 0.0
            let compoundBoost = !e.equipment.isEmpty && e.movement.isStrength ? 2.5 : 0.0
            let gentlePenalty = (!prefersGentle && !profile.preferred.contains(e.id) && rehabOrGentle.contains(e.id)) ? -35.0 : 0.0
            scores[e.id] = prefer + coreStaple + continuity + strength + compoundBoost + gentlePenalty - fatigue + Double(rotation) / 997
        }
        return scores
    }
}
