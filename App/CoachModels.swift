import Foundation
import Security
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
    // Full conversational coaching response grounded in the user's real journal summary.
    func respond(question: String, context: String, key: String) async throws -> String {
        var request = URLRequest(url: URL(string: "https://openrouter.ai/api/v1/chat/completions")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 22
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let systemPrompt = """
        You are an elite, practical personal strength & conditioning coach inside an iPhone fitness app.
        Give direct, concrete, actionable advice in 3-5 crisp sentences grounded in the user's real training facts below.
        If they ask about programming, exercise selection, sets/reps, recovery, or technique, answer with real coaching expertise.
        Never give medical diagnoses or restrictive dieting advice.
        """
        let userPrompt = "Athlete context:\n\(context)\n\nAthlete message: \(question)"
        let payload: [String: Any] = [
            "model": "openrouter/free",
            "max_tokens": 360,
            "provider": ["max_price": ["prompt": 0, "completion": 0], "data_collection": "deny"],
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": userPrompt]
            ]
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
        return text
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
