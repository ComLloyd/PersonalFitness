import Foundation
import FitnessCore

enum CoachTopic: String, CaseIterable {
    case instantWorkout, splitChange, scheduleDays, sessionLength, jointProtect, experienceLevel, checkinLog
    case plan, overview, adjust, goal, readiness, muscle, progress, fuel, shorten, swap, equipment, reschedule, technique, progression, rest, medical, help

    static func local(_ text: String, training: TrainingState) -> Self {
        let q = text.lowercased()
        func has(_ words: [String]) -> Bool { words.contains { q.contains($0) } }
        if has(["diagnos", "faint", "dizz", "illness", "starv", "anorex", "purg", "chest pain", "sharp pain"]) { return .medical }
        if has(["push pull legs", "ppl", "upper lower", "upper/lower", "full body split", "change split", "change my split", "bro split", "training split"]) {
            return .splitChange
        }
        if has(["rest day today", "take today off", "skip today's workout", "need a rest day"]) { return .reschedule }
        if has(["start workout", "start my workout", "start today", "workout rn", "workout right now", "begin workout", "let's train", "lets train", "hit a workout", "build me a", "make me a", "create a", "give me a", "start a", "quick workout", "fat loss workout", "fat burn workout", "shred workout", "hiit workout", "cardio workout", "chest and tri", "back and bi", "chest workout", "back workout", "leg workout", "leg day", "arm workout", "shoulder workout", "push workout", "pull workout", "train legs", "train upper", "train core", "train chest", "train back", "train arms", "train shoulders", "hit chest", "hit legs", "hit back", "blast my abs", "mobility flow", "do a workout"]) {
            return .instantWorkout
        }
        if has(["slept ", "hours of sleep", "feel tired", "exhausted", "low energy", "high energy", "feeling great", "sore today"]) {
            return .checkinLog
        }
        if has(["avoid ", "protect my", "bad knee", "knee hurts", "shoulder hurts", "back hurts", "skip squats", "no running", "clear restriction"]) {
            return .jointProtect
        }
        if has(["days a week", "days/week", "times a week", "train monday", "train tuesday", "train wednesday", "train thursday", "train friday", "change my days"]) {
            return .scheduleDays
        }
        if has(["all workouts", "every workout", "default duration", "keep workouts under", "max minutes"]) {
            return .sessionLength
        }
        if has(["more advanced", "intermediate", "beginner level", "too easy overall", "make program harder", "make program easier", "experience level"]) {
            return .experienceLevel
        }
        if has(["fat loss", "lose fat", "weight loss", "burn fat", "shred", "lean out", "recomp", "cut ", "cutting", "focus on", "prioritiz", "more strength", "more muscle", "more cardio", "more running", "more mobility", "change my goal", "change my plan", "change plan", "new plan", "rebuild plan"]) {
            return .goal
        }
        if has(["equipment", "no gym", "bodyweight only", "travel", "at home", "usual equipment", "no weights", "full gym", "dumbbells"]) { return .equipment }
        if has(["reschedul", "move my workout", "different day", "another day", "skip today", "move to"]) { return .reschedule }
        if has(["swap", "substitut", "replace", "alternative"]) { return .swap }
        if has(["shorter", "shorten", "less time", "only have", "minutes today"]) { return .shorten }
        if has(["overview", "program", "schedule", "full week", "this week"]) { return .overview }
        if has(["adjust", "lighter", "easier", "harder", "modify plan", "change plan", "push harder"]) { return .adjust }
        if has(["calor", "kcal", "eat", "meal", "fuel", "hydration", "water", "protein", "carb", "fat", "nutrition", "nutrient"]) { return .fuel }
        if has(["legs", "quads", "hamstring", "glute", "chest", "pectoral", "back", "lat", "bicep", "tricep", "shoulder", "delt", "core", "abs", "calf", "calves"]) && has(["recover", "sore", "ready", "tired", "volume", "load", "how"]) {
            return .muscle
        }
        if has(["sleep", "tired", "readiness", "sore", "recover", "fatigue"]) { return .readiness }
        if has(["rest", "pause", "break between"]) { return .rest }
        if has(["heavier", "progression", "increase", "effort", "overload", "plateau"]) { return .progression }
        if has(["record", "history", "progress", "last workout", "how many", "progressing"]) { return .progress }
        if has(["form", "technique", "how do i", "how to"]) || training.exercises.contains(where: { q.contains($0.name.lowercased()) }) { return .technique }
        if has(["plan", "next", "today", "train", "workout"]) { return .plan }
        return .help
    }
}

