import Foundation
import Security
import SwiftUI

struct AuthUser: Codable, Equatable, Sendable {
    var id: String
    var email: String
    var emailVerified: Bool
    var displayName: String?
    var createdAt: Date?
}

struct AuthSession: Codable, Equatable, Sendable {
    var accessToken: String
    var refreshToken: String
    var expiresAt: Date
    var user: AuthUser
    var isTestSession: Bool = false

    var isExpired: Bool {
        Date() >= expiresAt.addingTimeInterval(-60)
    }
}

struct AuthBackendConfig: Codable, Equatable, Sendable {
    var projectURL: String
    var anonKey: String

    var normalizedBaseURL: URL? {
        let trimmed = projectURL.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !trimmed.isEmpty,
              let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "https",
              url.host != nil else { return nil }
        return url
    }

    var isConfigured: Bool {
        normalizedBaseURL != nil && !anonKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

enum AuthError: LocalizedError {
    case notConfigured
    case invalidEmail
    case weakPassword
    case invalidCredentials
    case emailNotConfirmed
    case networkUnavailable
    case server(String)
    case decodingFailed

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "Connect your free Supabase Auth project first to create or verify an account."
        case .invalidEmail:
            return "Enter a valid email address."
        case .weakPassword:
            return "Password must be at least 8 characters."
        case .invalidCredentials:
            return "Incorrect email or password."
        case .emailNotConfirmed:
            return "Check your inbox and verify your email address before signing in."
        case .networkUnavailable:
            return "Unable to reach the authentication server. Check your internet connection."
        case .server(let message):
            return message
        case .decodingFailed:
            return "Unexpected response from the authentication server."
        }
    }
}

enum AuthKeychain {
    private static let service = "personal.training.journal.auth"

    private static func query(account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }

    static func readData(account: String) -> Data? {
        var lookup = query(account: account)
        lookup[kSecReturnData as String] = true
        var value: CFTypeRef?
        guard SecItemCopyMatching(lookup as CFDictionary, &value) == errSecSuccess else { return nil }
        return value as? Data
    }

    static func saveData(_ data: Data?, account: String) {
        let base = query(account: account)
        guard let data else {
            SecItemDelete(base as CFDictionary)
            return
        }
        let changes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        var status = SecItemUpdate(base as CFDictionary, changes as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(base.merging(changes) { _, new in new } as CFDictionary, nil)
        }
        _ = status
    }

    static func read<T: Decodable>(_ type: T.Type, account: String) -> T? {
        guard let data = readData(account: account) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    static func save<T: Encodable>(_ value: T?, account: String) {
        guard let value, let data = try? JSONEncoder().encode(value) else {
            saveData(nil, account: account)
            return
        }
        saveData(data, account: account)
    }
}

/// Manages real Supabase Auth (GoTrue REST) with Keychain JWT persistence and offline session caching.
@MainActor
final class AccountService: ObservableObject {
    @Published private(set) var session: AuthSession?
    @Published private(set) var config: AuthBackendConfig
    @Published var isBusy = false
    @Published var statusMessage: String?
    @Published var errorMessage: String?

    private static let sessionAccount = "supabase.session.v1"
    private static let configAccount = "supabase.config.v1"

    var isSignedIn: Bool { session != nil }
    var isConfigured: Bool { config.isConfigured }

    var currentUserID: String? { session?.user.id }
    var currentEmail: String { session?.user.email ?? "" }
    var isEmailVerified: Bool { session?.user.emailVerified ?? false }

    init() {
        let savedConfig = AuthKeychain.read(AuthBackendConfig.self, account: Self.configAccount)
        let plistURL = Bundle.main.object(forInfoDictionaryKey: "SUPABASE_URL") as? String ?? ""
        let plistKey = Bundle.main.object(forInfoDictionaryKey: "SUPABASE_ANON_KEY") as? String ?? ""

        if let savedConfig, savedConfig.isConfigured {
            self.config = savedConfig
        } else if !plistURL.isEmpty && !plistKey.isEmpty {
            self.config = AuthBackendConfig(projectURL: plistURL, anonKey: plistKey)
        } else {
            self.config = AuthBackendConfig(projectURL: "", anonKey: "")
        }

        if ProcessInfo.processInfo.arguments.contains("-UITestAuthSession") {
            self.session = AuthSession(
                accessToken: "ui-test-token",
                refreshToken: "ui-test-refresh",
                expiresAt: Date().addingTimeInterval(86_400),
                user: AuthUser(
                    id: "uitest-athlete",
                    email: "athlete@email.com",
                    emailVerified: true,
                    displayName: "Personal Athlete",
                    createdAt: Date()
                ),
                isTestSession: true
            )
        } else {
            self.session = AuthKeychain.read(AuthSession.self, account: Self.sessionAccount)
        }
    }

