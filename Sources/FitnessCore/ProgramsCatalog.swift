import Foundation

/// WithU-style structured multi-week training programs that configure the user's plan, split,
/// schedule, and weekly progression roadmap in 1 tap.
public struct TrainingProgramTemplate: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var subtitle: String
    public var weeks: Int
    public var daysPerWeek: Int
    public var minutesPerSession: Int
    public var goal: TrainingGoal
    public var split: TrainingSplit
    public var recommendedLocationID: String
    public var difficulty: TrainingExperience
    public var weekdays: [Int] // 1 = Sun ... 7 = Sat
    public var symbol: String
    public var highlights: [String]

    public init(
        id: String,
        title: String,
        subtitle: String,
        weeks: Int,
        daysPerWeek: Int,
        minutesPerSession: Int,
        goal: TrainingGoal,
        split: TrainingSplit,
        recommendedLocationID: String,
        difficulty: TrainingExperience,
        weekdays: [Int],
        symbol: String,
        highlights: [String]
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.weeks = weeks
        self.daysPerWeek = daysPerWeek
        self.minutesPerSession = minutesPerSession
        self.goal = goal
        self.split = split
        self.recommendedLocationID = recommendedLocationID
        self.difficulty = difficulty
        self.weekdays = weekdays
        self.symbol = symbol
        self.highlights = highlights
    }
}

