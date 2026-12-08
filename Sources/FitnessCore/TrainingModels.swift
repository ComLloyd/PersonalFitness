import Foundation

public enum TrainingGoal: String, CaseIterable, Codable, Sendable {
    case strength = "Strength", muscle = "Muscle development", fatLoss = "Fat loss & conditioning"
    case endurance = "Endurance", running = "Running", walking = "Walking", cycling = "Cycling"
    case mobility = "Mobility", bodyweight = "Bodyweight training", general = "General fitness"
}

public enum TrainingMovement: String, CaseIterable, Codable {
    case squat = "Squat", hinge = "Hip hinge", lunge = "Lunge", push = "Press", pull = "Pull"
    case overhead = "Overhead press", core = "Trunk control", isolation = "Single-joint strength"
    case walk = "Walking", run = "Running", cycle = "Cycling", mobility = "Mobility"
    case sport = "Sport"
    public var isEndurance: Bool { [.walk, .run, .cycle, .sport].contains(self) }
    public var isStrength: Bool { !isEndurance && self != .mobility }
}

public enum TrainingGear: String, CaseIterable, Codable, Sendable {
    case barbell = "Barbell", bench = "Workout bench", dumbbells = "Dumbbells"
    case treadmill = "Treadmill", rower = "Rowing machine"
    case rack = "Barbell rack", pullupBar = "Pull-up bar", kettlebell = "Kettlebell"
    case band = "Resistance band", cable = "Cable machine", bike = "Bicycle"
    case chair = "Stable chair", step = "Stable step"

    public var symbol: String {
        switch self {
        case .barbell: return "dumbbell.fill"
        case .bench: return "bed.double.fill"
        case .dumbbells: return "dumbbell"
        case .treadmill: return "figure.run"
        case .rower: return "figure.rower"
        case .rack: return "square.grid.2x2"
        case .pullupBar: return "figure.climbing"
        case .kettlebell: return "scalemass.fill"
        case .band: return "wave.3.right"
        case .cable: return "arrow.up.and.down"
        case .bike: return "bicycle"
        case .chair: return "chair.fill"
        case .step: return "stairs"
        }
    }
}

public enum TrainingExperience: String, CaseIterable, Codable, Sendable {
    case beginner = "Starting out", intermediate = "Regular training", advanced = "Experienced"
    public var rank: Int { Self.allCases.firstIndex(of: self) ?? 0 }
}

public enum TrainingTracking: String, CaseIterable, Codable {
    case reps = "Repetitions", loadReps = "Weight and repetitions", time = "Duration", distanceTime = "Distance and duration"
}

public enum TrainingIntensity: String, CaseIterable, Codable, Equatable {
    case low = "Low", moderate = "Moderate", high = "High"
    public var bars: Int {
        switch self {
        case .low: return 2
        case .moderate: return 3
        case .high: return 4
        }
    }
}

public enum AdaptiveFocus: String, CaseIterable, Codable, Equatable, Identifiable {
    case recommended = "Adaptive"
    case upper = "Upper Body"
    case lower = "Lower Body"
    case fullBody = "Full Body"
    case conditioning = "Conditioning"
    case core = "Core"
    case mobility = "Mobility"

    public var id: String { rawValue }
}

public enum LiveIntensityPreset: String, CaseIterable, Codable, Equatable, Identifiable {
    case lighter = "Lighter"
    case normal = "Standard"
    case harder = "Harder"

    public var id: String { rawValue }

    public var scale: Double {
        switch self {
        case .lighter: return 0.78
        case .normal: return 1.0
        case .harder: return 1.18
        }
    }
}

public enum TrainingPhase: String, CaseIterable, Codable, Equatable {
    case foundation = "Foundation"
    case build = "Build"
    case peak = "Peak"
    case deload = "Deload"

