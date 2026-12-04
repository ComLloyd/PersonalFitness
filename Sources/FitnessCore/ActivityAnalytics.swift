import Foundation

public struct ReadinessEstimate {
    public let score: Int?
    public let reasons: [String]
}

public struct ActivityDayTotals {
    public var seconds = 0.0
    public var volumeKG = 0.0
    public var load = 0.0
    public var ratedMinutes = 0.0
    public var meters = 0.0
    public var sessions = 0
    public var activities = 0
    public var sets = 0
    public var active: Bool { sessions + activities > 0 }
    public var effort: Double? { ratedMinutes > 0 ? load / ratedMinutes : nil }
    mutating func combine(_ b: Self) {
        seconds += b.seconds
        volumeKG += b.volumeKG
        load += b.load
        ratedMinutes += b.ratedMinutes
        meters += b.meters
        sessions += b.sessions
        activities += b.activities
        sets += b.sets
    }
}

public struct ActivityStreak {
    public var current = 0
    public var longest = 0
    public var activeDays = 0
    public var preservedRestDays = 0
}

public struct ConsistencyWindow {
    public var consistentDays: Int
    public var totalDays: Int
    public var todayConsistent: Bool
    public var todayIsRecovery: Bool
    public var progress: Double
    public var intensity: Double
    public init(consistentDays: Int = 0, totalDays: Int = 7, todayConsistent: Bool = false,
                todayIsRecovery: Bool = false, progress: Double = 0, intensity: Double = 0) {
        self.consistentDays = consistentDays
        self.totalDays = totalDays
        self.todayConsistent = todayConsistent
        self.todayIsRecovery = todayIsRecovery
        self.progress = progress
        self.intensity = intensity
    }
}

public struct PerformancePoint: Identifiable {
    public var id: UUID
    public var date: Date
    public var value: Double
    public var isRecord: Bool
}

public struct ActivityRecordMark: Identifiable {
    public var id: String { sessionID.uuidString + exerciseID }
    public let sessionID: UUID
    public let exerciseID, name, unit: String
    public let date: Date
    public let value: Double
}