    func saveBackendConfig(projectURL: String, anonKey: String) throws {
        let candidate = AuthBackendConfig(
            projectURL: projectURL.trimmingCharacters(in: .whitespacesAndNewlines),
            anonKey: anonKey.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        guard candidate.isConfigured else {
            throw AuthError.server("Enter a valid https:// Supabase Project URL and your Publishable Anon Key.")
        }
        config = candidate
        AuthKeychain.save(candidate, account: Self.configAccount)
        errorMessage = nil
        statusMessage = "Connected to Supabase Auth."
    }

    func clearBackendConfig() {
        config = AuthBackendConfig(projectURL: "", anonKey: "")
        AuthKeychain.save(Optional<AuthBackendConfig>.none, account: Self.configAccount)
    }

    func signUp(email: String, password: String, displayName: String) async throws -> Bool {
        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard cleanEmail.contains("@"), cleanEmail.contains(".") else { throw AuthError.invalidEmail }
        guard password.count >= 8 else { throw AuthError.weakPassword }
        guard config.isConfigured, let baseURL = config.normalizedBaseURL else { throw AuthError.notConfigured }

        isBusy = true
        errorMessage = nil
        statusMessage = nil
        defer { isBusy = false }

        let body: [String: Any] = [
            "email": cleanEmail,
            "password": password,
            "data": ["display_name": displayName.trimmingCharacters(in: .whitespacesAndNewlines)]
        ]
        let (data, status) = try await post(url: baseURL.appendingPathComponent("auth/v1/signup"), body: body, token: nil)
        guard (200...299).contains(status) else {
            throw parseServerError(data, status: status)
        }

        if let parsedSession = parseSessionResponse(data, fallbackEmail: cleanEmail) {
            persistSession(parsedSession)
            return true
        }

        // Supabase returns a user object without access_token when email confirmation is required.
        statusMessage = "Verification email sent to \(cleanEmail). Confirm your email, then sign in."
        return false
    }

    func signIn(email: String, password: String) async throws {
        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard cleanEmail.contains("@"), cleanEmail.contains(".") else { throw AuthError.invalidEmail }
        guard !password.isEmpty else { throw AuthError.weakPassword }
        guard config.isConfigured, let baseURL = config.normalizedBaseURL else { throw AuthError.notConfigured }

        isBusy = true
        errorMessage = nil
        statusMessage = nil
        defer { isBusy = false }

        var comps = URLComponents(url: baseURL.appendingPathComponent("auth/v1/token"), resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "grant_type", value: "password")]
        guard let url = comps.url else { throw AuthError.notConfigured }

        let body: [String: Any] = ["email": cleanEmail, "password": password]
        let (data, status) = try await post(url: url, body: body, token: nil)
        guard (200...299).contains(status) else {
            throw parseServerError(data, status: status)
        }
        guard let parsedSession = parseSessionResponse(data, fallbackEmail: cleanEmail) else {
            throw AuthError.decodingFailed
        }
        persistSession(parsedSession)
    }

    func sendPasswordReset(email: String) async throws {
        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard cleanEmail.contains("@"), cleanEmail.contains(".") else { throw AuthError.invalidEmail }
        guard config.isConfigured, let baseURL = config.normalizedBaseURL else { throw AuthError.notConfigured }

        isBusy = true
        errorMessage = nil
        statusMessage = nil
        defer { isBusy = false }

        let (data, status) = try await post(
            url: baseURL.appendingPathComponent("auth/v1/recover"),
            body: ["email": cleanEmail],
            token: nil
        )
        guard (200...299).contains(status) else {
            throw parseServerError(data, status: status)
        }
        statusMessage = "Password reset link sent to \(cleanEmail)."
    }

    func resendVerification(email: String) async throws {
        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard cleanEmail.contains("@"), cleanEmail.contains(".") else { throw AuthError.invalidEmail }
        guard config.isConfigured, let baseURL = config.normalizedBaseURL else { throw AuthError.notConfigured }

        isBusy = true
        errorMessage = nil
        statusMessage = nil
        defer { isBusy = false }

        let (data, status) = try await post(
            url: baseURL.appendingPathComponent("auth/v1/resend"),
            body: ["type": "signup", "email": cleanEmail],
            token: nil
        )
        guard (200...299).contains(status) else {
            throw parseServerError(data, status: status)
        }
        statusMessage = "Verification email resent to \(cleanEmail)."
    }