    public var summary: String {
        switch self {
        case .foundation: return "Establish crisp mechanics, steady pacing, and baseline capacity."
        case .build: return "Progress volume and working load across your priority patterns."
        case .peak: return "Consolidate top-end strength and conditioning with crisp recovery."
        case .deload: return "Planned lower-load week to shed fatigue and lock in adaptations."
        }
    }
}

public struct TrainingProgramSummary: Equatable {
    public var name: String
    public var objectives: [TrainingGoal]
    public var totalWeeks: Int
    public var currentWeek: Int
    public var phase: TrainingPhase
    public var phaseDescription: String
    public var progressionStrategy: String
    public var outcomes: [String]
    public var daysPerWeek: Int
    public var completedThisWeek: Int
    public var targetThisWeek: Int
    public var progressFraction: Double {
        let total = max(1, totalWeeks * max(1, daysPerWeek))
        let done = max(0, (currentWeek - 1) * max(1, daysPerWeek) + completedThisWeek)
        return min(1.0, Double(done) / Double(total))
    }
}

public struct TrainingExercise: Identifiable, Codable, Equatable {
    public var id: String
    public var name: String
    public var aliases: [String]
    public var movement: TrainingMovement
    public var equipment: Set<TrainingGear>
    public var primaryMuscles: Set<String>
    public var muscles: [String: Double]
    public var difficulty: TrainingExperience
    public var instructions: String
    public var mistake: String
    public var tracking: TrainingTracking
    public init(id: String, name: String, aliases: [String] = [], movement: TrainingMovement,
                equipment: Set<TrainingGear> = [], primaryMuscles: Set<String>, muscles: [String: Double],
                difficulty: TrainingExperience = .beginner, instructions: String, mistake: String, tracking: TrainingTracking) {
        self.id = id
        self.name = name
        self.aliases = aliases
        self.movement = movement
        self.equipment = equipment
        self.primaryMuscles = primaryMuscles
        self.muscles = muscles
        self.difficulty = difficulty
        self.instructions = instructions
        self.mistake = mistake
        self.tracking = tracking
    }
}

public struct TrainingLocation: Identifiable, Codable, Equatable {
    public var id: String
    public var name: String
    public var equipment: Set<TrainingGear>
    public init(id: String = UUID().uuidString, name: String, equipment: Set<TrainingGear> = []) {
        self.id = id
        self.name = name
        self.equipment = equipment
    }
}

public enum TrainingSplit: String, CaseIterable, Codable, Sendable {
    case auto = "Adaptive Split"
    case fullBody = "Full Body"
    case upperLower = "Upper / Lower"
    case pushPullLegs = "Push / Pull / Legs"
}

public struct TrainingProfile: Codable, Equatable {
    public var goals: [TrainingGoal: Int] = [.general: 3]
    public var experience: TrainingExperience = .beginner
    public var split: TrainingSplit = .auto
    public var weekdays: Set<Int> = [2, 4, 6]
    public var unavailableWeekdays: Set<Int> = []
    public var maxMinutes = 45
    public var dayMaxMinutes: [Int: Int] = [:]
    public var dayLocationIDs: [Int: String] = [:]
    public var programWeeksOverride: Int? = nil
    public var preferred: Set<String> = []
    public var excluded: Set<String> = []
    public var restricted: Set<TrainingMovement> = []
    public var baselineSquats: Int?
    public var comfortableWalkMinutes: Int?
    public var locations = [
        TrainingLocation(id: "bodyweight", name: "Bodyweight"),
        TrainingLocation(id: "home", name: "Home", equipment: [.chair, .band]),
        TrainingLocation(id: "limited", name: "Limited gym", equipment: [.bench, .dumbbells, .band, .step]),
        TrainingLocation(id: "gym", name: "Full gym", equipment: Set(TrainingGear.allCases))
    ]
    public var locationID = "bodyweight"
    public var gear: Set<TrainingGear> { locations.first { $0.id == locationID }?.equipment ?? [] }

    public func minutes(forWeekday weekday: Int) -> Int {
        let raw = dayMaxMinutes[weekday] ?? maxMinutes
        return min(120, max(5, raw))
    }