public enum ProgramsCatalog {
    public static let programs: [TrainingProgramTemplate] = [
        TrainingProgramTemplate(
            id: "shred-6wk",
            title: "6-Week Fat Loss & Shred",
            subtitle: "High-output strength + metabolic conditioning to burn fat while preserving lean muscle.",
            weeks: 6,
            daysPerWeek: 4,
            minutesPerSession: 40,
            goal: .fatLoss,
            split: .upperLower,
            recommendedLocationID: "gym",
            difficulty: .intermediate,
            weekdays: [2, 3, 5, 6],
            symbol: "flame.fill",
            highlights: [
                "Compound lifts paired with short rest intervals",
                "High-protein Fat Loss macro targets auto-synced",
                "Built-in Week 6 deload to lock in results"
            ]
        ),
        TrainingProgramTemplate(
            id: "ppl-hypertrophy-8wk",
            title: "8-Week Push / Pull / Legs",
            subtitle: "Classic 6-day hypertrophy split targeting 12–16 weekly sets per muscle group.",
            weeks: 8,
            daysPerWeek: 6,
            minutesPerSession: 50,
            goal: .muscle,
            split: .pushPullLegs,
            recommendedLocationID: "gym",
            difficulty: .intermediate,
            weekdays: [2, 3, 4, 5, 6, 7],
            symbol: "dumbbell.fill",
            highlights: [
                "Balanced Push, Pull, and Leg rotation twice per week",
                "Double-progression loading on every compound lift",
                "Zero consecutive-day overlap on target muscles"
            ]
        ),
        TrainingProgramTemplate(
            id: "upper-lower-strength-8wk",
            title: "8-Week Upper / Lower Strength",
            subtitle: "Focused 4-day strength progression built around heavy barbell & dumbbell compounds.",
            weeks: 8,
            daysPerWeek: 4,
            minutesPerSession: 45,
            goal: .strength,
            split: .upperLower,
            recommendedLocationID: "gym",
            difficulty: .intermediate,
            weekdays: [2, 3, 5, 6],
            symbol: "figure.strengthtraining.traditional",
            highlights: [
                "Heavy 5-rep primary compounds with 2-min rest",
                "Automatic fatigue back-off when RPE spikes",
                "Ideal balance of lifting days and recovery"
            ]
        ),
        TrainingProgramTemplate(
            id: "dumbbell-recomp-6wk",
            title: "6-Week Home Dumbbell Recomp",
            subtitle: "Complete physique & strength program using only dumbbells and a bench.",
            weeks: 6,
            daysPerWeek: 4,
            minutesPerSession: 35,
            goal: .muscle,
            split: .upperLower,
            recommendedLocationID: "limited",
            difficulty: .beginner,
            weekdays: [2, 4, 6, 7],
            symbol: "house.fill",
            highlights: [
                "Zero gym membership or machines required",
                "Goblet squats, DB bench, RDLs, rows & overhead press",
                "35-minute sessions designed for busy schedules"
            ]
        ),
        TrainingProgramTemplate(
            id: "calisthenics-4wk",
            title: "4-Week Bodyweight Mastery",
            subtitle: "Zero-equipment calisthenics strength, core control, and conditioning anywhere.",
            weeks: 4,
            daysPerWeek: 4,
            minutesPerSession: 30,
            goal: .bodyweight,
            split: .fullBody,
            recommendedLocationID: "bodyweight",
            difficulty: .beginner,
            weekdays: [2, 4, 6, 7],
            symbol: "figure.strengthtraining.functional",
            highlights: [
                "Push-ups, doorway rows, lunges, bridges & planks",
                "No rehab filler — real progressive calisthenics",
                "Perfect for home, dorm, or travel"
            ]
        ),
        TrainingProgramTemplate(
            id: "athletic-hybrid-6wk",
            title: "6-Week Athletic Hybrid",
            subtitle: "Blend strength, explosive conditioning, and aerobic stamina like a hybrid athlete.",
            weeks: 6,
            daysPerWeek: 5,
            minutesPerSession: 45,
            goal: .endurance,
            split: .upperLower,
            recommendedLocationID: "gym",
            difficulty: .advanced,
            weekdays: [2, 3, 4, 6, 7],
            symbol: "figure.highintensity.intervaltraining",
            highlights: [
                "Strength foundation paired with conditioning intervals",
                "Builds work capacity without sacrificing muscle",
                "Adapts daily load to sleep and readiness"
            ]
        ),
        TrainingProgramTemplate(
            id: "runner-base-4wk",
            title: "4-Week Runner & Durability",
            subtitle: "Build a pain-free aerobic running base paired with lower-body joint durability.",
            weeks: 4,
            daysPerWeek: 3,
            minutesPerSession: 35,
            goal: .running,
            split: .fullBody,
            recommendedLocationID: "bodyweight",
            difficulty: .beginner,
            weekdays: [2, 4, 7],
            symbol: "figure.run",
            highlights: [
                "Gradual weekly aerobic volume progression",
                "Hip, ankle, and calf durability built in",
                "Works outdoors or on a treadmill"
            ]
        ),
        TrainingProgramTemplate(
            id: "mobility-reset-4wk",
            title: "4-Week Mobility & Joint Reset",
            subtitle: "Daily 20-minute guided mobility flows to unlock hips, shoulders, and thoracic spine.",
            weeks: 4,
            daysPerWeek: 5,
            minutesPerSession: 20,
            goal: .mobility,
            split: .fullBody,
            recommendedLocationID: "bodyweight",
            difficulty: .beginner,
            weekdays: [2, 3, 4, 5, 6],
            symbol: "figure.cooldown",
            highlights: [
                "Low-strain daily joint range of motion",
                "Great standalone or paired with heavy lifting",
                "Protects your daily consistency streak"
            ]
        )
    ]
}

public extension TrainingState {
    /// Enrolls the user in a structured WithU-style multi-week program and immediately refreshes the weekly calendar.
    mutating func enroll(in program: TrainingProgramTemplate, now: Date = Date(), calendar: Calendar = .current) {
        profile.goals = [program.goal: 4]
        profile.split = program.split
        profile.weekdays = Set(program.weekdays)
        profile.unavailableWeekdays.subtract(program.weekdays)
        profile.maxMinutes = program.minutesPerSession
        profile.programWeeksOverride = program.weeks
        if profile.locations.contains(where: { $0.id == program.recommendedLocationID }) {
            // Only upgrade equipment location if user explicitly enrolls in a program requiring it,
            // or if switching to bodyweight/home.
            profile.locationID = program.recommendedLocationID
        }
        overrides = [:]
        refreshPlan(now: now, calendar: calendar)
    }
}