public struct ActivityIndex {
    public let calendar: Calendar
    public private(set) var totals: [Date: ActivityDayTotals] = [:]
    public private(set) var performance: [String: [PerformancePoint]] = [:]
    public private(set) var records: [ActivityRecordMark] = []
    public init(training: TrainingState, activity: ActivityState, calendar: Calendar = .current) {
        self.calendar = calendar
        let exercises = Dictionary(training.exercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var maxima: [String: Double] = [:]
        for session in training.history.sorted(by: { $0.startedAt < $1.startedAt }) {
            let day = calendar.startOfDay(for: session.startedAt)
            var total = totals[day, default: ActivityDayTotals()]
            total.sessions += 1
            total.seconds += session.durationSeconds
            total.sets += session.sets.count
            total.volumeKG += session.sets.reduce(0) { $0 + $1.kg * Double($1.reps) }
            if !session.sets.isEmpty {
                let mean = session.sets.reduce(0.0) { $0 + Double($1.effort) } / Double(session.sets.count)
                total.ratedMinutes += session.durationSeconds / 60
                total.load += session.durationSeconds / 60 * mean
            }
            total.meters += session.sets.reduce(0) { $0 + $1.meters }
            totals[day] = total
            for (key, sets) in Dictionary(grouping: session.sets, by: \.exerciseID) {
                guard let ex = exercises[key], let best = sets.compactMap({ Self.performanceValue($0, exercise: ex) }).max() else { continue }
                let improved = maxima[key].map { best > $0 + 0.001 } ?? false
                maxima[key] = max(best, maxima[key] ?? best)
                performance[key, default: []].append(.init(id: session.id, date: session.startedAt, value: best, isRecord: improved))
                if improved {
                    records.append(.init(sessionID: session.id, exerciseID: key, name: ex.name,
                                         unit: Self.performanceUnit(ex), date: session.startedAt, value: best))
                }
            }
        }
        for record in activity.records {
            let day = calendar.startOfDay(for: record.start)
            var total = totals[day, default: ActivityDayTotals()]
            total.activities += 1
            total.seconds += record.duration
            total.meters += record.meters ?? 0
            if let load = record.load {
                total.load += load
                total.ratedMinutes += record.duration / 60
            }
            totals[day] = total
        }
    }
    public static func performanceUnit(_ ex: TrainingExercise) -> String {
        switch ex.tracking {
        case .loadReps: return "kg estimated 1RM"
        case .reps: return "reps"
        case .time: return "sec"
        case .distanceTime: return "km/h"
        }
    }
    static func performanceValue(_ set: TrainingSet, exercise: TrainingExercise) -> Double? {
        switch exercise.tracking {
        case .loadReps:
            guard set.kg > 0, (1...10).contains(set.reps) else { return nil }
            return set.reps == 1 ? set.kg : set.kg * (1 + Double(set.reps) / 30)
        case .reps: return set.reps > 0 ? Double(set.reps) : nil
        case .time: return set.seconds > 0 ? Double(set.seconds) : nil
        case .distanceTime: return set.seconds > 0 && set.meters > 0 ? set.meters / Double(set.seconds) * 3.6 : nil
        }
    }
    public func day(_ date: Date) -> ActivityDayTotals { totals[calendar.startOfDay(for: date)] ?? .init() }
    public func summary(in interval: DateInterval) -> ActivityDayTotals {
        var result = ActivityDayTotals()
        for (key, value) in totals where key >= interval.start && key < interval.end { result.combine(value) }
        return result
    }
    public func streak(asOf date: Date, recoveryDays: Set<Date>) -> ActivityStreak {
        let today = calendar.startOfDay(for: date)
        let active = Set(totals.keys.filter { $0 <= today && totals[$0]?.active == true })
        var result = ActivityStreak()
        result.activeDays = active.count
        guard let first = active.min() else { return result }
        var cursor = first, rolling = 0
        while cursor <= today {
            if active.contains(cursor) { rolling += 1 }
            else if recoveryDays.contains(cursor) {
                if rolling > 0 { result.preservedRestDays += 1 }
            } else if cursor < today { rolling = 0 }
            result.longest = max(result.longest, rolling)
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        result.current = rolling
        return result
    }

    public func rollingConsistency(asOf date: Date, recoveryDays: Set<Date>) -> ConsistencyWindow {
        let today = calendar.startOfDay(for: date)
        let windowDates = (0..<7).compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }.reversed()
        let activeInWindow = windowDates.filter { day($0).active }
        let hasHistory = !totals.isEmpty
        var consistent = 0
        var effortSum = 0.0
        var effortCount = 0
        var activeMinutes = 0.0
        for d in windowDates {
            let totals = day(d)
            if totals.active {
                consistent += 1
                activeMinutes += totals.seconds / 60
                if let e = totals.effort {
                    effortSum += e
                    effortCount += 1
                }
            } else if hasHistory && recoveryDays.contains(d) {
                consistent += 1
            }
        }
        let todayActive = day(today).active
        let todayRecovery = hasHistory && !todayActive && recoveryDays.contains(today)
        let todayConsistent = todayActive || todayRecovery
        let progress = Double(consistent) / 7.0
        let effortFactor = effortCount > 0 ? (effortSum / Double(effortCount)) / 10.0 : 0.45
        let timeFactor = min(1.0, activeMinutes / 180.0)
        let rawIntensity = consistent == 0 ? 0.0 : min(1.0, max(0.25, effortFactor * 0.65 + timeFactor * 0.35))
        return ConsistencyWindow(
            consistentDays: consistent,
            totalDays: 7,
            todayConsistent: todayConsistent,
            todayIsRecovery: todayRecovery,
            progress: progress,
            intensity: activeInWindow.isEmpty && !hasHistory ? 0 : rawIntensity
        )
    }
}

extension ActivityState {
    private func recentHealth(on date: Date, calendar: Calendar) -> [Date: HealthDay] {
        let end = calendar.startOfDay(for: date)
        guard let start = calendar.date(byAdding: .day, value: -28, to: end),
              let tomorrow = calendar.date(byAdding: .day, value: 1, to: end) else { return [:] }
        let grouped = Dictionary(grouping: days.filter { $0.date >= start && $0.date < tomorrow }) {
            calendar.startOfDay(for: $0.date)
        }
        return grouped.mapValues { samples in
            var merged = HealthDay(samples[0].date)
            for source in [ActivitySource.motion, .export, .healthKit, .manual] {
                if let match = samples.first(where: { $0.source == source }) { merged.overlay(match) }
            }
            return merged
        }
    }
    public func trainingContext(on date: Date, training: TrainingState, calendar: Calendar = .current) -> TrainingContext {
        let recent = recentHealth(on: date, calendar: calendar)
        let today = calendar.startOfDay(for: date)
        let prior = recent.filter { $0.key < today }.compactMap { $0.value.sleepHours }.sorted()
        let index = ActivityIndex(training: training, activity: self, calendar: calendar)
        let since = date.addingTimeInterval(-86_400)
        let minutes = records.reduce(0.0) { total, record in
            let end = min(date, record.start.addingTimeInterval(record.duration))
            return total + max(0, end.timeIntervalSince(max(record.start, since))) / 60
        }
        return TrainingContext(sleepHours: recent[today]?.sleepHours,
                               baselineSleepHours: prior.count >= 5 ? prior[prior.count / 2] : nil,
                               activityMinutesLast24h: minutes,
                               readiness: readiness(on: date, index: index, recent: recent).score.map { Double($0) / 100 })
    }
    public func readiness(on date: Date, training: TrainingState, calendar: Calendar = .current) -> ReadinessEstimate {
        let index = ActivityIndex(training: training, activity: self, calendar: calendar)
        return readiness(on: date, index: index)
    }
    public func readiness(on date: Date, index: ActivityIndex) -> ReadinessEstimate {
        readiness(on: date, index: index, recent: recentHealth(on: date, calendar: index.calendar))
    }
    private func readiness(on date: Date, index: ActivityIndex, recent: [Date: HealthDay]) -> ReadinessEstimate {
        let calendar = index.calendar
        let today = calendar.startOfDay(for: date)
        let current = recent[today] ?? HealthDay(date)
        let dates = (1...28).compactMap { calendar.date(byAdding: .day, value: -$0, to: date) }
        let previous = recent.filter { $0.key < today }.map(\.value)
        var components: [(Double, Double)] = []
        var reasons: [String] = []
        func compare(_ value: Double?, past: [Double], scale: Double, higherIsBetter: Bool, name: String) {
            guard let value, value > 0, past.count >= 5 else { return }
            let sorted = past.sorted()
            let mid = sorted.count / 2
            let median = sorted.count.isMultiple(of: 2) ? (sorted[mid - 1] + sorted[mid]) / 2 : sorted[mid]
            guard median > 0 else { return }
            let shift = (value - median) / median
            let adjusted = (higherIsBetter ? shift : -shift) * scale
            components.append((min(100, max(10, 75 + adjusted)), 1))
            let relation = abs(shift) < 0.05 ? "near" : (shift > 0 ? "above" : "below")
            reasons.append("\(name) is \(relation) your \(past.count)-day baseline.")
        }
        compare(current.sleepHours, past: previous.compactMap(\.sleepHours), scale: 100, higherIsBetter: true, name: "Sleep duration")
        compare(current.restingPulse, past: previous.compactMap(\.restingPulse), scale: 180, higherIsBetter: false, name: "Resting pulse")
        compare(current.variabilityMS, past: previous.compactMap(\.variabilityMS), scale: 60, higherIsBetter: true, name: "Heart rate variability")
        if let energy = current.energy, (1...5).contains(energy) {
            components.append((Double(energy) * 20, 2))
            reasons.append("You rated your energy \(energy) of 5.")
        }
        let loads = dates.dropFirst().map { index.day($0).load }.filter { $0 > 0 }.sorted()
        if let yesterday = dates.first, loads.count >= 3 {
            let load = index.day(yesterday).load
            if load > 0 {
                let typical = loads[loads.count / 2]
                components.append((max(25, min(90, 78 - (load / typical - 1) * 25)), 0.7))
                reasons.append(load > typical * 1.25 ? "Yesterday’s rated activity exceeded your usual active day." : "Yesterday’s rated activity is within your recent range.")
            }
        }
        guard !components.isEmpty else {
            return .init(score: nil, reasons: ["Add an energy check-in or collect at least five prior days of the same health measurement."])
        }
        let score = components.reduce(0) { $0 + $1.0 * $1.1 } / components.reduce(0) { $0 + $1.1 }
        return .init(score: Int(score.rounded()), reasons: reasons)
    }
}

public struct MuscleEstimate {
    public var direct = 0.0, indirect = 0.0, lifetime = 0.0
    public var trainingDays = 0
    public var meanEffort: Double?
    public var recoveryPercent: Int?
    public var estimatedHours: Int?
    public var lastTrained: Date?
    public var progression: Double?
    public var history: [Date: Double] = [:]
    public var level: Int { Int(sqrt(lifetime / 6)) }
}

public enum BodyAnalytics {
    public static func analyze(_ training: TrainingState, asOf date: Date, calendar: Calendar = .current) -> [String: MuscleEstimate] {
        let exercises = Dictionary(training.exercises.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let week = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: date)) ?? date
        var result: [String: MuscleEstimate] = [:]
        var fatigue: [String: Double] = [:], efforts: [String: Double] = [:]
        var performance: [String: [Date: Double]] = [:]
        for session in training.history where session.startedAt <= date {
            let day = calendar.startOfDay(for: session.startedAt)
            let ageHours = date.timeIntervalSince(session.startedAt) / 3600
            for set in session.sets {
                guard let exercise = exercises[set.exerciseID] else { continue }
                if let value = ActivityIndex.performanceValue(set, exercise: exercise) {
                    performance[exercise.id, default: [:]][day] = max(performance[exercise.id]?[day] ?? 0, value)
                }
                for (key, share) in exercise.muscles where share > 0 {
                    var item = result[key] ?? MuscleEstimate()
                    item.lifetime += share
                    item.lastTrained = max(item.lastTrained ?? day, session.startedAt)
                    item.history[day, default: 0] += share
                    if day >= week {
                        if exercise.primaryMuscles.contains(key) { item.direct += share } else { item.indirect += share }
                        efforts[key, default: 0] += share * Double(set.effort)
                    }
                    fatigue[key, default: 0] += share * Double(set.effort) / 10 * exp(-ageHours / 32)
                    result[key] = item
                }
            }
        }
        for key in Array(result.keys) {
            guard var item = result[key] else { continue }
            let weighted = item.direct + item.indirect
            item.meanEffort = weighted > 0 ? (efforts[key] ?? 0) / weighted : nil
            item.trainingDays = item.history.keys.filter { $0 >= week }.count
            let remaining = fatigue[key] ?? 0
            item.recoveryPercent = Int((100 * exp(-remaining / 5)).rounded())
            // Estimate time until the illustrative model reaches 90% recovery.
            let target = -5 * log(0.9)
            item.estimatedHours = Int(ceil(32 * max(0, log(max(remaining, target) / target))))
            var changes: [Double] = []
            for (id, points) in performance where exercises[id]?.primaryMuscles.contains(key) == true {
                let sorted = points.sorted { $0.key < $1.key }
                guard sorted.count >= 2, let first = sorted.first?.value, let last = sorted.last?.value, first > 0 else { continue }
                changes.append((last - first) / first * 100)
            }
            if !changes.isEmpty { item.progression = changes.reduce(0, +) / Double(changes.count) }
            result[key] = item
        }
        return result
    }
}