indirect enum CoachEdit: Equatable {
    case shorten(Date, Int)
    case swap(Date, String, String)
    case switchLocation(String)
    case reschedule(Int)
    case prioritizeGoal(TrainingGoal)
    case startInstantWorkout(focus: AdaptiveFocus, minutes: Int, preset: LiveIntensityPreset)
    case setWeekdays(Set<Int>)
    case setSplit(TrainingSplit)
    case setMaxMinutes(Int)
    case setExperience(TrainingExperience)
    case restrictMovements(Set<TrainingMovement>, add: Bool)
    case logCheckIn(sleepHours: Double?, energy: Int?)
    case buildTargetedWorkout(title: String, exerciseIDs: [String])
    case compound([CoachEdit], label: String)

    var launchesWorkout: Bool {
        switch self {
        case .startInstantWorkout, .buildTargetedWorkout: return true
        default: return false
        }
    }

    var actionTitle: String {
        switch self {
        case .shorten(_, let min): return "Shorten to \(min) min"
        case .swap: return "Apply exercise swap"
        case .switchLocation: return "Switch equipment & rebuild"
        case .reschedule: return "Move session & update week"
        case .prioritizeGoal(let goal): return "Prioritize \(goal.rawValue)"
        case .startInstantWorkout(let focus, let min, let preset):
            let tag = preset == .normal ? "" : " (\(preset.rawValue))"
            return "Start \(min)m \(focus.rawValue)\(tag) Now"
        case .buildTargetedWorkout(let title, _): return "Start \(title)"
        case .setSplit(let split): return "Switch to \(split.rawValue)"
        case .setWeekdays(let days): return "Update schedule to \(days.count) days/week"
        case .setMaxMinutes(let mins): return "Set workout cap to \(mins) min"
        case .setExperience(let exp): return "Switch to \(exp.rawValue)"
        case .restrictMovements(_, let add): return add ? "Protect joint & rebuild plan" : "Clear joint restrictions"
        case .logCheckIn: return "Log check-in & adapt today"
        case .compound(_, let label): return label
        }
    }

    func apply(to data: inout AppData) -> Bool {
        switch self {
        case .compound(let edits, _):
            var any = false
            for edit in edits {
                if edit.apply(to: &data) {
                    any = true
                    data.refreshPlan(now: Date())
                }
            }
            return any
        case .logCheckIn(let sleepHours, let energy):
            let now = Date()
            var day = data.activity.health(on: now)
            day.source = .manual
            if let sleepHours { day.sleepHours = sleepHours }
            if let energy { day.energy = energy }
            data.activity.saveHealth(day)
            data.refreshPlan(now: now)
            return true
        default:
            return apply(to: &data.training)
        }
    }

    func apply(to state: inout TrainingState) -> Bool {
        switch self {
        case .compound(let edits, _):
            var any = false
            for edit in edits {
                if edit.apply(to: &state) { any = true }
            }
            return any
        case .shorten(let day, let minutes):
            guard day == state.plan.first?.date else { return false }
            return state.shortenNextSession(to: minutes)
        case .swap(let day, let old, let new):
            return state.substitute(planDate: day, exerciseID: old, with: new)
        case .switchLocation(let locationID):
            return state.switchLocation(id: locationID)
        case .reschedule(let weekday):
            return state.rescheduleNextSession(toWeekday: weekday)
        case .prioritizeGoal(let goal):
            if goal == .fatLoss {
                state.profile.goals = [.fatLoss: 3, .strength: 2]
            } else {
                state.profile.goals[goal] = 3
            }
            state.refreshPlan(now: Date())
            return true
        case .startInstantWorkout(let focus, let minutes, let preset):
            return state.startAdaptiveSession(focus: focus, minutes: minutes, preset: preset, forceReplaceActive: true)
        case .buildTargetedWorkout(let title, let ids):
            state.active = nil
            return state.startManual(ids: ids, title: title)
        case .setSplit(let split):
            state.profile.split = split
            state.refreshPlan(now: Date())
            return true
        case .setWeekdays(let days):
            guard !days.isEmpty else { return false }
            state.profile.weekdays = days
            state.refreshPlan(now: Date())
            return true
        case .setMaxMinutes(let mins):
            guard (10...120).contains(mins) else { return false }
            state.profile.maxMinutes = mins
            state.refreshPlan(now: Date())
            return true
        case .setExperience(let exp):
            state.profile.experience = exp
            state.refreshPlan(now: Date())
            return true
        case .restrictMovements(let moves, let add):
            if add {
                state.profile.restricted.formUnion(moves)
            } else {
                state.profile.restricted.subtract(moves)
            }
            state.refreshPlan(now: Date())
            return true
        case .logCheckIn:
            return false
        }
    }
}

struct CoachReply {
    let text: String
    var edit: CoachEdit?
}

struct CoachQuickPrompt: Identifiable, Equatable {
    var id: String { text }
    let icon: String
    let label: String
    let text: String
}

