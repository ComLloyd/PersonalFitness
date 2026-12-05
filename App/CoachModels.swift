import Foundation
import Security
import FitnessCore
#if canImport(FoundationModels)
import FoundationModels
#endif

enum CoachKey {
    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "journal.private.coach", kSecAttrAccount as String: "OpenRouter"]
    }
    static func read() -> String? {
        var lookup = query
        lookup[kSecReturnData as String] = true
        var value: CFTypeRef?
        guard SecItemCopyMatching(lookup as CFDictionary, &value) == errSecSuccess, let data = value as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
    static func save(_ key: String) throws {
        if key.isEmpty {
            let status = SecItemDelete(query as CFDictionary)
            guard [errSecItemNotFound,errSecSuccess].contains(status) else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
            return
        }
        let changes = [kSecValueData as String: Data(key.utf8), kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly] as [String: Any]
        var status = SecItemUpdate(query as CFDictionary, changes as CFDictionary)
        if status == errSecItemNotFound { status = SecItemAdd(query.merging(changes) { _,new in new } as CFDictionary,nil) }
        guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }
}

enum CoachModels {
    static let instructions = "Classify the user's request. Output exactly one lowercase topic: instantWorkout, scheduleDays, sessionLength, jointProtect, experienceLevel, checkinLog, plan, overview, adjust, goal, readiness, muscle, progress, fuel, shorten, swap, equipment, reschedule, technique, progression, rest, medical, help. Symptoms, injury, dieting or diagnosis use medical. No other text."
    static var available: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) { return SystemLanguageModel.default.availability == .available }
        #endif
        return false
    }
    static func device(_ text: String) async -> CoachTopic? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), available {
            let session = LanguageModelSession(instructions: instructions)
            guard let answer = try? await session.respond(to: text) else { return nil }
            return CoachTopic(rawValue: answer.content.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
        }
        #endif
        return nil
    }

    static func synthesize(question: String, context: String) async -> String? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), available {
            let prompt = """
            You are a concise, grounded personal fitness coach. Answer in 2-4 sentences using ONLY the real journal facts provided below. Never invent numbers, workouts, or medical advice. Do not claim you edited the plan unless a separate app action button is shown.

            Journal facts:
            \(context)

            User question: \(question)
            """
            let session = LanguageModelSession(instructions: "Be concise, practical, encouraging, and strictly grounded in the provided facts.")
            guard let answer = try? await session.respond(to: prompt) else { return nil }
            let trimmed = answer.content.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        #endif
        return nil
    }
}

