import Foundation
import FitnessCore

enum CoachTopic: String, CaseIterable {
    case plan, overview, adjust, goal, readiness, muscle, progress, fuel, shorten, swap, equipment, reschedule, technique, progression, rest, medical, help

    static func local(_ text: String, training: TrainingState) -> Self {
        let q = text.lowercased()
        func has(_ words: [String]) -> Bool { words.contains { q.contains($0) } }
        if has(["pain", "injur", "diagnos", "faint", "dizz", "illness", "starv", "weight loss", "deficit"]) { return .medical }
        if has(["focus on", "prioritiz", "more strength", "more muscle", "more cardio", "more running", "more mobility", "change my goal"]) { return .goal }
        if has(["equipment", "no gym", "bodyweight only", "travel", "at home", "usual equipment", "no weights"]) { return .equipment }
        if has(["reschedul", "move my workout", "different day", "another day", "skip today", "move to"]) { return .reschedule }
        if has(["swap", "substitut", "replace", "alternative"]) { return .swap }
        if has(["shorter", "shorten", "less time", "only have", "minutes today", "quick workout"]) { return .shorten }
        if has(["overview", "program", "schedule", "full week", "this week"]) { return .overview }
        if has(["adjust", "lighter", "easier", "harder", "modify plan", "change plan"]) { return .adjust }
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

enum CoachEdit: Equatable {
    case shorten(Date, Int)
    case swap(Date, String, String)
    case switchLocation(String)
    case reschedule(Int)
    case prioritizeGoal(TrainingGoal)

    var actionTitle: String {
        switch self {
        case .shorten(_, let min): return "Shorten to \(min) min"
        case .swap: return "Apply exercise swap"
        case .switchLocation: return "Switch equipment & update plan"
        case .reschedule: return "Move session & update plan"
        case .prioritizeGoal(let goal): return "Prioritize \(goal.rawValue)"
        }
    }

    func apply(to state: inout TrainingState) -> Bool {
        switch self {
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
            state.profile.goals[goal] = 3
            state.refreshPlan(now: Date())
            return true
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
                CoachQuickPrompt(icon: "dumbbell", label: "Today's workout", text: hasToday ? "Explain today's workout" : "Explain my next workout"),
                CoachQuickPrompt(icon: "slider.horizontal.3", label: "Adjust plan", text: "How should I adjust my plan today?"),
                CoachQuickPrompt(icon: "arrow.triangle.2.circlepath", label: "Exercise swap", text: "Suggest an exercise swap"),
                CoachQuickPrompt(icon: "calendar", label: "Plan overview", text: "Give me my plan overview")
            ]
        }

        var prompts: [CoachQuickPrompt] = []
        if let r = readiness, r < 60 {
            prompts.append(CoachQuickPrompt(icon: "clock", label: "Make it shorter", text: "Make my next workout shorter"))
        } else {
            prompts.append(CoachQuickPrompt(icon: "chart.line.uptrend.xyaxis", label: "How am I progressing?", text: "How am I progressing?"))
        }
        prompts.append(CoachQuickPrompt(icon: "clock", label: "Shorter workout", text: "Make my workout shorter"))
        prompts.append(CoachQuickPrompt(icon: "figure.walk", label: "No usual equipment", text: "I don't have my usual equipment"))
        prompts.append(CoachQuickPrompt(icon: "calendar.badge.clock", label: "Reschedule workout", text: "Reschedule my workout"))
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

        switch topic {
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
            guard let next else { return reply(.overview, question: question, data: data, now: now) }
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
                    text: "We can adjust \(next.title) by trimming it to \(target) minutes, swapping an exercise, switching equipment, or moving it to another day. Want me to shorten it to \(target) minutes?",
                    edit: .shorten(next.date, target)
                )
            }
            return .init(text: "Tell me if you'd like to swap an exercise, switch to bodyweight equipment, or move your next session to a different weekday.")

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
            if q.contains("strength") { targetGoal = .strength }
            else if q.contains("muscle") || q.contains("hypertrophy") { targetGoal = .muscle }
            else if q.contains("run") { targetGoal = .running }
            else if q.contains("cardio") || q.contains("endurance") { targetGoal = .endurance }
            else if q.contains("mobility") || q.contains("flex") { targetGoal = .mobility }
            else if q.contains("bodyweight") { targetGoal = .bodyweight }
            else { targetGoal = .strength }
            return .init(
                text: "Set \(targetGoal.rawValue) as a High priority goal? The planner will shift your upcoming weekly sessions toward \(targetGoal.rawValue.lowercased()).",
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
            return .init(text: "Ask about today's workout, your weekly plan, muscle recovery, logged nutrition, or exercise technique. I can also shorten a session, swap an exercise, switch equipment, prioritize a goal, or reschedule a workout day.")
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
        return lines.joined(separator: "\n")
    }
}