enum CoachEngine {
    static func quickSuggestions(data: AppData, now: Date = Date()) -> [CoachQuickPrompt] {
        let training = data.training
        let calendar = Calendar.current
        let hasToday = training.plan.contains { calendar.isDate($0.date, inSameDayAs: now) && !$0.items.isEmpty }
        let readiness = data.activity.readiness(on: now, training: training).score
        let recentCount = data.coachHistory.count

        if recentCount == 0 {
            return [
                CoachQuickPrompt(icon: "play.fill", label: "Start workout now", text: "Start my workout right now"),
                CoachQuickPrompt(icon: "flame.fill", label: "Fat loss plan", text: "Change my plan to fat loss and conditioning"),
                CoachQuickPrompt(icon: "arrow.triangle.2.circlepath", label: "Switch to PPL", text: "Switch my split to Push Pull Legs"),
                CoachQuickPrompt(icon: "dumbbell", label: "Today's workout", text: hasToday ? "Explain today's workout" : "Explain my next workout")
            ]
        }

        var prompts: [CoachQuickPrompt] = []
        if let r = readiness, r < 60 {
            prompts.append(CoachQuickPrompt(icon: "leaf.fill", label: "Start 15m mobility", text: "Start a 15 minute mobility flow right now"))
        } else {
            prompts.append(CoachQuickPrompt(icon: "bolt.fill", label: "Quick workout now", text: "Give me a 20 minute adaptive workout right now"))
        }
        prompts.append(CoachQuickPrompt(icon: "calendar", label: "Change days/wk", text: "Switch me to 4 days a week"))
        prompts.append(CoachQuickPrompt(icon: "figure.walk", label: "Switch equipment", text: "I don't have my usual equipment"))
        prompts.append(CoachQuickPrompt(icon: "chart.line.uptrend.xyaxis", label: "How am I progressing?", text: "How am I progressing?"))
        return Array(prompts.prefix(4))
    }

    static func todayInsight(data: AppData, now: Date = Date()) -> String {
        let training = data.training
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let readiness = data.activity.readiness(on: now, training: training)
        let todayPlan = training.plan.first { calendar.isDate($0.date, inSameDayAs: now) && !$0.items.isEmpty }
        let body = BodyAnalytics.analyze(training, asOf: now)
        let fatigued = body.compactMap { key, est -> (String, Int)? in
            guard let pct = est.recoveryPercent, pct < 68 else { return nil }
            return (key, pct)
        }.sorted { $0.1 < $1.1 }.first

        if let active = training.active {
            return "\(active.title) is in progress (\(active.completedCount)/\(active.targetCount) sets). Tap play to pick up right where you left off."
        }
        if let score = readiness.score, score < 55 {
            return "Estimated readiness is \(score)%. Today's schedule favors lighter effort and steady recovery."
        }
        if let (muscle, pct) = fatigued {
            let name = ActivityAnatomy.names[muscle] ?? muscle
            return "\(name) are around \(pct)% estimated recovery—today's plan balances workload across fresher muscle groups."
        }
        if let plan = todayPlan {
            let intensity = training.estimatedIntensity(for: plan)
            return "\(plan.title) is scheduled today (\(intensity.rawValue.lowercased()) intensity) to keep your weekly balance on track."
        }
        if let next = training.plan.first(where: { $0.date > today && !$0.items.isEmpty }) {
            let dayName = next.date.formatted(.dateTime.weekday(.wide))
            return "Planned recovery today preserves your consistency streak ahead of \(next.title) on \(dayName)."
        }
        return "Your adaptive plan builds from your completed sets, equipment, and daily check-ins."
    }

