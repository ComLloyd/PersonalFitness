import Foundation

/// Apple Fitness / Strava-style dynamic Monthly Challenges computed strictly from logged data.
public struct MonthlyChallenge: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let detail: String
    public let symbol: String
    public let currentLabel: String
    public let targetLabel: String
    public let progress: Double // 0 ... 1
    public let daysRemaining: Int
    public var isCompleted: Bool { progress >= 1.0 }

    public static func evaluate(
        training: TrainingState,
        activity: ActivityState,
        metric: Bool,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [MonthlyChallenge] {
        guard let monthInterval = calendar.dateInterval(of: .month, for: now) else { return [] }
        let daysLeft = max(0, calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: monthInterval.end).day ?? 0)
        let monthName = now.formatted(.dateTime.month(.wide))

        let monthSessions = training.history.filter { $0.startedAt >= monthInterval.start && $0.startedAt < monthInterval.end }
        let monthRecords = activity.records.filter { $0.start >= monthInterval.start && $0.start < monthInterval.end }

        let workoutsCount = monthSessions.count + monthRecords.count
        let targetWorkouts = max(8, training.profile.weekdays.count * 3)

        let totalVolumeKg = monthSessions.reduce(0.0) { $0 + $1.totalVolumeKg }
        let targetVolumeKg = 15_000.0
        let volUnit = metric ? "kg" : "lb"
        let volCurrent = metric ? totalVolumeKg : (totalVolumeKg / 0.45359237)
        let volTarget = metric ? targetVolumeKg : (targetVolumeKg / 0.45359237)

        let activeMinutes = Int(round((monthSessions.reduce(0.0) { $0 + $1.durationSeconds } + monthRecords.reduce(0.0) { $0 + $1.duration }) / 60.0))
        let targetMinutes = max(180, training.profile.weekdays.count * training.profile.maxMinutes * 2)

        func clamp(_ v: Double) -> Double { min(1.0, max(0.0, v)) }

        return [
            MonthlyChallenge(
                id: "month-workouts",
                title: "\(monthName) Consistency",
                detail: "Complete \(targetWorkouts) workouts this month",
                symbol: "flame.fill",
                currentLabel: "\(workoutsCount)",
                targetLabel: "\(targetWorkouts) workouts",
                progress: clamp(Double(workoutsCount) / Double(targetWorkouts)),
                daysRemaining: daysLeft
            ),
            MonthlyChallenge(
                id: "month-minutes",
                title: "Active Minutes",
                detail: "Log \(targetMinutes) active training minutes",
                symbol: "timer",
                currentLabel: "\(activeMinutes)",
                targetLabel: "\(targetMinutes) min",
                progress: clamp(Double(activeMinutes) / Double(targetMinutes)),
                daysRemaining: daysLeft
            ),
            MonthlyChallenge(
                id: "month-volume",
                title: "Strength Tonnage",
                detail: "Lift \(Int(volTarget.rounded()).formatted()) \(volUnit) total volume",
                symbol: "scalemass.fill",
                currentLabel: "\(Int(volCurrent.rounded()).formatted())",
                targetLabel: "\(Int(volTarget.rounded()).formatted()) \(volUnit)",
                progress: clamp(totalVolumeKg / targetVolumeKg),
                daysRemaining: daysLeft
            )
        ]
    }
}

/// WHOOP / Strava-style Weekly Performance Assessment comparing This Week vs. Last Week.
public struct WeeklyPerformanceReport: Equatable, Sendable {
    public let thisWeekWorkouts: Int
    public let lastWeekWorkouts: Int
    public let thisWeekSets: Int
    public let lastWeekSets: Int
    public let thisWeekVolumeKg: Double
    public let lastWeekVolumeKg: Double
    public let thisWeekMinutes: Int
    public let lastWeekMinutes: Int
    public let nutritionLoggedDays: Int
    public let avgEffort: Double?
    public let takeaway: String

