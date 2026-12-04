import SwiftUI
import FitnessCore

@MainActor
final class AppStore: ObservableObject {
    @Published private(set) var data = AppData()
    @Published var issue: String?
    @Published private(set) var available = false
    @Published private(set) var activeAccountID: String?
    @Published private(set) var avatarImageData: Data?
    @Published private(set) var canUndoPlanChange = false

    private var database: LocalDatabase?
    private var previousTrainingSnapshot: TrainingState?

    init() { open() }

    private static func storageFolder() throws -> URL {
        let fm = FileManager.default
        let base = try fm.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let folder = base.appendingPathComponent("FitnessJournal", isDirectory: true)
        try fm.createDirectory(
            at: folder,
            withIntermediateDirectories: true,
            attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication]
        )
        return folder
    }

    private static func sanitizedFilename(for accountID: String?) -> String {
        guard let accountID, !accountID.isEmpty else { return "journal.sqlite" }
        let safe = accountID.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) || $0 == "-" || $0 == "_" }
        let stem = String(String.UnicodeScalarView(safe)).prefix(48)
        return stem.isEmpty ? "journal.sqlite" : "journal_\(stem).sqlite"
    }

    private static func avatarURL(for accountID: String?) -> URL? {
        guard let folder = try? storageFolder() else { return nil }
        let key = accountID.map { id -> String in
            let safe = id.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) || $0 == "-" || $0 == "_" }
            return String(String.UnicodeScalarView(safe)).prefix(48).description
        } ?? "default"
        return folder.appendingPathComponent("avatar_\(key).jpg")
    }

    var hasLegacyPreV3Data: Bool {
        guard let folder = try? Self.storageFolder() else { return false }
        let legacyURL = folder.appendingPathComponent("journal.sqlite")
        guard FileManager.default.fileExists(atPath: legacyURL.path) else { return false }
        if let legacyDB = try? LocalDatabase(url: legacyURL),
           let loaded = try? legacyDB.load() {
            return loaded.preferences.onboarded || !loaded.training.history.isEmpty || !loaded.nutrition.entries.isEmpty
        }
        return false
    }

    func open(accountID: String? = nil) {
        do {
            let folder = try Self.storageFolder()
            let fileURL = folder.appendingPathComponent(Self.sanitizedFilename(for: accountID))
            let database = try LocalDatabase(url: fileURL)
            data = try database.load() ?? AppData()
            self.database = database
            self.activeAccountID = accountID
            self.previousTrainingSnapshot = nil
            self.canUndoPlanChange = false
            self.avatarImageData = Self.avatarURL(for: accountID).flatMap { try? Data(contentsOf: $0) }
            available = true
            issue = nil
        } catch {
            available = false
            issue = error.localizedDescription
        }
    }

    @discardableResult func update(_ edit: (inout AppData) -> Void) -> Bool {
        guard let database, available else { return false }
        var candidate = data
        edit(&candidate)
        if candidate.preferences.onboarded {
            let now = Date()
            let context = candidate.activity.trainingContext(on: now, training: candidate.training)
            if candidate.training.profile != data.training.profile ||
                candidate.training.history != data.training.history ||
                candidate.training.customExercises != data.training.customExercises ||
                context != candidate.training.context {
                candidate.refreshPlan(now: now)
            }
        }
        do {
            try database.save(candidate)
            data = candidate
            return true
        } catch {
            issue = error.localizedDescription
            return false
        }
    }

    /// Captures a rollback point before a Coach or plan mutation so the user can undo in 1 tap.
    @discardableResult func updatePlanWithUndo(_ edit: (inout AppData) -> Void) -> Bool {
        let snapshot = data.training
        let ok = update(edit)
        if ok {
            previousTrainingSnapshot = snapshot
            canUndoPlanChange = true
        }
        return ok
    }

    @discardableResult func undoLastPlanChange() -> Bool {
        guard let snapshot = previousTrainingSnapshot else { return false }
        let ok = update { $0.training = snapshot }
        if ok {
            previousTrainingSnapshot = nil
            canUndoPlanChange = false
        }
        return ok
    }

    func saveAvatarImage(_ bytes: Data?) {
        guard let url = Self.avatarURL(for: activeAccountID) else { return }
        if let bytes {
            try? bytes.write(to: url, options: .atomic)
            avatarImageData = bytes
        } else {
            try? FileManager.default.removeItem(at: url)
            avatarImageData = nil
        }
    }

    func exportBackupFile() -> URL? {
        guard let bytes = try? Archive.encode(data) else { return nil }
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("PersonalFitness-Backup-\(stamp).json")
        do {
            try bytes.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    /// Controlled one-time fresh-start reset: clears local app journals & avatar without touching Apple Health.
    func performControlledFreshStart() {
        do {
            let folder = try Self.storageFolder()
            let fm = FileManager.default
            if let files = try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) {
                for file in files {
                    try? fm.removeItem(at: file)
                }
            }
            avatarImageData = nil
            previousTrainingSnapshot = nil
            canUndoPlanChange = false
            open(accountID: activeAccountID)
        } catch {
            issue = error.localizedDescription
        }
    }

    func refreshPlan(now: Date = Date()) {
        guard data.preferences.onboarded else { return }
        update { $0.refreshPlan(now: now) }
    }

    func restore(_ bytes: Data) {
        guard let database else { return }
        do {
            data = try database.restore(bytes)
            refreshPlan()
        } catch { issue = error.localizedDescription }
    }

    func undoRestore() {
        do {
            guard let previous = try database?.load(rollback: true) else {
                issue = "There is no earlier restore point on this phone."
                return
            }
            restore(try Archive.encode(previous))
        } catch { issue = error.localizedDescription }
    }
}

extension AppData {
    mutating func refreshPlan(now: Date) {
        let calendar = Calendar.current
        // Automatically discard empty abandoned sessions from previous days so Today is always fresh.
        if training.isStaleActive(asOf: now, calendar: calendar), training.active?.sets.isEmpty == true {
            training.active = nil
        }
        let context = activity.trainingContext(on: now, training: training, calendar: calendar)
        training.refreshPlan(now: now, calendar: calendar, context: context)
        let today = calendar.startOfDay(for: now)
        activity.scheduledDays = Set(activity.scheduledDays.filter { $0 < today })
        activity.recoveryDays = Set(activity.recoveryDays.filter { $0 < today })
        for offset in 0..<7 {
            guard let date = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            if training.plan.contains(where: { calendar.isDate($0.date, inSameDayAs: date) && !$0.items.isEmpty }) ||
                training.history.contains(where: { calendar.isDate($0.startedAt, inSameDayAs: date) }) {
                activity.scheduledDays.insert(date)
            } else { activity.recoveryDays.insert(date) }
        }
    }
}
