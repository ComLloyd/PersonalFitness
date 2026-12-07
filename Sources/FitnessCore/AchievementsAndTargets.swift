import Foundation

/// MacroFactor-inspired, zero-judgment adaptive daily calorie and macro target calculator.
/// Derives sensible daily targets from body weight and primary training goal.
public struct AdaptiveNutritionTargets: Equatable, Sendable {
    public let calories: Int
    public let proteinGrams: Int
    public let carbsGrams: Int
    public let fatGrams: Int
    public let label: String

    public static func compute(training: TrainingState, activity: ActivityState) -> AdaptiveNutritionTargets {
        let weightKg = activity.latestBodyWeightKg ?? 75.0
        let sortedGoals = TrainingGoal.allCases
            .filter { (training.profile.goals[$0] ?? 0) > 0 }
            .sorted { (training.profile.goals[$0] ?? 0) > (training.profile.goals[$1] ?? 0) }
        let primary = sortedGoals.first ?? .general
        let daysPerWeek = max(1, training.profile.weekdays.count)

        // Activity factor scales smoothly with weekly training frequency
        let multiplier: Double = daysPerWeek >= 5 ? 34.5 : (daysPerWeek >= 3 ? 32.0 : 29.5)
        let maintenance = weightKg * multiplier

        let targetCalories: Double
        let proteinPerKg: Double
        let label: String
        switch primary {
        case .fatLoss:
            targetCalories = max(1500, maintenance - 400)
            proteinPerKg = 2.0
            label = "Fat Loss Target"
        case .muscle:
            targetCalories = maintenance + 250
            proteinPerKg = 1.9
            label = "Lean Bulk Target"
        case .strength:
            targetCalories = maintenance + 100
            proteinPerKg = 1.8
            label = "Strength Fuel"
        case .running, .cycling, .endurance:
            targetCalories = maintenance + 150
            proteinPerKg = 1.6
            label = "Endurance Fuel"
        default:
            targetCalories = maintenance
            proteinPerKg = 1.7
            label = "Daily Target"
        }

        let kcal = Int((targetCalories / 25.0).rounded() * 25.0)
        let protein = Int((weightKg * proteinPerKg).rounded())
        let fat = Int(((Double(kcal) * 0.27) / 9.0).rounded())
        let remainingKcal = max(200, Double(kcal) - Double(protein * 4 + fat * 9))
        let carbs = Int((remainingKcal / 4.0).rounded())

        return AdaptiveNutritionTargets(
            calories: kcal,
            proteinGrams: protein,
            carbsGrams: carbs,
            fatGrams: fat,
            label: label
        )
    }
}

/// Apple Fitness / Hevy-style verifiable milestone badges computed strictly from logged data.
public struct FitnessMilestone: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let symbol: String
    public let progress: Double // 0.0 ... 1.0
    public var isUnlocked: Bool { progress >= 1.0 }

    public static func evaluate(
        training: TrainingState,
        activity: ActivityState,
        nutrition: NutritionState,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [FitnessMilestone] {
        let sessions = training.history.count
        let totalSets = training.history.reduce(0) { $0 + $1.sets.count }
        let totalVolumeKg = training.history.reduce(0.0) { $0 + $1.totalVolumeKg }
        let prs = training.personalRecordsWall(limit: 50).count
        let index = ActivityIndex(training: training, activity: activity, calendar: calendar)
        let bestStreak = index.streak(asOf: now, recoveryDays: activity.recoveryDays).longest
        let foodLogs = nutrition.entries.count
        let weighIns = activity.bodyMeasurements.count

        func clamp(_ v: Double) -> Double { min(1.0, max(0.0, v)) }

        return [
            FitnessMilestone(
                id: "first-workout",
                title: "First Session",
                subtitle: "Complete your first workout",
                symbol: "flame.fill",
                progress: clamp(Double(sessions) / 1.0)
            ),
            FitnessMilestone(
                id: "ten-sessions",
                title: "10 Workouts",
                subtitle: "\(min(sessions, 10))/10 sessions logged",
                symbol: "dumbbell.fill",
                progress: clamp(Double(sessions) / 10.0)
            ),
            FitnessMilestone(
                id: "fifty-sessions",
                title: "50 Club",
                subtitle: "\(min(sessions, 50))/50 sessions logged",
                symbol: "crown.fill",
                progress: clamp(Double(sessions) / 50.0)
            ),
            FitnessMilestone(
                id: "streak-7",
                title: "7-Day Streak",
                subtitle: "Best streak: \(bestStreak) days",
                symbol: "bolt.fill",
                progress: clamp(Double(bestStreak) / 7.0)
            ),
            FitnessMilestone(
                id: "streak-30",
                title: "30-Day Habit",
                subtitle: "Best streak: \(bestStreak)/30 days",
                symbol: "calendar.badge.checkmark",
                progress: clamp(Double(bestStreak) / 30.0)
            ),
            FitnessMilestone(
                id: "sets-100",
                title: "100 Sets",
                subtitle: "\(min(totalSets, 100))/100 working sets",
                symbol: "square.stack.3d.up.fill",
                progress: clamp(Double(totalSets) / 100.0)
            ),
            FitnessMilestone(
                id: "volume-10k",
                title: "10-Ton Lifter",
                subtitle: "\(Int(min(totalVolumeKg, 10_000)).formatted()) / 10,000 kg",
                symbol: "scalemass.fill",
                progress: clamp(totalVolumeKg / 10_000.0)
            ),
            FitnessMilestone(
                id: "pr-breaker",
                title: "PR Breaker",
                subtitle: "\(min(prs, 5))/5 lifts tracked for PRs",
                symbol: "trophy.fill",
                progress: clamp(Double(prs) / 5.0)
            ),
            FitnessMilestone(
                id: "body-tracker",
                title: "Body Tracker",
                subtitle: "\(min(weighIns, 3))/3 check-ins logged",
                symbol: "figure.stand",
                progress: clamp(Double(weighIns) / 3.0)
            ),
            FitnessMilestone(
                id: "macro-tracker",
                title: "Fuel Master",
                subtitle: "\(min(foodLogs, 10))/10 food entries",
                symbol: "fork.knife",
                progress: clamp(Double(foodLogs) / 10.0)
            )
        ]
    }
}
