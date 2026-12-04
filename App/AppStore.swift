import SwiftUI
import FitnessCore

@MainActor
final class AppStore: ObservableObject {
    @Published private(set) var data = AppData()
    @Published var issue: String?
    @Published private(set) var available = false
    private var database: LocalDatabase?

    init() { open() }

    func open() {
        do {
            let fm = FileManager.default
            let base = try fm.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            let folder = base.appendingPathComponent("FitnessJournal", isDirectory: true)
            try fm.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
            let database = try LocalDatabase(url: folder.appendingPathComponent("journal.sqlite"))
            data = try database.load() ?? AppData()
            self.database = database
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