    public func gear(forWeekday weekday: Int) -> Set<TrainingGear> {
        let locID = dayLocationIDs[weekday] ?? locationID
        return locations.first { $0.id == locID }?.equipment ?? gear
    }

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        goals = try c.decodeIfPresent([TrainingGoal: Int].self, forKey: .goals) ?? [.general: 3]
        experience = try c.decodeIfPresent(TrainingExperience.self, forKey: .experience) ?? .beginner
        split = try c.decodeIfPresent(TrainingSplit.self, forKey: .split) ?? .auto
        weekdays = try c.decodeIfPresent(Set<Int>.self, forKey: .weekdays) ?? [2, 4, 6]
        unavailableWeekdays = try c.decodeIfPresent(Set<Int>.self, forKey: .unavailableWeekdays) ?? []
        maxMinutes = try c.decodeIfPresent(Int.self, forKey: .maxMinutes) ?? 45
        dayMaxMinutes = try c.decodeIfPresent([Int: Int].self, forKey: .dayMaxMinutes) ?? [:]
        dayLocationIDs = try c.decodeIfPresent([Int: String].self, forKey: .dayLocationIDs) ?? [:]
        programWeeksOverride = try c.decodeIfPresent(Int.self, forKey: .programWeeksOverride)
        preferred = try c.decodeIfPresent(Set<String>.self, forKey: .preferred) ?? []
        excluded = try c.decodeIfPresent(Set<String>.self, forKey: .excluded) ?? []
        restricted = try c.decodeIfPresent(Set<TrainingMovement>.self, forKey: .restricted) ?? []
        baselineSquats = try c.decodeIfPresent(Int.self, forKey: .baselineSquats)
        comfortableWalkMinutes = try c.decodeIfPresent(Int.self, forKey: .comfortableWalkMinutes)
        locations = try c.decodeIfPresent([TrainingLocation].self, forKey: .locations) ?? [
            TrainingLocation(id: "bodyweight", name: "Bodyweight"),
            TrainingLocation(id: "home", name: "Home", equipment: [.chair, .band]),
            TrainingLocation(id: "limited", name: "Limited gym", equipment: [.bench, .dumbbells, .band, .step]),
            TrainingLocation(id: "gym", name: "Full gym", equipment: Set(TrainingGear.allCases))
        ]
        locationID = try c.decodeIfPresent(String.self, forKey: .locationID) ?? "bodyweight"
    }
}

public struct TrainingContext: Codable, Equatable {
    public var sleepHours: Double?
    public var baselineSleepHours: Double?
    public var activityMinutesLast24h: Double
    public var readiness: Double?
    public init(sleepHours: Double? = nil, baselineSleepHours: Double? = nil,
                activityMinutesLast24h: Double = 0, readiness: Double? = nil) {
        self.sleepHours = sleepHours
        self.baselineSleepHours = baselineSleepHours
        self.activityMinutesLast24h = activityMinutesLast24h
        self.readiness = readiness
    }
}

public struct TrainingPrescription: Identifiable, Codable, Equatable, Hashable {
    public var id: String { exerciseID }
    public var exerciseID: String
    public var sets: Int
    public var reps: Int
    public var kg: Double
    public var seconds: Int
    public var rest: Int
    public var note: String

    public init(exerciseID: String, sets: Int, reps: Int, kg: Double, seconds: Int, rest: Int, note: String = "") {
        self.exerciseID = exerciseID
        self.sets = sets
        self.reps = reps
        self.kg = kg
        self.seconds = seconds
        self.rest = rest
        self.note = note
    }
}

public struct TrainingPlanDay: Identifiable, Codable, Equatable, Hashable {
    public var id: Date { date }
    public var date: Date
    public var title: String
    public var minutes: Int
    public var items: [TrainingPrescription]
    public var reason: String
}

