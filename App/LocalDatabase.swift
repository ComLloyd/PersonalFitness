import Foundation
import SQLite3
import FitnessCore

enum CoachingFrequency: String, Codable, CaseIterable, Equatable {
    case minimal = "Minimal"
    case standard = "Standard"
    case detailed = "Detailed"
}

enum CoachPersona: String, Codable, CaseIterable, Equatable, Identifiable {
    case highEnergy = "Max · High Energy"
    case technical = "Elena · Technical"
    case chimesOnly = "Focus · Chimes Only"
    var id: String { rawValue }
    var subtitle: String {
        switch self {
        case .highEnergy: return "Punchy athletic motivation & countdowns"
        case .technical: return "Calm, biomechanics-focused form cues"
        case .chimesOnly: return "Crisp chimes & ticks only — zero speech over music"
        }
    }
}

struct AudioCoachPreferences: Codable, Equatable {
    var masterEnabled = true
    var enabled = true
    var persona: CoachPersona = .highEnergy
    var voiceIdentifier: String? = nil
    var speakingRate: Double = 0.50
    var speechVolume: Double = 0.92
    var sfxVolume: Double = 0.65
    var frequency: CoachingFrequency = .standard
    var guidedRepPacing = true
    var countdownSounds = true
    var repCueSounds = true
    var hapticsEnabled = true
    var motionRepAssist = false
    var musicDucking = true

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        masterEnabled = try c.decodeIfPresent(Bool.self, forKey: .masterEnabled) ?? true
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        persona = try c.decodeIfPresent(CoachPersona.self, forKey: .persona) ?? .highEnergy
        voiceIdentifier = try c.decodeIfPresent(String.self, forKey: .voiceIdentifier)
        speakingRate = try c.decodeIfPresent(Double.self, forKey: .speakingRate) ?? 0.50
        speechVolume = try c.decodeIfPresent(Double.self, forKey: .speechVolume) ?? 0.92
        sfxVolume = try c.decodeIfPresent(Double.self, forKey: .sfxVolume) ?? 0.65
        frequency = try c.decodeIfPresent(CoachingFrequency.self, forKey: .frequency) ?? .standard
        guidedRepPacing = try c.decodeIfPresent(Bool.self, forKey: .guidedRepPacing) ?? true
        countdownSounds = try c.decodeIfPresent(Bool.self, forKey: .countdownSounds) ?? true
        repCueSounds = try c.decodeIfPresent(Bool.self, forKey: .repCueSounds) ?? true
        hapticsEnabled = try c.decodeIfPresent(Bool.self, forKey: .hapticsEnabled) ?? true
        motionRepAssist = try c.decodeIfPresent(Bool.self, forKey: .motionRepAssist) ?? false
        musicDucking = try c.decodeIfPresent(Bool.self, forKey: .musicDucking) ?? true
    }
}

enum AppAppearance: String, Codable, CaseIterable, Equatable, Identifiable {
    case dark = "Dark"
    case light = "Light"
    case system = "System"
    var id: String { rawValue }
}