    public var volumeDeltaPercent: Int? {
        guard lastWeekVolumeKg > 0 else { return nil }
        return Int(round(((thisWeekVolumeKg - lastWeekVolumeKg) / lastWeekVolumeKg) * 100.0))
    }

    public static func build(
        training: TrainingState,
        activity: ActivityState,
        nutrition: NutritionState,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> WeeklyPerformanceReport {
        let thisInterval = calendar.dateInterval(of: .weekOfYear, for: now) ?? DateInterval(start: now.addingTimeInterval(-7 * 86400), duration: 7 * 86400)
        let lastStart = calendar.date(byAdding: .day, value: -7, to: thisInterval.start) ?? thisInterval.start.addingTimeInterval(-7 * 86400)
        let lastInterval = DateInterval(start: lastStart, end: thisInterval.start)

        let thisSessions = training.history.filter { $0.startedAt >= thisInterval.start && $0.startedAt < thisInterval.end }
        let lastSessions = training.history.filter { $0.startedAt >= lastInterval.start && $0.startedAt < lastInterval.end }
        let thisRecords = activity.records.filter { $0.start >= thisInterval.start && $0.start < thisInterval.end }
        let lastRecords = activity.records.filter { $0.start >= lastInterval.start && $0.start < lastInterval.end }

        let thisWorkouts = thisSessions.count + thisRecords.count
        let lastWorkouts = lastSessions.count + lastRecords.count
        let thisSets = thisSessions.reduce(0) { $0 + $1.sets.count }
        let lastSets = lastSessions.reduce(0) { $0 + $1.sets.count }
        let thisVol = thisSessions.reduce(0.0) { $0 + $1.totalVolumeKg }
        let lastVol = lastSessions.reduce(0.0) { $0 + $1.totalVolumeKg }
        let thisMin = Int(round((thisSessions.reduce(0.0) { $0 + $1.durationSeconds } + thisRecords.reduce(0.0) { $0 + $1.duration }) / 60.0))
        let lastMin = Int(round((lastSessions.reduce(0.0) { $0 + $1.durationSeconds } + lastRecords.reduce(0.0) { $0 + $1.duration }) / 60.0))

        let nutritionDays = Set(
            nutrition.entries
                .filter { $0.date >= thisInterval.start && $0.date < thisInterval.end }
                .map { calendar.startOfDay(for: $0.date) }
        ).count

        let efforts = thisSessions.flatMap(\.sets).map(\.effort).filter { $0 > 0 }
        let avgEff = efforts.isEmpty ? nil : Double(efforts.reduce(0, +)) / Double(efforts.count)

        let targetDays = max(1, training.profile.weekdays.count)
        let takeaway: String
        if thisWorkouts == 0 {
            takeaway = "No workouts logged yet this week. Knock out your first session to build momentum and unlock your weekly trend."
        } else if thisWorkouts >= targetDays {
            takeaway = "You hit your \(targetDays)-day weekly target with \(thisSets) sets logged. Prioritize sleep and protein to lock in adaptation."
        } else if thisVol > lastVol && lastVol > 0 {
            takeaway = "Strong progressive overload this week — total lifted volume is up over last week with \(targetDays - thisWorkouts) \(targetDays - thisWorkouts == 1 ? "session" : "sessions") left to hit your weekly goal."
        } else {
            takeaway = "Solid start with \(thisWorkouts)/\(targetDays) sessions complete (\(thisMin) active min). Stay consistent through the rest of the week."
        }

        return WeeklyPerformanceReport(
            thisWeekWorkouts: thisWorkouts,
            lastWeekWorkouts: lastWorkouts,
            thisWeekSets: thisSets,
            lastWeekSets: lastSets,
            thisWeekVolumeKg: thisVol,
            lastWeekVolumeKg: lastVol,
            thisWeekMinutes: thisMin,
            lastWeekMinutes: lastMin,
            nutritionLoggedDays: nutritionDays,
            avgEffort: avgEff,
            takeaway: takeaway
        )
    }
}