public struct TrainingSet: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id = UUID()
    public var exerciseID: String
    public var reps: Int
    public var kg: Double
    public var seconds: Int
    public var meters: Double
    public var effort: Int
    public var completedAt: Date
    public init(exerciseID: String, reps: Int = 0, kg: Double = 0, seconds: Int = 0,
                meters: Double = 0, effort: Int = 6, completedAt: Date = Date()) {
        self.exerciseID = exerciseID
        self.reps = reps
        self.kg = kg
        self.seconds = seconds
        self.meters = meters
        self.effort = effort
        self.completedAt = completedAt
    }
}

public struct TrainingSession: Identifiable, Codable, Equatable, Hashable {
    public var id: UUID
    public var title: String
    public var startedAt: Date
    public var durationSeconds: Double
    public var sets: [TrainingSet]
    public var planDate: Date?
    public var totalVolumeKg: Double {
        sets.reduce(0.0) { $0 + ($1.kg > 0 && $1.reps > 0 ? $1.kg * Double($1.reps) : 0) }
    }
    public init(id: UUID = UUID(), title: String, startedAt: Date, durationSeconds: Double,
                sets: [TrainingSet], planDate: Date? = nil) {
        self.id = id
        self.title = title
        self.startedAt = startedAt
        self.durationSeconds = durationSeconds
        self.sets = sets
        self.planDate = planDate
    }
}

public struct TrainingWorkout: Identifiable, Codable, Equatable {
    public var id = UUID()
    public var title: String
    public var startedAt: Date
    public var planDate: Date?
    public var items: [TrainingPrescription]
    public var sets: [TrainingSet] = []
    public var restUntil: Date?
    public var pausedAt: Date?
    public var pausedSeconds: Double = 0
    public var completedCount: Int { sets.count }
    public var targetCount: Int { items.map(\.sets).reduce(0,+) }
    public var totalVolumeKg: Double {
        sets.reduce(0.0) { $0 + ($1.kg > 0 && $1.reps > 0 ? $1.kg * Double($1.reps) : 0) }
    }
    public func elapsed(at now: Date) -> Double {
        max(0, (pausedAt ?? now).timeIntervalSince(startedAt) - pausedSeconds)
    }
}

public struct SavedRoutine: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var title: String
    public var exerciseIDs: [String]
    public var createdAt: Date

    public init(id: UUID = UUID(), title: String, exerciseIDs: [String], createdAt: Date = Date()) {
        self.id = id
        self.title = title
        self.exerciseIDs = exerciseIDs
        self.createdAt = createdAt
    }
}

public struct TrainingState: Codable, Equatable {
    public var profile = TrainingProfile()
    public var history: [TrainingSession] = []
    public var plan: [TrainingPlanDay] = []
    public var active: TrainingWorkout?
    public var customExercises: [TrainingExercise] = []
    public var savedRoutines: [SavedRoutine] = []
    public var context = TrainingContext()
    var overrides: [Date: TrainingOverride] = [:]
    public var exercises: [TrainingExercise] { TrainingLibrary.exercises + customExercises }
    public func exercise(id: String) -> TrainingExercise? {
        TrainingLibrary.byID[id] ?? customExercises.first { $0.id == id }
    }
    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        profile = try c.decodeIfPresent(TrainingProfile.self, forKey: .profile) ?? TrainingProfile()
        history = try c.decodeIfPresent([TrainingSession].self, forKey: .history) ?? []
        plan = try c.decodeIfPresent([TrainingPlanDay].self, forKey: .plan) ?? []
        active = try c.decodeIfPresent(TrainingWorkout.self, forKey: .active)
        customExercises = try c.decodeIfPresent([TrainingExercise].self, forKey: .customExercises) ?? []
        savedRoutines = try c.decodeIfPresent([SavedRoutine].self, forKey: .savedRoutines) ?? []
        context = try c.decodeIfPresent(TrainingContext.self, forKey: .context) ?? TrainingContext()
        overrides = try c.decodeIfPresent([Date: TrainingOverride].self, forKey: .overrides) ?? [:]
    }
}