struct Preferences: Codable {
    var onboarded = false
    var displayName = ""
    var avatarSymbol = "figure.run"
    var appearance: AppAppearance = .dark
    var onboardingStep = 0
    var onboardingGoalNote = ""
    var metric = Locale.current.measurementSystem != .us
    var showLevels = false
    var liveWorkout = true
    var workoutReminder = false
    var restReminder = false
    var recoveryReminder = false
    var milestoneReminder = false
    var reminderHour = 18
    var reminderMinute = 0
    var deviceCoach = true
    var audioCoach = AudioCoachPreferences()
    var favoriteTemplateIDs: Set<String> = []
    var savedCollections: [String: [String]] = [:]
    var customCalorieTarget: Int? = nil
    var customProteinTarget: Int? = nil

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        onboarded = try c.decodeIfPresent(Bool.self, forKey: .onboarded) ?? false
        displayName = try c.decodeIfPresent(String.self, forKey: .displayName) ?? ""
        avatarSymbol = try c.decodeIfPresent(String.self, forKey: .avatarSymbol) ?? "figure.run"
        appearance = try c.decodeIfPresent(AppAppearance.self, forKey: .appearance) ?? .dark
        onboardingStep = try c.decodeIfPresent(Int.self, forKey: .onboardingStep) ?? 0
        onboardingGoalNote = try c.decodeIfPresent(String.self, forKey: .onboardingGoalNote) ?? ""
        metric = try c.decodeIfPresent(Bool.self, forKey: .metric) ?? (Locale.current.measurementSystem != .us)
        showLevels = try c.decodeIfPresent(Bool.self, forKey: .showLevels) ?? false
        liveWorkout = try c.decodeIfPresent(Bool.self, forKey: .liveWorkout) ?? true
        workoutReminder = try c.decodeIfPresent(Bool.self, forKey: .workoutReminder) ?? false
        restReminder = try c.decodeIfPresent(Bool.self, forKey: .restReminder) ?? false
        recoveryReminder = try c.decodeIfPresent(Bool.self, forKey: .recoveryReminder) ?? false
        milestoneReminder = try c.decodeIfPresent(Bool.self, forKey: .milestoneReminder) ?? false
        reminderHour = try c.decodeIfPresent(Int.self, forKey: .reminderHour) ?? 18
        reminderMinute = try c.decodeIfPresent(Int.self, forKey: .reminderMinute) ?? 0
        deviceCoach = try c.decodeIfPresent(Bool.self, forKey: .deviceCoach) ?? true
        audioCoach = try c.decodeIfPresent(AudioCoachPreferences.self, forKey: .audioCoach) ?? AudioCoachPreferences()
        favoriteTemplateIDs = try c.decodeIfPresent(Set<String>.self, forKey: .favoriteTemplateIDs) ?? []
        savedCollections = try c.decodeIfPresent([String: [String]].self, forKey: .savedCollections) ?? [:]
        customCalorieTarget = try c.decodeIfPresent(Int.self, forKey: .customCalorieTarget)
        customProteinTarget = try c.decodeIfPresent(Int.self, forKey: .customProteinTarget)
    }
}

struct CoachMessage: Identifiable, Codable, Equatable {
    var id = UUID()
    var isUser: Bool
    var text: String
    var source: String?
    var timestamp = Date()
}

struct AppData: Codable {
    var training = TrainingState()
    var activity = ActivityState()
    var nutrition = NutritionState()
    var preferences = Preferences()
    var coachHistory: [CoachMessage] = []

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        training = try c.decodeIfPresent(TrainingState.self, forKey: .training) ?? TrainingState()
        activity = try c.decodeIfPresent(ActivityState.self, forKey: .activity) ?? ActivityState()
        nutrition = try c.decodeIfPresent(NutritionState.self, forKey: .nutrition) ?? NutritionState()
        preferences = try c.decodeIfPresent(Preferences.self, forKey: .preferences) ?? Preferences()
        coachHistory = try c.decodeIfPresent([CoachMessage].self, forKey: .coachHistory) ?? []
    }
}

enum StorageError: LocalizedError {
    case database(String), unsupported, invalid, oversized
    var errorDescription: String? {
        switch self {
        case .database(let message): return "The journal could not be saved or opened. \(message)"
        case .unsupported: return "This journal uses a newer format. Update the app and try again."
        case .invalid: return "The file is incomplete or is not a Personal Fitness backup."
        case .oversized: return "This backup exceeds the 128 MB import limit."
        }
    }
}

