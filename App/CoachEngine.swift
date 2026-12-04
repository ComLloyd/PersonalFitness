import Foundation
import FitnessCore

enum CoachTopic: String, CaseIterable {
    case plan, readiness, progress, fuel, shorten, swap, technique, progression, rest, medical, help
    static func local(_ text: String, training: TrainingState) -> Self {
        let q = text.lowercased()
        func has(_ words: [String]) -> Bool { words.contains { q.contains($0) } }
        if has(["pain","injur","diagnos","faint","dizz","illness","starv","weight loss","deficit"]) { return .medical }
        if has(["swap","substitut","replace","alternative"]) { return .swap }
        if has(["shorter","shorten","less time","only have","minutes today"]) { return .shorten }
        if has(["eat","meal","fuel","hydration","protein","nutrition"]) { return .fuel }
        if has(["sleep","tired","readiness","sore","recover"]) { return .readiness }
        if has(["rest","pause","break between"]) { return .rest }
        if has(["heavier","progression","increase","effort","overload","plateau"]) { return .progression }
        if has(["record","history","progress","last workout","how many"]) { return .progress }
        if has(["form","technique","how do i","how to"]) || training.exercises.contains(where: { q.contains($0.name.lowercased()) }) { return .technique }
        if has(["plan","next","today","week","train","workout"]) { return .plan }
        return .help
    }
}
enum CoachEdit {
    case shorten(Date, Int), swap(Date, String, String)
    func apply(to state: inout TrainingState) -> Bool {
        switch self {
        case .shorten(let day, let minutes):
            guard day == state.plan.first?.date else { return false }
            return state.shortenNextSession(to: minutes)
        case .swap(let day, let old, let new):
            return state.substitute(planDate: day, exerciseID: old, with: new)
        }
    }
}
struct CoachReply {
    let text: String
    var edit: CoachEdit?
}
enum CoachEngine {
    static func reply(_ topic: CoachTopic, question: String, data: AppData, now: Date = Date()) -> CoachReply {
        let training = data.training
        let next = training.plan.first { $0.date >= Calendar.current.startOfDay(for: now) }
        let q = question.lowercased()
        let named = training.exercises.filter { item in ([item.name] + item.aliases).contains { q.contains($0.lowercased()) } }.sorted { $0.name.count > $1.name.count }.first
        let text: String
        switch topic {
        case .plan:
            if let next {
                let names = next.items.compactMap { training.exercise(id: $0.exerciseID)?.name }.joined(separator: ", ")
                text = "\(next.date.formatted(date: .abbreviated, time: .omitted)) · \(next.title), about \(next.minutes) minutes.\n\n\(names).\n\n\(next.reason)"
            } else { text = "No upcoming sessions fit your current settings. Review your available days, equipment and movement restrictions in Profile." }
        case .readiness:
            let estimate = data.activity.readiness(on: now, training: training)
            let label = estimate.score.map { "Estimated readiness: \($0)/100." } ?? "There isn’t enough history to estimate readiness today."
            text = ([label] + estimate.reasons).joined(separator: "\n\n")
        case .progress:
            guard let last = training.history.max(by: { $0.startedAt < $1.startedAt }) else { return .init(text: "Your training history starts with your first confirmed set and finished session.") }
            text = "You’ve logged \(training.history.count) training sessions. Your latest was \(last.title) on \(last.startedAt.formatted(date: .abbreviated, time: .omitted)), with \(last.sets.count) confirmed sets."
        case .fuel:
            if let idea = data.nutrition.mealIdea(on: now) { text = "\(idea.name)\n\n\(idea.ingredients)\n\n\(idea.preparation) Check ingredient labels against your restrictions." }
            else { text = "Choose a familiar meal that fits your dietary restrictions. Save its ingredients in Nutrition to reuse it after training." }
        case .shorten:
            guard let next else { return reply(.plan, question: question, data: data, now: now) }
            let cap = q.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }.first ?? max(5,next.minutes * 2 / 3)
            guard cap >= 5, cap < next.minutes, training.active?.planDate != next.date else {
                return .init(text: "Your next planned session is \(next.minutes) minutes. Choose a shorter duration of at least five minutes before starting.")
            }
            return .init(text: "Shorten \(next.title) on \(next.date.formatted(date: .abbreviated, time: .omitted)) to \(cap) minutes? The planner will reduce the work to fit.", edit: .shorten(next.date,cap))
        case .swap:
            guard let next else { return reply(.plan, question: question, data: data, now: now) }
            for item in next.items where named == nil || named?.id == item.exerciseID {
                if let alt = training.substitutions(for: item.exerciseID).first(where: { e in !next.items.contains { $0.exerciseID == e.id } }) {
                    let old = training.exercise(id: item.exerciseID)?.name ?? item.exerciseID
                    return .init(text: "Replace \(old) with \(alt.name) in your next session? It fits your equipment, experience and movement restrictions.", edit: .swap(next.date,item.exerciseID,alt.id))
                }
            }
            text = "I couldn’t find a compatible substitute in that session. Train shows the other exercises available with your equipment."
        case .technique:
            guard let e = named ?? next?.items.first.flatMap({ training.exercise(id: $0.exerciseID) }) else { return .init(text: "Ask about an exercise by name, or open an exercise in the library.") }
            text = "\(e.name)\n\n\(e.instructions)\n\nWatch for this: \(e.mistake)"
        case .progression:
            text = "Log completed sets and rate their effort. The planner can add a repetition after repeated comfortable sets, hold a demanding load steady, or reduce work after unusually hard training."
        case .rest:
            if let first = next?.items.first, let e = training.exercise(id: first.exerciseID) { text = "\(e.name) has \(first.rest) seconds of planned rest. Confirming a set starts the countdown. Take longer if you need it." }
            else { text = "During a workout, confirming a set starts its rest timer. Resume when you feel ready." }
        case .medical:
            text = "For symptoms or an injury, pause the activity that brings them on and ask a qualified clinician for advice. The journal can help you adjust your plan and track regular meals, hydration and recovery."
        case .help:
            text = "Ask why a workout was chosen, how to perform an exercise, what your latest session included, or how to shorten a workout. I can also suggest a meal or an exercise swap."
        }
        return .init(text: text)
    }
}