    static func reply(_ topic: CoachTopic, question: String, data: AppData, now: Date = Date()) -> CoachReply {
        let training = data.training
        let calendar = Calendar.current
        let next = training.plan.first { $0.date >= calendar.startOfDay(for: now) }
        let q = question.lowercased()
        let named = training.exercises
            .filter { item in ([item.name] + item.aliases).contains { q.contains($0.lowercased()) } }
            .sorted { $0.name.count > $1.name.count }
            .first

        // Multi-constraint compound detection (e.g. "I only have 20 minutes today and no dumbbells")
        if topic != .medical && topic != .instantWorkout {
            var compoundEdits: [CoachEdit] = []
            var notes: [String] = []
            if let mins = q.split(whereSeparator: { !$0.isNumber }).compactMap({ Int($0) }).first(where: { (10...90).contains($0) }),
               (q.contains("min") || q.contains("only have") || q.contains("short")),
               let targetDay = next {
                compoundEdits.append(.shorten(targetDay.date, mins))
                notes.append("trim \(targetDay.title) to \(mins) min")
            }
            if q.contains("no dumbbell") || q.contains("no weights") || q.contains("no equipment") || q.contains("bodyweight only") || q.contains("no gym") {
                compoundEdits.append(.switchLocation("bodyweight"))
                notes.append("switch to Bodyweight")
            } else if q.contains("at home") && training.profile.locationID != "home" {
                compoundEdits.append(.switchLocation("home"))
                notes.append("switch to Home equipment")
            }
            var jointMoves: Set<TrainingMovement> = []
            if q.contains("knee") { jointMoves.formUnion([.squat, .lunge]) }
            if q.contains("shoulder") { jointMoves.insert(.overhead) }
            if q.contains("lower back") || q.contains("back hurts") { jointMoves.insert(.hinge) }
            if !jointMoves.isEmpty {
                compoundEdits.append(.restrictMovements(jointMoves, add: true))
                notes.append("protect sensitive joints")
            }
            if compoundEdits.count >= 2 {
                return .init(
                    text: "Got it — I can apply all \(compoundEdits.count) adjustments together: \(notes.joined(separator: ", ")). Tap below to update your plan (you can undo anytime).",
                    edit: .compound(compoundEdits, label: "Apply all \(compoundEdits.count) adjustments")
                )
            }
        }

        switch topic {
        case .splitChange:
            let chosen: TrainingSplit = {
                if q.contains("push") || q.contains("ppl") { return .pushPullLegs }
                if q.contains("upper") || q.contains("lower") { return .upperLower }
                if q.contains("full") { return .fullBody }
                return .pushPullLegs
            }()
            return .init(
                text: "I can switch your weekly training split to **\(chosen.rawValue)** and rebuild your entire week with real compound lifts and 3–4 working sets. Tap below to apply (you can undo anytime).",
                edit: .setSplit(chosen)
            )

        case .instantWorkout:
            // Detect targeted body-part or fat-loss workout requests
            let eligiblePool = training.exercises.filter(training.eligible)
            if q.contains("fat") || q.contains("shred") || q.contains("burn") || q.contains("hiit") {
                let focus: AdaptiveFocus = .conditioning
                let mins = q.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }.first(where: { (10...90).contains($0) }) ?? 30
                let preview = training.buildAdaptiveDay(focus: focus, minutes: mins, preset: .harder, date: now, now: now, calendar: calendar)
                let names = preview.items.compactMap { training.exercise(id: $0.exerciseID)?.name }.joined(separator: " · ")
                return .init(
                    text: "Built a high-output **\(mins)-minute Fat-Loss Metabolic Session**:\n\n\(names)\n\nTap below to launch straight into Set 1.",
                    edit: .startInstantWorkout(focus: focus, minutes: mins, preset: .harder)
                )
            }
            if q.contains("chest") || q.contains("push") {
                let targetMuscles: Set<String> = ["chest", "frontDelts", "triceps"]
                let picks = eligiblePool.filter { !targetMuscles.isDisjoint(with: $0.primaryMuscles) && $0.id != "wall-push" && $0.id != "knee-push" }
                let ids = Array(picks.prefix(5).map(\.id))
                if ids.count >= 3 {
                    let names = ids.compactMap { training.exercise(id: $0)?.name }.joined(separator: " · ")
                    return .init(
                        text: "Built a targeted **Push · Chest & Triceps** workout using your available gear:\n\n\(names)\n\nTap below to jump straight into set 1.",
                        edit: .buildTargetedWorkout(title: "Chest & Triceps Push", exerciseIDs: ids)
                    )
                }
            } else if q.contains("back") || q.contains("pull") {
                let targetMuscles: Set<String> = ["lats", "upperBack", "biceps", "rearDelts"]
                let picks = eligiblePool.filter { !targetMuscles.isDisjoint(with: $0.primaryMuscles) && $0.id != "prone-w" }
                let ids = Array(picks.prefix(5).map(\.id))
                if ids.count >= 3 {
                    let names = ids.compactMap { training.exercise(id: $0)?.name }.joined(separator: " · ")
                    return .init(
                        text: "Built a targeted **Pull · Back & Biceps** workout using your available gear:\n\n\(names)\n\nTap below to jump straight into set 1.",
                        edit: .buildTargetedWorkout(title: "Back & Biceps Pull", exerciseIDs: ids)
                    )
                }
            } else if q.contains("arm") || q.contains("bicep") || q.contains("tricep") || q.contains("shoulder") {
                let targetMuscles: Set<String> = ["biceps", "triceps", "sideDelts", "frontDelts", "rearDelts"]
                let picks = eligiblePool.filter { !targetMuscles.isDisjoint(with: $0.primaryMuscles) }
                let ids = Array(picks.prefix(5).map(\.id))
                if ids.count >= 3 {
                    let names = ids.compactMap { training.exercise(id: $0)?.name }.joined(separator: " · ")
                    return .init(
                        text: "Built a targeted **Shoulders & Arms** hypertrophy session:\n\n\(names)\n\nTap below to start.",
                        edit: .buildTargetedWorkout(title: "Shoulders & Arms", exerciseIDs: ids)
                    )
                }
            }
            let focus: AdaptiveFocus = {
                if q.contains("upper") || q.contains("chest") || q.contains("arms") || q.contains("back") || q.contains("shoulder") { return .upper }
                if q.contains("lower") || q.contains("leg") || q.contains("glute") || q.contains("squat") { return .lower }
                if q.contains("core") || q.contains("abs") { return .core }
                if q.contains("mobil") || q.contains("stretch") || q.contains("recover") { return .mobility }
                if q.contains("cardio") || q.contains("condition") || q.contains("hiit") || q.contains("sweat") { return .conditioning }
                if q.contains("full") { return .fullBody }
                return .recommended
            }()
            let mins = q.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }.first(where: { (10...90).contains($0) }) ?? min(45, training.profile.maxMinutes)
            let preset: LiveIntensityPreset = q.contains("hard") || q.contains("intense") ? .harder : (q.contains("light") || q.contains("easy") ? .lighter : .normal)
            let preview = training.buildAdaptiveDay(focus: focus, minutes: mins, preset: preset, date: now, now: now, calendar: calendar)
            let names = preview.items.compactMap { training.exercise(id: $0.exerciseID)?.name }.joined(separator: " · ")
            return .init(
                text: "I built a live \(preview.minutes)-minute **\(preview.title)** adapted to your equipment and muscle recovery:\n\n\(names)\n\nTap below to launch straight into the guided player.",
                edit: .startInstantWorkout(focus: focus, minutes: mins, preset: preset)
            )