actor CloudCoach {
    static let shared = CloudCoach()
    private var cache: [String: CoachTopic] = [:]
    struct LLMCoachResult {
        let text: String
        let suggestedEdit: CoachEdit?
    }

    private static func buildMessages(question: String, context: String, history: [CoachMessage]) -> [[String: String]] {
        let systemPrompt = """
        You are an elite, direct, practical personal strength, hypertrophy & fat-loss coach inside an iPhone fitness app.
        Answer ANY fitness, workout, exercise, nutrition, fat-loss, recovery, or programming question naturally and concisely (2-5 punchy sentences, no fluff or robotic disclaimers).
        Use the athlete's real app context below when relevant.
        Never give medical diagnoses or dangerous starvation advice.
        If the user wants to CHANGE their plan, goal, split, schedule, or START a workout right now, append ONE exact tag on the very last line:
        - [ACTION:SET_GOAL:fatLoss|strength|muscle|endurance|running|mobility|bodyweight]
        - [ACTION:SET_SPLIT:pushPullLegs|upperLower|fullBody]
        - [ACTION:START_WORKOUT:recommended|upper|lower|fullBody|conditioning|core|mobility:MINUTES]
        - [ACTION:SET_DURATION:MINUTES]
        - [ACTION:SET_DAYS:COUNT]
        Only append an [ACTION:...] tag when the user is asking to change their plan or start a workout.
        """
        var msgs: [[String: String]] = [
            ["role": "system", "content": systemPrompt],
            ["role": "system", "content": "Athlete journal context:\n\(context)"]
        ]
        for msg in history.suffix(6) {
            msgs.append(["role": msg.isUser ? "user" : "assistant", "content": msg.text])
        }
        msgs.append(["role": "user", "content": question])
        return msgs
    }

    private static func parseActionTag(from raw: String) -> LLMCoachResult {
        let lines = raw.components(separatedBy: .newlines)
        var cleanLines: [String] = []
        var parsedEdit: CoachEdit? = nil

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("[ACTION:") && trimmed.hasSuffix("]") {
                let inner = String(trimmed.dropFirst(8).dropLast(1))
                let parts = inner.split(separator: ":").map(String.init)
                if let verb = parts.first {
                    switch verb {
                    case "SET_GOAL" where parts.count >= 2:
                        let g = parts[1].lowercased()
                        if g.contains("fat") { parsedEdit = .prioritizeGoal(.fatLoss) }
                        else if g.contains("strength") { parsedEdit = .prioritizeGoal(.strength) }
                        else if g.contains("muscle") { parsedEdit = .prioritizeGoal(.muscle) }
                        else if g.contains("run") { parsedEdit = .prioritizeGoal(.running) }
                        else if g.contains("endur") { parsedEdit = .prioritizeGoal(.endurance) }
                        else if g.contains("mobil") { parsedEdit = .prioritizeGoal(.mobility) }
                        else if g.contains("body") { parsedEdit = .prioritizeGoal(.bodyweight) }
                    case "SET_SPLIT" where parts.count >= 2:
                        let s = parts[1].lowercased()
                        if s.contains("push") || s.contains("ppl") { parsedEdit = .setSplit(.pushPullLegs) }
                        else if s.contains("upper") { parsedEdit = .setSplit(.upperLower) }
                        else if s.contains("full") { parsedEdit = .setSplit(.fullBody) }
                    case "START_WORKOUT" where parts.count >= 2:
                        let f = parts[1].lowercased()
                        let focus: AdaptiveFocus = f.contains("upper") ? .upper
                            : f.contains("lower") ? .lower
                            : f.contains("cond") || f.contains("fat") ? .conditioning
                            : f.contains("core") ? .core
                            : f.contains("mob") ? .mobility
                            : f.contains("full") ? .fullBody
                            : .recommended
                        let mins = parts.count >= 3 ? (Int(parts[2]) ?? 35) : 35
                        parsedEdit = .startInstantWorkout(focus: focus, minutes: min(90, max(10, mins)), preset: .normal)
                    case "SET_DURATION" where parts.count >= 2:
                        if let mins = Int(parts[1]), (10...120).contains(mins) {
                            parsedEdit = .setMaxMinutes(mins)
                        }
                    case "SET_DAYS" where parts.count >= 2:
                        if let count = Int(parts[1]), (1...7).contains(count) {
                            parsedEdit = .setWeekdays(OnboardingInterpreter.suggestedWeekdays(count: count))
                        }
                    default: break
                    }
                }
            } else {
                cleanLines.append(line)
            }
        }
        let cleaned = cleanLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return LLMCoachResult(text: cleaned.isEmpty ? raw : cleaned, suggestedEdit: parsedEdit)
    }

    /// Zero-config free LLM (Pollinations OpenAI-compatible endpoint) so the AI answers ANY question out of the box.
    func respondFree(question: String, context: String, history: [CoachMessage]) async throws -> LLMCoachResult {
        var request = URLRequest(url: URL(string: "https://text.pollinations.ai/openai")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let payload: [String: Any] = [
            "model": "openai",
            "max_tokens": 380,
            "messages": Self.buildMessages(question: question, context: context, history: history)
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else { throw CloudError.unavailable }
        struct Reply: Decodable {
            struct Choice: Decodable { struct Message: Decodable { let content: String }; let message: Message }
            let choices: [Choice]
        }
        let text = try JSONDecoder().decode(Reply.self, from: data).choices.first?.message.content.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !text.isEmpty else { throw CloudError.unavailable }
        return Self.parseActionTag(from: text)
    }

    // Full conversational coaching response grounded in the user's real journal summary.
    func respond(question: String, context: String, key: String, history: [CoachMessage] = []) async throws -> LLMCoachResult {
        var request = URLRequest(url: URL(string: "https://openrouter.ai/api/v1/chat/completions")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 22
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let payload: [String: Any] = [
            "model": "openrouter/free",
            "max_tokens": 380,
            "provider": ["max_price": ["prompt": 0, "completion": 0], "data_collection": "deny"],
            "messages": Self.buildMessages(question: question, context: context, history: history)
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { throw CloudError.unavailable }
        struct Reply: Decodable {
            struct Choice: Decodable { struct Message: Decodable { let content: String }; let message: Message }
            let choices: [Choice]
        }
        let text = try JSONDecoder().decode(Reply.self, from: data).choices.first?.message.content.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !text.isEmpty else { throw CloudError.unavailable }
        return Self.parseActionTag(from: text)
    }

    // Only the approved question goes into this request. Workout and health
    // records remain in the deterministic resolver on the phone.
    func topic(for question: String, key: String) async throws -> CoachTopic {
        if let cached = cache[question] { return cached }
        let defaults = UserDefaults.standard
        let day = Calendar.current.startOfDay(for: Date())
        let last = defaults.object(forKey: "cloudQuotaDay") as? Date
        let used = day == last ? defaults.integer(forKey: "cloudQuotaCount") : 0
        guard used < 5 else { throw CloudError.limit }
        defaults.set(day, forKey: "cloudQuotaDay")
        defaults.set(used + 1, forKey: "cloudQuotaCount")
        var request = URLRequest(url: URL(string: "https://openrouter.ai/api/v1/chat/completions")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let payload: [String: Any] = [
            "model": "openrouter/free", "max_tokens": 24,
            "provider": ["max_price": ["prompt": 0, "completion": 0], "data_collection": "deny"],
            "messages": [["role": "system", "content": CoachModels.instructions], ["role":"user","content":question]]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let (data,response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { throw CloudError.unavailable }
        struct Reply: Decodable { struct Choice: Decodable { struct Message: Decodable { let content: String }; let message: Message }; let choices: [Choice] }
        let value = try JSONDecoder().decode(Reply.self, from: data).choices.first?.message.content
        guard let value, let topic = CoachTopic(rawValue: value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) else { throw CloudError.unavailable }
        if cache.count >= 32 { cache.removeAll() }
        cache[question] = topic
        return topic
    }
    enum CloudError: LocalizedError {
        case limit, unavailable
        var errorDescription: String? { self == .limit ? "Daily cloud limit reached." : "Free model unavailable." }
    }
}