enum Archive {
    private struct Envelope: Codable {
        var format: String
        var version: Int
        var data: AppData
    }
    static let limit = 128 * 1024 * 1024
    static func encode(_ value: AppData) throws -> Data {
        try JSONEncoder().encode(Envelope(format: "PersonalFitness", version: 1, data: value))
    }
    static func decode(_ bytes: Data) throws -> AppData {
        guard bytes.count <= limit else { throw StorageError.oversized }
        struct Header: Decodable { let format: String; let version: Int }
        let decoder = JSONDecoder()
        let header = try decoder.decode(Header.self, from: bytes)
        guard header.format == "PersonalFitness" else { throw StorageError.invalid }
        guard header.version == 1 else { throw StorageError.unsupported }
        let value = try decoder.decode(Envelope.self, from: bytes).data
        guard value.training.isValidForRestore, value.activity.isValidForRestore,
              (0...23).contains(value.preferences.reminderHour),
              (0...59).contains(value.preferences.reminderMinute) else { throw StorageError.invalid }
        return value
    }
}

// SQLite commits a restored journal and its rollback point in the same transaction.
final class LocalDatabase {
    private var db: OpaquePointer?
    private let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    init(url: URL) throws {
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK else {
            let message = db.map { String(cString: sqlite3_errmsg($0)) } ?? "Unable to open the database."
            sqlite3_close(db)
            db = nil
            throw StorageError.database(message)
        }
        do {
            try execute("PRAGMA synchronous=FULL")
            let version = try schemaVersion()
            guard version <= 2 else { throw StorageError.unsupported }
            try transaction {
                if version < 1 {
                    try execute("CREATE TABLE journal (id INTEGER PRIMARY KEY CHECK(id=1), payload BLOB NOT NULL)")
                    try execute("PRAGMA user_version=1")
                }
                if version < 2 {
                    try execute("CREATE TABLE rollback (id INTEGER PRIMARY KEY CHECK(id=1), payload BLOB NOT NULL)")
                    try execute("PRAGMA user_version=2")
                }
            }
        } catch {
            sqlite3_close(db)
            db = nil
            throw error
        }
    }

    deinit { sqlite3_close(db) }
    private func failure() -> StorageError { .database(String(cString: sqlite3_errmsg(db))) }
    private func execute(_ sql: String) throws {
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw failure() }
    }
    private func statement<T>(_ sql: String, _ body: (OpaquePointer) throws -> T) throws -> T {
        var pointer: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &pointer, nil) == SQLITE_OK, let pointer else { throw failure() }
        defer { sqlite3_finalize(pointer) }
        return try body(pointer)
    }
    private func schemaVersion() throws -> Int {
        try statement("PRAGMA user_version") { stmt in
            guard sqlite3_step(stmt) == SQLITE_ROW else { throw failure() }
            return Int(sqlite3_column_int(stmt, 0))
        }
    }
    private func transaction(_ body: () throws -> Void) throws {
        try execute("BEGIN IMMEDIATE")
        do { try body(); try execute("COMMIT") }
        catch { try? execute("ROLLBACK"); throw error }
    }
    func load(rollback: Bool = false) throws -> AppData? {
        let table = rollback ? "rollback" : "journal"
        return try statement("SELECT payload FROM \(table) WHERE id=1") { stmt in
            switch sqlite3_step(stmt) {
            case SQLITE_DONE: return nil
            case SQLITE_ROW:
                guard let blob = sqlite3_column_blob(stmt, 0) else { throw StorageError.invalid }
                return try Archive.decode(Data(bytes: blob, count: Int(sqlite3_column_bytes(stmt, 0))))
            default: throw failure()
            }
        }
    }
    func save(_ value: AppData) throws { try write(Archive.encode(value)) }
    private func write(_ bytes: Data) throws {
        guard bytes.count <= Archive.limit else { throw StorageError.oversized }
        try statement("INSERT OR REPLACE INTO journal(id,payload) VALUES(1,?)") { stmt in
            let status = bytes.withUnsafeBytes { sqlite3_bind_blob(stmt, 1, $0.baseAddress, Int32($0.count), transient) }
            guard status == SQLITE_OK, sqlite3_step(stmt) == SQLITE_DONE else { throw failure() }
        }
    }
    @discardableResult func restore(_ bytes: Data) throws -> AppData {
        let candidate = try Archive.decode(bytes)
        try transaction {
            try execute("INSERT OR REPLACE INTO rollback SELECT * FROM journal")
            try write(bytes)
        }
        return candidate
    }
}