        case .scheduleDays:
            let dayNames = calendar.weekdaySymbols
            let namedDays = Set((1...7).filter { q.contains(dayNames[$0 - 1].lowercased()) || q.contains(calendar.shortWeekdaySymbols[$0 - 1].lowercased()) })
            let requestedCount = q.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }.first(where: { (1...7).contains($0) })
            let newDays: Set<Int>
            if !namedDays.isEmpty {
                newDays = namedDays
            } else if let count = requestedCount {
                newDays = OnboardingInterpreter.suggestedWeekdays(count: count)
            } else {
                let nextCount = training.profile.weekdays.count >= 5 ? 3 : training.profile.weekdays.count + 1
                newDays = OnboardingInterpreter.suggestedWeekdays(count: nextCount)
            }
            let list = newDays.sorted().map { calendar.shortWeekdaySymbols[$0 - 1] }.joined(separator: ", ")
            return .init(
                text: "Update your weekly calendar to \(newDays.count) training days (\(list))? Remaining days automatically become streak-preserving recovery days.",
                edit: .setWeekdays(newDays)
            )

        case .sessionLength:
            let mins = q.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }.first(where: { (10...120).contains($0) }) ?? 30
            return .init(
                text: "Set your default session duration cap to \(mins) minutes across the whole program? Your weekly calendar will rebuild cleanly to fit.",
                edit: .setMaxMinutes(mins)
            )

        case .jointProtect:
            if q.contains("clear") || q.contains("remove") {
                return .init(
                    text: "Clear your active movement restrictions and restore all eligible exercises?",
                    edit: .restrictMovements(training.profile.restricted, add: false)
                )
            }
            var moves = Set<TrainingMovement>()
            if q.contains("knee") { moves.formUnion([.squat, .lunge]) }
            if q.contains("shoulder") { moves.insert(.overhead) }
            if q.contains("back") { moves.insert(.hinge) }
            if q.contains("run") || q.contains("impact") || q.contains("ankle") { moves.insert(.run) }
            if moves.isEmpty { moves.insert(.squat) }
            let labels = moves.map(\.rawValue).sorted().joined(separator: ", ")
            return .init(
                text: "I can protect that area by excluding \(labels) movements and rebuilding your plan with safe alternatives.",
                edit: .restrictMovements(moves, add: true)
            )

        case .experienceLevel:
            let target: TrainingExperience
            if q.contains("advanced") || q.contains("harder") || q.contains("too easy") {
                target = training.profile.experience == .beginner ? .intermediate : .advanced
            } else if q.contains("beginner") || q.contains("easier") {
                target = .beginner
            } else {
                target = .intermediate
            }
            return .init(
                text: "Switch your training tier to \(target.rawValue)? This unlocks appropriate exercise progressions and adjusts working volume across your program.",
                edit: .setExperience(target)
            )

        case .checkinLog:
            let numbers = q.split(whereSeparator: { !$0.isNumber && $0 != "." }).compactMap { Double($0) }
            let sleep = q.contains("sleep") || q.contains("slept") ? numbers.first(where: { (1...16).contains($0) }) : nil
            let energy: Int? = {
                if q.contains("exhausted") || q.contains("terrible") { return 1 }
                if q.contains("tired") || q.contains("low") || q.contains("sore") { return 2 }
                if q.contains("great") || q.contains("high") || q.contains("strong") { return 5 }
                return sleep != nil && (sleep ?? 8) < 6 ? 2 : 3
            }()
            let summary = [sleep.map { "\($0.formatted(.number.precision(.fractionLength(0...1))))h sleep" }, energy.map { "energy \($0)/5" }].compactMap { $0 }.joined(separator: ", ")
            return .init(
                text: "I can log today's check-in (\(summary)) and immediately recalibrate today's workout intensity to match how you feel.",
                edit: .logCheckIn(sleepHours: sleep, energy: energy)
            )

        case .plan:
            if let next {
                let names = next.items.compactMap { training.exercise(id: $0.exerciseID)?.name }.joined(separator: ", ")
                let intensity = training.estimatedIntensity(for: next).rawValue
                return .init(text: "\(next.date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())) · \(next.title) (\(next.minutes) min · \(intensity) intensity).\n\nExercises: \(names).\n\n\(next.reason)")
            }
            return .init(text: "No upcoming sessions fit your current settings. Review your available days, equipment, and movement restrictions in Plan → View Plan.")

        case .overview:
            let program = training.programSummary(now: now, calendar: calendar)
            let goals = program.objectives.map(\.rawValue).joined(separator: ", ")
            let upcoming = training.plan.prefix(4).map {
                "• \($0.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())): \($0.title) (\($0.minutes) min)"
            }.joined(separator: "\n")
            let scheduleText = upcoming.isEmpty ? "No sessions currently scheduled." : upcoming
            return .init(text: "\(program.name) — Week \(program.currentWeek) of \(program.totalWeeks).\nFocus: \(goals).\nThis week: \(program.completedThisWeek) of \(program.targetThisWeek) training days complete.\n\n\(scheduleText)")

        case .adjust:
            if q.contains("harder") || q.contains("push") || q.contains("more intense") {
                let focus: AdaptiveFocus = .recommended
                return .init(
                    text: "Ready to push? I can launch a stepped-up harder adaptive session right now with extra working volume and tighter rest.",
                    edit: .startInstantWorkout(focus: focus, minutes: training.profile.maxMinutes, preset: .harder)
                )
            }
            guard let next else {
                return .init(
                    text: "Want to train today? I can build an adaptive session right now scaled to your equipment and recovery.",
                    edit: .startInstantWorkout(focus: .recommended, minutes: min(30, training.profile.maxMinutes), preset: q.contains("light") || q.contains("easy") ? .lighter : .normal)
                )
            }
            let readiness = data.activity.readiness(on: now, training: training).score
            if let score = readiness, score < 65, next.minutes > 15, training.active?.planDate != next.date {
                let target = max(10, next.minutes * 2 / 3)
                return .init(
                    text: "Your estimated readiness is \(score)%. I can shorten \(next.title) to \(target) minutes so you stay consistent without excess fatigue.",
                    edit: .shorten(next.date, target)
                )
            }
            if next.minutes > 15, training.active?.planDate != next.date {
                let target = max(10, next.minutes * 2 / 3)
                return .init(
                    text: "I can shorten \(next.title) to \(target) minutes, make it harder, swap exercises, switch equipment, change your weekly days, or build a fresh instant workout. Want to trim it to \(target) min?",
                    edit: .shorten(next.date, target)
                )
            }
            return .init(text: "Tell me what you want: start a 20-min upper/lower/mobility workout now, change your days per week, protect a joint, swap an exercise, or switch equipment.")

        case .equipment:
            let currentID = training.profile.locationID
            let fallback: TrainingLocation?
            if q.contains("home") {
                fallback = training.profile.locations.first { $0.id == "home" && $0.id != currentID }
                    ?? training.profile.locations.first { $0.id == "bodyweight" && $0.id != currentID }
            } else if q.contains("gym") {
                fallback = training.profile.locations.first { $0.id == "gym" && $0.id != currentID }
                    ?? training.profile.locations.first { $0.id == "limited" && $0.id != currentID }
            } else {
                fallback = training.profile.locations.first { $0.id == "bodyweight" && $0.id != currentID }
                    ?? training.profile.locations.first { $0.id == "home" && $0.id != currentID }
            }
            if let fallback {
                return .init(
                    text: "Switch your active equipment profile to \(fallback.name)? The planner will rebuild your upcoming week using only movements available there.",
                    edit: .switchLocation(fallback.id)
                )
            }
            return .init(text: "You're already using your Bodyweight equipment profile, so every planned exercise requires no extra gear. You can add custom locations in Profile → Training profile.")

        case .reschedule:
            guard let next, training.active?.planDate != next.date else {
                return .init(text: "There's no upcoming unstarted session to reschedule right now.")
            }
            let dayNames = calendar.weekdaySymbols
            let mentioned = (1...7).first { q.contains(dayNames[$0 - 1].lowercased()) }
            let openDays = (1...7).filter { !training.profile.weekdays.contains($0) }
            let chosen = mentioned.flatMap { openDays.contains($0) ? $0 : nil } ?? openDays.first
            guard let targetDay = chosen else {
                return .init(text: "Every weekday is already enabled in your schedule. Adjust available days in Profile → Training profile.")
            }
            let fromName = dayNames[calendar.component(.weekday, from: next.date) - 1]
            let toName = dayNames[targetDay - 1]
            return .init(
                text: "Move your \(fromName) session (\(next.title)) to \(toName)? This updates your weekly schedule cleanly without doubling up workouts.",
                edit: .reschedule(targetDay)
            )

        case .readiness:
            let estimate = data.activity.readiness(on: now, training: training)
            let label = estimate.score.map { "Estimated readiness: \($0)%." } ?? "There isn't enough history to estimate readiness today."
            return .init(text: ([label] + estimate.reasons).joined(separator: "\n\n"))

        case .goal:
            let targetGoal: TrainingGoal
            if q.contains("fat") || q.contains("lose") || q.contains("weight") || q.contains("shred") || q.contains("cut") || q.contains("lean") || q.contains("recomp") || q.contains("burn") {
                targetGoal = .fatLoss
            }
            else if q.contains("strength") { targetGoal = .strength }
            else if q.contains("muscle") || q.contains("hypertrophy") { targetGoal = .muscle }
            else if q.contains("run") { targetGoal = .running }
            else if q.contains("cardio") || q.contains("endurance") { targetGoal = .endurance }
            else if q.contains("mobility") || q.contains("flex") { targetGoal = .mobility }
            else if q.contains("bodyweight") { targetGoal = .bodyweight }
            else { targetGoal = .strength }
            let detail = targetGoal == .fatLoss
                ? "Switch your plan to **Fat Loss & Conditioning**? This pairs compound strength lifts (to protect lean muscle) with metabolic conditioning finishers across your weekly schedule."
                : "Set **\(targetGoal.rawValue)** as your primary goal? Your upcoming weekly sessions will rebuild immediately to match."
            return .init(
                text: detail,
                edit: .prioritizeGoal(targetGoal)
            )

        case .muscle:
            let body = BodyAnalytics.analyze(training, asOf: now, calendar: calendar)
            let aliases: [(String, [String])] = [
                ("legs", ["quadriceps", "hamstrings", "glutes", "calves"]),
                ("quad", ["quadriceps"]), ("hamstring", ["hamstrings"]), ("glute", ["glutes"]), ("calf", ["calves"]), ("calves", ["calves"]),
                ("chest", ["chest"]), ("pectoral", ["chest"]),
                ("back", ["lats", "rhomboids", "traps", "spinalErectors"]), ("lat", ["lats"]),
                ("shoulder", ["frontDelts", "sideDelts", "rearDelts"]), ("delt", ["frontDelts", "sideDelts", "rearDelts"]),
                ("arm", ["biceps", "triceps", "forearms"]), ("bicep", ["biceps"]), ("tricep", ["triceps"]),
                ("core", ["abdominals", "obliques"]), ("abs", ["abdominals"])
            ]
            let matchedKeys = aliases.first(where: { q.contains($0.0) })?.1 ?? []
            let reports = matchedKeys.compactMap { key -> String? in
                guard let est = body[key], let pct = est.recoveryPercent else { return nil }
                let label = ActivityAnatomy.names[key] ?? key
                let hours = (est.estimatedHours ?? 0) > 0 ? " (~\(est.estimatedHours ?? 0)h to 90%)" : " (ready)"
                return "• \(label): \(pct)% est. recovery\(hours), \(ActivityUnits.number(est.direct + est.indirect)) weighted sets this week"
            }
            if !reports.isEmpty {
                return .init(text: "Estimated muscle recovery from your logged sets:\n\n" + reports.joined(separator: "\n") + "\n\nThese are training-load heuristics—use soreness and energy alongside them.")
            }
            return .init(text: "No recent logged sets found for that muscle group yet. Once you confirm sets targeting those muscles, I'll estimate their recovery and weekly volume here.")

        case .progress:
            guard let last = training.history.max(by: { $0.startedAt < $1.startedAt }) else {
                return .init(text: "Your training history starts with your first confirmed set and finished session. Once you log workouts, I'll track volume, streaks, and personal records here.")
            }
            let index = ActivityIndex(training: training, activity: data.activity, calendar: calendar)
            let streak = index.streak(asOf: now, recoveryDays: data.activity.recoveryDays)
            return .init(text: "You've logged \(training.history.count) completed sessions and \(index.records.count) exercise records, with a current streak of \(streak.current) active days.\n\nLatest session: \(last.title) on \(last.startedAt.formatted(date: .abbreviated, time: .omitted)) (\(last.sets.count) confirmed sets).")

        case .fuel:
            let todayNutrition = data.nutrition.summary(on: now, calendar: calendar)
            if todayNutrition.foodCount > 0 || todayNutrition.waterML > 0 {
                var lines: [String] = []
                if let kcal = todayNutrition.nutrients.energyKcal { lines.append("Calories: \(Int(kcal.rounded())) kcal") }
                if let p = todayNutrition.nutrients.proteinGrams { lines.append("Protein: \(ActivityUnits.number(p)) g") }
                if let c = todayNutrition.nutrients.carbohydrateGrams { lines.append("Carbs: \(ActivityUnits.number(c)) g") }
                if let f = todayNutrition.nutrients.fatGrams { lines.append("Fat: \(ActivityUnits.number(f)) g") }
                if todayNutrition.waterML > 0 {
                    lines.append("Water: \(NutritionView.waterText(todayNutrition.waterML, metric: data.preferences.metric))")
                }
                let summaryLine = lines.isEmpty ? "\(todayNutrition.foodCount) foods logged today." : lines.joined(separator: " · ")
                let ideaNote = data.nutrition.mealIdea(on: now).map { "\n\nNext meal idea: \($0.name) (\($0.ingredients))." } ?? ""
                return .init(text: "Today's logged fueling (\(todayNutrition.foodCount) items):\n\(summaryLine)\(ideaNote)")
            }
            if let idea = data.nutrition.mealIdea(on: now) {
                return .init(text: "Nothing logged in Nutrient yet today.\n\nIdea: \(idea.name)\n\(idea.ingredients)\n\(idea.preparation)")
            }
            return .init(text: "Choose a familiar meal that fits your dietary preferences and stay hydrated around training. Log meals quickly in the Nutrient tab.")

        case .shorten:
            guard let next else { return reply(.plan, question: question, data: data, now: now) }
            let cap = q.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }.first ?? max(5, next.minutes * 2 / 3)
            guard cap >= 5, cap < next.minutes, training.active?.planDate != next.date else {
                return .init(text: "Your next planned session is \(next.minutes) minutes. Choose a shorter duration of at least 5 minutes before starting.")
            }
            return .init(
                text: "Shorten \(next.title) on \(next.date.formatted(date: .abbreviated, time: .omitted)) to \(cap) minutes? The planner will trim volume cleanly to fit.",
                edit: .shorten(next.date, cap)
            )

        case .swap:
            guard let next else { return reply(.plan, question: question, data: data, now: now) }
            for item in next.items where named == nil || named?.id == item.exerciseID {
                if let alt = training.substitutions(for: item.exerciseID).first(where: { e in !next.items.contains { $0.exerciseID == e.id } }) {
                    let old = training.exercise(id: item.exerciseID)?.name ?? item.exerciseID
                    return .init(
                        text: "Replace \(old) with \(alt.name) in \(next.title)? It matches your equipment, experience, and movement restrictions.",
                        edit: .swap(next.date, item.exerciseID, alt.id)
                    )
                }
            }
            return .init(text: "I couldn't find another compatible substitute for that movement with your current equipment. Open the session in View Plan to inspect all available exercises.")

        case .technique:
            guard let e = named ?? next?.items.first.flatMap({ training.exercise(id: $0.exerciseID) }) else {
                return .init(text: "Ask about an exercise by name, or open the Exercise library under Plan → View Plan.")
            }
            return .init(text: "\(e.name)\n\n\(e.instructions)\n\nWatch for: \(e.mistake)")

        case .progression:
            return .init(text: "Confirm completed sets and rate your perceived effort. The planner gradually adds reps or load after repeated comfortable sets, holds steady when effort is high, and eases off after unusually demanding sessions.")

        case .rest:
            if let first = next?.items.first, let e = training.exercise(id: first.exerciseID) {
                return .init(text: "\(e.name) includes \(first.rest) seconds of planned rest. Confirming a set starts the countdown automatically—take extra time whenever you need it.")
            }
            return .init(text: "Confirming a set starts its rest countdown automatically. Resume when your breathing and form feel ready.")

        case .medical:
            return .init(text: "For pain, symptoms, or an injury, pause the aggravating activity and consult a qualified clinician. I can help you adapt your schedule around movement restrictions or keep tracking recovery and fueling.")

        case .help:
            return .init(text: "Try asking me to:\n• \"Give me a 20 min upper body workout right now\"\n• \"Switch me to 5 days a week\" or \"Keep all workouts under 30 min\"\n• \"I slept 5 hours and feel tired\" (logs check-in & adapts today)\n• \"Protect my knees\" or \"Switch to dumbbells / bodyweight\"\n• \"Swap an exercise\", \"Make it harder\", or \"How recovered are my legs?\"")
        }
    }

    static func contextBrief(data: AppData, now: Date = Date()) -> String {
        let training = data.training
        let program = training.programSummary(now: now)
        let readiness = data.activity.readiness(on: now, training: training)
        let nutrition = data.nutrition.summary(on: now)
        let next = training.plan.first { $0.date >= Calendar.current.startOfDay(for: now) }
        var lines: [String] = [
            "Program: \(program.name), Week \(program.currentWeek)/\(program.totalWeeks), \(program.completedThisWeek)/\(program.targetThisWeek) workouts complete this week.",
            "Completed sessions total: \(training.history.count).",
            "Active location: \(training.profile.locations.first { $0.id == training.profile.locationID }?.name ?? "Bodyweight")."
        ]
        if let next {
            let names = next.items.compactMap { training.exercise(id: $0.exerciseID)?.name }.joined(separator: ", ")
            lines.append("Next workout: \(next.title) (\(next.minutes) min) — \(names).")
        }
        if let r = readiness.score { lines.append("Estimated readiness: \(r)%.") }
        if nutrition.foodCount > 0 {
            let kcal = nutrition.nutrients.energyKcal.map { "\(Int($0.rounded())) kcal" } ?? "unknown kcal"
            let prot = nutrition.nutrients.proteinGrams.map { "\(ActivityUnits.number($0)) g protein" } ?? "unknown protein"
            lines.append("Nutrition today: \(nutrition.foodCount) foods (\(kcal), \(prot)).")
        }
        if let weightKg = data.activity.latestBodyWeightKg {
            let metric = data.preferences.metric
            let shown = metric ? weightKg : weightKg / 0.45359237
            let unit = metric ? "kg" : "lb"
            var wLine = "Latest body weight: \(shown.formatted(.number.precision(.fractionLength(1)))) \(unit)"
            if let deltaKg = data.activity.bodyWeightDeltaKg(days: 30, asOf: now) {
                let dShown = metric ? deltaKg : deltaKg / 0.45359237
                wLine += " (30d change: \(dShown > 0 ? "+" : "")\(dShown.formatted(.number.precision(.fractionLength(1)))) \(unit))"
            }
            lines.append(wLine + ".")
        }
        let prs = training.personalRecordsWall(limit: 4)
        if !prs.isEmpty {
            let metric = data.preferences.metric
            let unit = metric ? "kg" : "lb"
            let prList = prs.map { pr -> String in
                if let orm = pr.estimated1RMKg {
                    let val = metric ? orm : orm / 0.45359237
                    return "\(pr.exerciseName) est. 1RM \(Int(val.rounded())) \(unit)"
                }
                return "\(pr.exerciseName) best \(TrainingFormat.result(pr.bestSet, metric: metric))"
            }.joined(separator: "; ")
            lines.append("Top PRs: \(prList).")
        }
        if !training.savedRoutines.isEmpty {
            let routineNames = training.savedRoutines.prefix(5).map(\.title).joined(separator: ", ")
            lines.append("Saved routines: \(routineNames).")
        }
        return lines.joined(separator: "\n")
    }
}
