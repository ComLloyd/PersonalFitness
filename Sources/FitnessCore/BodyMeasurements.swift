import Foundation

public struct BodyMeasurementEntry: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var date: Date
    public var weightKg: Double?
    public var bodyFatPercent: Double?
    public var waistCm: Double?
    public var chestCm: Double?
    public var armCm: Double?
    public var thighCm: Double?
    public var note: String

    public init(
        id: UUID = UUID(),
        date: Date = Date(),
        weightKg: Double? = nil,
        bodyFatPercent: Double? = nil,
        waistCm: Double? = nil,
        chestCm: Double? = nil,
        armCm: Double? = nil,
        thighCm: Double? = nil,
        note: String = ""
    ) {
        self.id = id
        self.date = date
        self.weightKg = weightKg
        self.bodyFatPercent = bodyFatPercent
        self.waistCm = waistCm
        self.chestCm = chestCm
        self.armCm = armCm
        self.thighCm = thighCm
        self.note = note
    }

    public var hasValues: Bool {
        weightKg != nil || bodyFatPercent != nil || waistCm != nil || chestCm != nil || armCm != nil || thighCm != nil
    }
}

public struct ExercisePRSummary: Identifiable, Equatable, Sendable {
    public var id: String { exerciseID }
    public var exerciseID: String
    public var exerciseName: String
    public var bestSet: TrainingSet
    public var estimated1RMKg: Double?
    public var totalSessions: Int

    public init(exerciseID: String, exerciseName: String, bestSet: TrainingSet, estimated1RMKg: Double?, totalSessions: Int) {
        self.exerciseID = exerciseID
        self.exerciseName = exerciseName
        self.bestSet = bestSet
        self.estimated1RMKg = estimated1RMKg
        self.totalSessions = totalSessions
    }
}

public extension ActivityState {
    @discardableResult
    mutating func logBodyMeasurement(_ entry: BodyMeasurementEntry) -> Bool {
        guard entry.hasValues else { return false }
        if let w = entry.weightKg, !(20...350).contains(w) { return false }
        if let bf = entry.bodyFatPercent, !(3...65).contains(bf) { return false }
        bodyMeasurements.append(entry)
        bodyMeasurements.sort { $0.date < $1.date }
        return true
    }

    mutating func deleteBodyMeasurement(id: UUID) {
        bodyMeasurements.removeAll { $0.id == id }
    }

    var latestBodyWeightKg: Double? {
        bodyMeasurements.reversed().compactMap(\.weightKg).first
    }

    func bodyWeightDeltaKg(days: Int = 30, asOf now: Date = Date()) -> Double? {
        let weighted = bodyMeasurements.filter { $0.weightKg != nil }.sorted { $0.date < $1.date }
        guard weighted.count >= 2, let latest = weighted.last, let latestKg = latest.weightKg else { return nil }
        let cutoff = now.addingTimeInterval(-Double(days) * 86_400)
        let baseline = weighted.first(where: { $0.date >= cutoff }) ?? weighted.first
        guard let base = baseline, base.id != latest.id, let baseKg = base.weightKg else { return nil }
        return latestKg - baseKg
    }
}

public extension TrainingState {
    /// Returns the user's top personal records across all logged exercises, ranked by Est. 1RM then session count.
    func personalRecordsWall(limit: Int = 12) -> [ExercisePRSummary] {
        var counts: [String: Int] = [:]
        for session in history {
            let uniqueIDs = Set(session.sets.map(\.exerciseID))
            for id in uniqueIDs { counts[id, default: 0] += 1 }
        }
        var results: [ExercisePRSummary] = []
        for (exID, sessionCount) in counts {
            guard let ex = exercise(id: exID), let best = bestSet(for: exID) else { continue }
            results.append(ExercisePRSummary(
                exerciseID: exID,
                exerciseName: ex.name,
                bestSet: best,
                estimated1RMKg: estimatedOneRepMaxKg(for: exID),
                totalSessions: sessionCount
            ))
        }
        return results.sorted { a, b in
            let ormA = a.estimated1RMKg ?? 0
            let ormB = b.estimated1RMKg ?? 0
            if ormA != ormB { return ormA > ormB }
            return a.totalSessions > b.totalSessions
        }.prefix(limit).map { $0 }
    }

    /// Generates a clean shareable text summary for any completed workout session.
    func shareSummary(for session: TrainingSession, metric: Bool) -> String {
        let mins = max(1, Int(round(session.durationSeconds / 60)))
        let unit = metric ? "kg" : "lb"
        var lines: [String] = []
        lines.append("🏋️ \(session.title)")
        var statsLine = "\(mins) min · \(session.sets.count) sets"
        if session.totalVolumeKg > 0 {
            let vol = metric ? session.totalVolumeKg : (session.totalVolumeKg / 0.45359237)
            statsLine += " · \(Int(vol.rounded()).formatted()) \(unit) volume"
        }
        let prs = session.sets.filter { isRecord($0) }.count
        if prs > 0 { statsLine += " · \(prs) PR\(prs == 1 ? "" : "s")" }
        lines.append(statsLine)
        lines.append("")

        let exerciseIDs = session.sets.reduce(into: [String]()) { if !$0.contains($1.exerciseID) { $0.append($1.exerciseID) } }
        for exID in exerciseIDs {
            let name = exercise(id: exID)?.name ?? exID
            let sets = session.sets.filter { $0.exerciseID == exID }
            let setSummary = sets.map { s -> String in
                if s.seconds > 0 { return "\(s.seconds)s" }
                if s.kg > 0 {
                    let w = metric ? s.kg : ((s.kg / 0.45359237) * 2).rounded() / 2
                    return "\(w.formatted(.number.precision(.fractionLength(0...1))))\(unit)×\(s.reps)"
                }
                return "\(s.reps) reps"
            }.joined(separator: ", ")
            lines.append("• \(name): \(setSummary)")
        }
        return lines.joined(separator: "\n")
    }
}