    /// Silently refreshes an expired JWT when online; preserves offline usability if network is unavailable.
    func refreshSessionIfNeeded() async {
        guard let current = session, !current.isTestSession, current.isExpired else { return }
        guard config.isConfigured, let baseURL = config.normalizedBaseURL else { return }

        var comps = URLComponents(url: baseURL.appendingPathComponent("auth/v1/token"), resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "grant_type", value: "refresh_token")]
        guard let url = comps.url else { return }

        do {
            let (data, status) = try await post(url: url, body: ["refresh_token": current.refreshToken], token: nil)
            if (200...299).contains(status),
               let refreshed = parseSessionResponse(data, fallbackEmail: current.user.email) {
                persistSession(refreshed)
            }
        } catch {
            // Keep cached Keychain session active while offline.
        }
    }

    func signOut() async {
        let existingToken = session?.accessToken
        let isTest = session?.isTestSession ?? false
        session = nil
        AuthKeychain.save(Optional<AuthSession>.none, account: Self.sessionAccount)
        statusMessage = nil
        errorMessage = nil

        guard !isTest, let existingToken, let baseURL = config.normalizedBaseURL else { return }
        _ = try? await post(url: baseURL.appendingPathComponent("auth/v1/logout"), body: [:], token: existingToken)
    }

    private func persistSession(_ newSession: AuthSession) {
        session = newSession
        if !newSession.isTestSession {
            AuthKeychain.save(newSession, account: Self.sessionAccount)
        }
    }

    private func post(url: URL, body: [String: Any], token: String?) async throws -> (Data, Int) {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 18
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(config.anonKey, forHTTPHeaderField: "apikey")
        if let token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw AuthError.networkUnavailable }
            return (data, http.statusCode)
        } catch let authError as AuthError {
            throw authError
        } catch {
            throw AuthError.networkUnavailable
        }
    }

    private func parseSessionResponse(_ data: Data, fallbackEmail: String) -> AuthSession? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let accessToken = json["access_token"] as? String,
              let refreshToken = json["refresh_token"] as? String else { return nil }
        let expiresIn = (json["expires_in"] as? Double) ?? Double(json["expires_in"] as? Int ?? 3600)
        let userDict = json["user"] as? [String: Any]
        let userID = (userDict?["id"] as? String) ?? UUID().uuidString
        let email = (userDict?["email"] as? String) ?? fallbackEmail
        let confirmedAt = userDict?["email_confirmed_at"] as? String
        let metadata = userDict?["user_metadata"] as? [String: Any]
        let displayName = metadata?["display_name"] as? String
        let user = AuthUser(
            id: userID,
            email: email,
            emailVerified: confirmedAt != nil && !(confirmedAt?.isEmpty ?? true),
            displayName: displayName,
            createdAt: Date()
        )
        return AuthSession(
            accessToken: accessToken,
            refreshToken: refreshToken,
            expiresAt: Date().addingTimeInterval(expiresIn),
            user: user
        )
    }

    private func parseServerError(_ data: Data, status: Int) -> AuthError {
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            let msg = (json["msg"] as? String)
                ?? (json["error_description"] as? String)
                ?? (json["message"] as? String)
                ?? ""
            let lower = msg.lowercased()
            if lower.contains("invalid login credentials") { return .invalidCredentials }
            if lower.contains("email not confirmed") { return .emailNotConfirmed }
            if !msg.isEmpty { return .server(msg) }
        }
        return .server("Authentication failed (HTTP \(status)).")
    }
}

/// Manages the controlled, one-time fresh-start reset for upgrading from pre-V3 test installs.
enum FreshStartManager {
    private static let completedKey = "personalFitness.freshStartV3.completed"

    static var isCompleted: Bool {
        UserDefaults.standard.bool(forKey: completedKey)
    }

    static func markCompleted() {
        UserDefaults.standard.set(true, forKey: completedKey)
    }

    static func shouldOfferOneTimeReset(hasLegacyData: Bool) -> Bool {
        if ProcessInfo.processInfo.arguments.contains("-UITestAuthSession") {
            return false
        }
        return hasLegacyData && !isCompleted
    }
}
