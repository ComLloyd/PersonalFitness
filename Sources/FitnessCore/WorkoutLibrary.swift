import Foundation

public enum WorkoutCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case all = "All"
    case fatLoss = "Fat Loss"
    case fullBody = "Full Body"
    case upper = "Upper"
    case lower = "Lower"
    case push = "Push"
    case pull = "Pull"
    case core = "Core"
    case strength = "Strength"
    case hypertrophy = "Hypertrophy"
    case athletic = "Athletic"
    case calisthenics = "Calisthenics"
    case cardio = "Cardio"
    case running = "Running"
    case walking = "Walking"
    case cycling = "Cycling"
    case mobility = "Mobility"
    case flexibility = "Flexibility"
    case warmup = "Warm-Up"
    case cooldown = "Cooldown"
    case recovery = "Recovery"
    case bodyweight = "Bodyweight"
    case home = "Home"
    case gym = "Gym"
    case short = "Quick 10–20m"

    public var id: String { rawValue }
}

public enum WorkoutDurationFilter: String, CaseIterable, Identifiable, Sendable {
    case any = "Any"
    case under15 = "≤ 15 min"
    case twentyTo35 = "20–35 min"
    case fortyPlus = "40+ min"
    public var id: String { rawValue }

    public func matches(_ minutes: Int) -> Bool {
        switch self {
        case .any: return true
        case .under15: return minutes <= 15
        case .twentyTo35: return (16...35).contains(minutes)
        case .fortyPlus: return minutes >= 36
        }
    }
}

public struct WorkoutTemplate: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var subtitle: String
    public var minutes: Int
    public var difficulty: TrainingExperience
    public var categories: [WorkoutCategory]
    public var equipment: [TrainingGear]
    public var exerciseIDs: [String]
    public var symbol: String

    public init(
        id: String,
        title: String,
        subtitle: String,
        minutes: Int,
        difficulty: TrainingExperience,
        categories: [WorkoutCategory],
        equipment: [TrainingGear],
        exerciseIDs: [String],
        symbol: String
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.minutes = minutes
        self.difficulty = difficulty
        self.categories = categories
        self.equipment = equipment
        self.exerciseIDs = exerciseIDs
        self.symbol = symbol
    }
}

public enum WorkoutCatalog {
    public static let flagshipTemplates: [WorkoutTemplate] = [
        WorkoutTemplate(
            id: "home-gym-push-barbell-db",
            title: "Home Gym Push (Barbell & DB)",
            subtitle: "Barbell bench, incline DB press, shoulders & triceps",
            minutes: 45,
            difficulty: .intermediate,
            categories: [.push, .upper, .strength, .hypertrophy, .home],
            equipment: [.barbell, .bench, .dumbbells],
            exerciseIDs: ["bar-bench", "db-incline-press", "db-overhead", "lateral-raise", "skull-crusher"],
            symbol: "dumbbell.fill"
        ),
        WorkoutTemplate(
            id: "home-gym-pull-barbell-rower",
            title: "Home Gym Pull & Rower",
            subtitle: "Rowing warm-up, heavy rows, rear delts & biceps",
            minutes: 40,
            difficulty: .intermediate,
            categories: [.pull, .upper, .strength, .home],
            equipment: [.barbell, .bench, .dumbbells, .rower],
            exerciseIDs: ["rower-steady", "bar-rdl", "row", "curl", "plank"],
            symbol: "figure.rower"
        ),
        WorkoutTemplate(
            id: "home-gym-legs-barbell-db",
            title: "Home Gym Legs (Barbell & DB)",
            subtitle: "Barbell squats, RDLs, split squats & glutes",
            minutes: 45,
            difficulty: .intermediate,
            categories: [.lower, .strength, .hypertrophy, .home],
            equipment: [.barbell, .bench, .dumbbells],
            exerciseIDs: ["bar-squat", "bar-rdl", "bulgarian-split", "db-lunge", "bridge"],
            symbol: "figure.strengthtraining.traditional"
        ),
        WorkoutTemplate(
            id: "treadmill-incline-walk-30",
            title: "Treadmill 12-3-30 Incline Walk",
            subtitle: "Low-impact Zone 2 fat-burn incline walk",
            minutes: 30,
            difficulty: .beginner,
            categories: [.cardio, .walking, .fatLoss, .home],
            equipment: [.treadmill],
            exerciseIDs: ["treadmill-walk"],
            symbol: "figure.walk"
        ),
        WorkoutTemplate(
            id: "treadmill-hiit-sprints",
            title: "Treadmill HIIT Sprints",
            subtitle: "20-minute conditioning intervals on the treadmill",
            minutes: 20,
            difficulty: .intermediate,
            categories: [.cardio, .running, .fatLoss, .athletic, .home, .short],
            equipment: [.treadmill],
            exerciseIDs: ["treadmill-walk", "treadmill-intervals"],
            symbol: "figure.run"
        ),
        WorkoutTemplate(
            id: "rower-20-conditioning",
            title: "Rowing Machine Conditioning",
            subtitle: "Full-body erg intervals + steady aerobic finish",
            minutes: 20,
            difficulty: .intermediate,
            categories: [.cardio, .fatLoss, .athletic, .fullBody, .home, .short],
            equipment: [.rower],
            exerciseIDs: ["rower-steady", "rower-intervals"],
            symbol: "figure.rower"
        ),
        WorkoutTemplate(
            id: "full-body-bodyweight-foundation",
            title: "Full-Body Bodyweight Foundation",
            subtitle: "Balanced strength & core with zero equipment",
            minutes: 25,
            difficulty: .beginner,
            categories: [.fullBody, .strength, .bodyweight, .home],
            equipment: [],
            exerciseIDs: ["squat", "incline-push", "hip-hinge", "prone-w", "plank", "calf"],
            symbol: "figure.strengthtraining.functional"
        ),
        WorkoutTemplate(
            id: "full-body-dumbbell-power",
            title: "Full-Body Dumbbell Strength",
            subtitle: "Compound lifts for total-body stimulus",
            minutes: 40,
            difficulty: .intermediate,
            categories: [.fullBody, .strength, .home, .gym],
            equipment: [.dumbbells],
            exerciseIDs: ["goblet", "db-rdl", "floor-press", "row", "db-overhead", "plank"],
            symbol: "dumbbell.fill"
        ),
        WorkoutTemplate(
            id: "upper-body-strength-gym",
            title: "Upper Body Strength",
            subtitle: "Pressing, rowing, and shoulder stability",
            minutes: 45,
            difficulty: .intermediate,
            categories: [.upper, .strength, .gym],
            equipment: [.dumbbells, .bench, .cable],
            exerciseIDs: ["bench-press", "cable-row", "db-overhead", "pulldown", "lateral-raise", "curl"],
            symbol: "dumbbell.fill"
        ),
        WorkoutTemplate(
            id: "lower-body-strength-gym",
            title: "Lower Body Strength",
            subtitle: "Quads, hamstrings, glutes, and calves",
            minutes: 45,
            difficulty: .intermediate,
            categories: [.lower, .strength, .gym],
            equipment: [.barbell, .dumbbells],
            exerciseIDs: ["bar-squat", "bar-rdl", "bulgarian-split", "bridge", "calf", "plank"],
            symbol: "figure.strengthtraining.traditional"
        ),
        WorkoutTemplate(
            id: "push-day-hypertrophy",
            title: "Push Day Strength",
            subtitle: "Chest, shoulders, and triceps focus",
            minutes: 40,
            difficulty: .intermediate,
            categories: [.push, .upper, .strength, .gym, .home],
            equipment: [.dumbbells, .bench],
            exerciseIDs: ["db-incline-press", "db-arnold-press", "pushup", "lateral-raise", "dips", "pressdown"],
            symbol: "figure.arms.open"
        ),
        WorkoutTemplate(
            id: "pull-day-back-arms",
            title: "Pull Day Back & Arms",
            subtitle: "Vertical & horizontal pulls plus biceps",
            minutes: 40,
            difficulty: .intermediate,
            categories: [.pull, .upper, .strength, .gym],
            equipment: [.pullupBar, .dumbbells, .cable],
            exerciseIDs: ["pullup", "row", "face-pull", "chinup", "hammer-curl", "prone-w"],
            symbol: "figure.climbing"
        ),
        WorkoutTemplate(
            id: "core-stability-15",
            title: "Core Stability & Bracing",
            subtitle: "Deep trunk control without neck strain",
            minutes: 15,
            difficulty: .beginner,
            categories: [.core, .bodyweight, .home, .short],
            equipment: [],
            exerciseIDs: ["dead-bug", "bird-dog", "plank", "side-plank", "bicycle-crunch"],
            symbol: "figure.core.training"
        ),
        WorkoutTemplate(
            id: "athletic-core-burn",
            title: "Athletic Core & Rotation",
            subtitle: "Anti-rotation, obliques, and loaded carries",
            minutes: 20,
            difficulty: .intermediate,
            categories: [.core, .strength, .home, .gym],
            equipment: [.dumbbells],
            exerciseIDs: ["plank", "side-plank", "russian-twist", "mountain-climbers", "farmer-carry"],
            symbol: "flame.fill"
        ),
        WorkoutTemplate(
            id: "express-12-bodyweight",
            title: "12-Minute Express Circuit",
            subtitle: "Fast full-body session when time is tight",
            minutes: 12,
            difficulty: .beginner,
            categories: [.short, .fullBody, .bodyweight, .home, .cardio],
            equipment: [],
            exerciseIDs: ["squat", "pushup", "reverse-lunge", "plank", "jumping-jacks"],
            symbol: "bolt.fill"
        ),
        WorkoutTemplate(
            id: "hiit-conditioning-20",
            title: "Metabolic Conditioning",
            subtitle: "High-energy bodyweight intervals",
            minutes: 20,
            difficulty: .advanced,
            categories: [.cardio, .fullBody, .bodyweight, .home],
            equipment: [],
            exerciseIDs: ["jumping-jacks", "burpee", "mountain-climbers", "squat", "pushup", "plank"],
            symbol: "figure.highintensity.intervaltraining"
        ),
        WorkoutTemplate(
            id: "kettlebell-power-30",
            title: "Kettlebell Hinge & Conditioning",
            subtitle: "Posterior chain power and grip endurance",
            minutes: 30,
            difficulty: .intermediate,
            categories: [.fullBody, .strength, .cardio, .home, .gym],
            equipment: [.kettlebell],
            exerciseIDs: ["kb-deadlift", "kb-swing", "kb-squat", "pushup", "plank"],
            symbol: "figure.cross.training"
        ),
        WorkoutTemplate(
            id: "run-walk-builder",
            title: "Run-Walk Endurance Builder",
            subtitle: "Aerobic base intervals + lower-body durability",
            minutes: 30,
            difficulty: .beginner,
            categories: [.running, .cardio, .bodyweight],
            equipment: [],
            exerciseIDs: ["ankle-rock", "march", "run-walk", "calf", "hamstring-stretch", "calf-stretch"],
            symbol: "figure.run"
        ),
        WorkoutTemplate(
            id: "steady-jog-session",
            title: "Steady Aerobic Run",
            subtitle: "Warm-up drills, easy jog, and hip cooldown",
            minutes: 35,
            difficulty: .intermediate,
            categories: [.running, .cardio, .bodyweight],
            equipment: [],
            exerciseIDs: ["hip-flexor", "ankle-rock", "jog", "calf-stretch", "pigeon-stretch"],
            symbol: "figure.run"
        ),
        WorkoutTemplate(
            id: "brisk-walk-recovery",
            title: "Brisk Walk & Posture Reset",
            subtitle: "Low-impact steps paired with thoracic mobility",
            minutes: 25,
            difficulty: .beginner,
            categories: [.walking, .cardio, .recovery, .bodyweight],
            equipment: [],
            exerciseIDs: ["shoulder-circles", "walk", "chest-opener", "calf-stretch"],
            symbol: "figure.walk"
        ),
        WorkoutTemplate(
            id: "indoor-cycling-endurance",
            title: "Cycling Aerobic Ride",
            subtitle: "Sustained cadence ride with hip & hamstring release",
            minutes: 35,
            difficulty: .beginner,
            categories: [.cycling, .cardio, .gym, .home],
            equipment: [.bike],
            exerciseIDs: ["hip-flexor", "bike", "hamstring-stretch", "pigeon-stretch"],
            symbol: "bicycle"
        ),
        WorkoutTemplate(
            id: "morning-mobility-12",
            title: "12-Minute Daily Mobility",
            subtitle: "Hips, spine, ankles, and shoulders",
            minutes: 12,
            difficulty: .beginner,
            categories: [.mobility, .recovery, .short, .bodyweight, .home],
            equipment: [],
            exerciseIDs: ["cat-cow", "worlds-greatest", "hip-90-90", "open-book", "ankle-rock", "shoulder-circles"],
            symbol: "figure.flexibility"
        ),
        WorkoutTemplate(
            id: "deep-flexibility-stretch",
            title: "Full-Body Flexibility & Unwind",
            subtitle: "Evening static holds for tight hips and back",
            minutes: 15,
            difficulty: .beginner,
            categories: [.flexibility, .mobility, .cooldown, .recovery, .short, .bodyweight, .home],
            equipment: [],
            exerciseIDs: ["child-pose", "pigeon-stretch", "hamstring-stretch", "hip-flexor", "chest-opener", "calf-stretch"],
            symbol: "figure.yoga"
        ),
        WorkoutTemplate(
            id: "strength-warmup-8",
            title: "Dynamic Strength Warm-Up",
            subtitle: "Prime joints, glutes, and upper back before lifting",
            minutes: 8,
            difficulty: .beginner,
            categories: [.warmup, .mobility, .short, .bodyweight, .home, .gym],
            equipment: [],
            exerciseIDs: ["cat-cow", "worlds-greatest", "bridge", "wall-slide", "march"],
            symbol: "sun.max.fill"
        ),
        WorkoutTemplate(
            id: "post-workout-cooldown-8",
            title: "Post-Workout Cooldown",
            subtitle: "Down-regulate heart rate and restore range of motion",
            minutes: 8,
            difficulty: .beginner,
            categories: [.cooldown, .flexibility, .recovery, .short, .bodyweight, .home, .gym],
            equipment: [],
            exerciseIDs: ["child-pose", "open-book", "hamstring-stretch", "hip-flexor", "chest-opener"],
            symbol: "figure.cooldown"
        ),
        WorkoutTemplate(
            id: "active-recovery-flow",
            title: "Active Recovery Flow",
            subtitle: "Gentle movement to clear stiffness between hard days",
            minutes: 18,
            difficulty: .beginner,
            categories: [.recovery, .mobility, .bodyweight, .home],
            equipment: [],
            exerciseIDs: ["cat-cow", "adductor-rock", "hip-90-90", "bird-dog", "wall-slide", "child-pose"],
            symbol: "leaf.fill"
        ),
        WorkoutTemplate(
            id: "home-bands-upper",
            title: "Resistance Band Upper Sculpt",
            subtitle: "Joint-friendly rows, pulls, and pressing at home",
            minutes: 25,
            difficulty: .beginner,
            categories: [.upper, .home, .strength],
            equipment: [.band],
            exerciseIDs: ["band-row", "band-pull", "pushup", "prone-w", "plank"],
            symbol: "figure.strengthtraining.functional"
        ),
        WorkoutTemplate(
            id: "lower-glute-sculpt-home",
            title: "Home Glutes & Legs",
            subtitle: "Single-leg balance and posterior chain endurance",
            minutes: 25,
            difficulty: .beginner,
            categories: [.lower, .bodyweight, .home],
            equipment: [],
            exerciseIDs: ["squat", "reverse-lunge", "side-lunge", "single-bridge", "clamshell", "wall-sit", "calf"],
            symbol: "figure.step.training"
        ),
        WorkoutTemplate(
            id: "barbell-strength-classic",
            title: "Barbell Classic Strength",
            subtitle: "Squat, bench, and Romanian deadlift foundation",
            minutes: 50,
            difficulty: .advanced,
            categories: [.fullBody, .strength, .gym],
            equipment: [.barbell, .bench],
            exerciseIDs: ["bar-squat", "bar-bench", "bar-rdl", "row", "plank"],
            symbol: "figure.strengthtraining.traditional"
        ),
        WorkoutTemplate(
            id: "beginner-low-impact-15",
            title: "Low-Impact Starter Session",
            subtitle: "Joint-friendly foundational strength from scratch",
            minutes: 15,
            difficulty: .beginner,
            categories: [.short, .fullBody, .bodyweight, .home, .recovery],
            equipment: [],
            exerciseIDs: ["chair-squat", "wall-push", "bridge", "bird-dog", "toe-lift", "march"],
            symbol: "heart.fill"
        ),
        // MARK: - Structured Splits & Specialty Workouts (48 Total)
        WorkoutTemplate(
            id: "ppl-push-a-heavy",
            title: "Push A · Heavy Chest & Shoulders",
            subtitle: "Barbell bench, incline press, OHP, lateral raises & tricep pushdown",
            minutes: 50,
            difficulty: .intermediate,
            categories: [.push, .upper, .strength, .gym],
            equipment: [.barbell, .bench, .rack, .dumbbells, .cable],
            exerciseIDs: ["bar-bench", "incline-barbell", "db-overhead", "cable-fly", "cable-lateral-raise", "pressdown"],
            symbol: "dumbbell.fill"
        ),
        WorkoutTemplate(
            id: "ppl-pull-a-heavy",
            title: "Pull A · Back Width & Biceps",
            subtitle: "Pull-ups, barbell rows, seated cable row, face pulls & curls",
            minutes: 50,
            difficulty: .intermediate,
            categories: [.pull, .upper, .strength, .gym],
            equipment: [.pullupBar, .barbell, .cable, .dumbbells],
            exerciseIDs: ["pullup", "barbell-row", "seated-cable-row", "face-pull", "incline-db-curl", "hammer-curl"],
            symbol: "figure.climbing"
        ),
        WorkoutTemplate(
            id: "ppl-legs-a-heavy",
            title: "Legs A · Quad & Posterior Power",
            subtitle: "Back squat, barbell RDL, leg press, hamstring curl & calves",
            minutes: 55,
            difficulty: .intermediate,
            categories: [.lower, .strength, .gym],
            equipment: [.barbell, .rack, .cable],
            exerciseIDs: ["bar-squat", "bar-rdl", "leg-press", "leg-extension", "leg-curl", "calf"],
            symbol: "figure.strengthtraining.traditional"
        ),
        WorkoutTemplate(
            id: "ppl-push-b-hypertrophy",
            title: "Push B · Hypertrophy & Delts",
            subtitle: "Incline DB press, barbell OHP, dips, flys & overhead tricep stretch",
            minutes: 45,
            difficulty: .intermediate,
            categories: [.push, .upper, .strength, .gym],
            equipment: [.dumbbells, .bench, .barbell, .rack],
            exerciseIDs: ["db-incline-press", "barbell-ohp", "dips", "db-fly", "lateral-raise", "overhead-tricep"],
            symbol: "figure.arms.open"
        ),
        WorkoutTemplate(
            id: "ppl-pull-b-thickness",
            title: "Pull B · Upper Back Thickness",
            subtitle: "Chest-supported rows, lat pulldown, straight-arm pulldown & rear delts",
            minutes: 45,
            difficulty: .intermediate,
            categories: [.pull, .upper, .strength, .gym],
            equipment: [.dumbbells, .bench, .cable],
            exerciseIDs: ["chest-supported-row", "pulldown", "straight-arm-pulldown", "rear-delt-fly", "shrugs", "cable-curl"],
            symbol: "figure.strengthtraining.functional"
        ),
        WorkoutTemplate(
            id: "ppl-legs-b-glutes",
            title: "Legs B · Glutes & Hamstrings",
            subtitle: "Barbell hip thrust, DB RDL, walking lunges, leg curl & core",
            minutes: 50,
            difficulty: .intermediate,
            categories: [.lower, .strength, .gym],
            equipment: [.barbell, .bench, .dumbbells, .cable],
            exerciseIDs: ["hip-thrust", "db-rdl", "walking-lunge", "leg-curl", "calf", "hanging-leg-raise"],
            symbol: "figure.step.training"
        ),
        WorkoutTemplate(
            id: "arnold-chest-back",
            title: "Chest & Back Superset",
            subtitle: "Classic antagonist pairing for maximum pump and balance",
            minutes: 50,
            difficulty: .advanced,
            categories: [.upper, .strength, .gym],
            equipment: [.barbell, .bench, .rack, .dumbbells, .cable, .pullupBar],
            exerciseIDs: ["bar-bench", "pullup", "db-incline-press", "seated-cable-row", "cable-fly", "straight-arm-pulldown"],
            symbol: "flame.fill"
        ),
        WorkoutTemplate(
            id: "arnold-shoulders-arms",
            title: "Shoulders & Arms Sculpt",
            subtitle: "3D delts paired with heavy bicep and tricep supersets",
            minutes: 45,
            difficulty: .intermediate,
            categories: [.upper, .strength, .gym, .home],
            equipment: [.dumbbells, .bench, .cable],
            exerciseIDs: ["db-arnold-press", "cable-lateral-raise", "rear-delt-fly", "incline-db-curl", "skull-crusher", "hammer-curl", "pressdown"],
            symbol: "dumbbell.fill"
        ),
        WorkoutTemplate(
            id: "upper-a-strength",
            title: "Upper Body A · Heavy Compound",
            subtitle: "Bench press, barbell row, OHP, pulldown & arms",
            minutes: 50,
            difficulty: .intermediate,
            categories: [.upper, .strength, .gym],
            equipment: [.barbell, .bench, .rack, .cable, .dumbbells],
            exerciseIDs: ["bar-bench", "barbell-row", "barbell-ohp", "pulldown", "curl", "pressdown"],
            symbol: "dumbbell.fill"
        ),
        WorkoutTemplate(
            id: "upper-b-hypertrophy",
            title: "Upper Body B · Volume & Detail",
            subtitle: "Incline DB press, seated cable row, lateral raise & triceps",
            minutes: 45,
            difficulty: .intermediate,
            categories: [.upper, .strength, .gym],
            equipment: [.dumbbells, .bench, .cable],
            exerciseIDs: ["db-incline-press", "seated-cable-row", "db-flat-press", "face-pull", "lateral-raise", "overhead-tricep"],
            symbol: "figure.strengthtraining.functional"
        ),
        WorkoutTemplate(
            id: "lower-a-quads",
            title: "Lower Body A · Squat Focus",
            subtitle: "Back squat, goblet squat, leg extension, leg curl & calves",
            minutes: 50,
            difficulty: .intermediate,
            categories: [.lower, .strength, .gym],
            equipment: [.barbell, .rack, .dumbbells, .cable],
            exerciseIDs: ["bar-squat", "walking-lunge", "leg-extension", "leg-curl", "calf", "cable-crunch"],
            symbol: "figure.strengthtraining.traditional"
        ),
        WorkoutTemplate(
            id: "lower-b-posterior",
            title: "Lower Body B · Hinge & Glutes",
            subtitle: "Barbell RDL, hip thrust, Bulgarian split squat & core",
            minutes: 50,
            difficulty: .intermediate,
            categories: [.lower, .strength, .gym],
            equipment: [.barbell, .bench, .dumbbells],
            exerciseIDs: ["bar-rdl", "hip-thrust", "bulgarian-split", "leg-press", "calf", "plank"],
            symbol: "figure.strengthtraining.traditional"
        ),
        WorkoutTemplate(
            id: "db-only-full-body",
            title: "Dumbbell-Only Full Body",
            subtitle: "Complete home gym hypertrophy using just dumbbells",
            minutes: 40,
            difficulty: .beginner,
            categories: [.fullBody, .strength, .home],
            equipment: [.dumbbells],
            exerciseIDs: ["goblet", "db-rdl", "floor-press", "row", "db-overhead", "hammer-curl"],
            symbol: "dumbbell.fill"
        ),
        WorkoutTemplate(
            id: "db-only-upper",
            title: "Dumbbell-Only Upper Body",
            subtitle: "Press, row, shoulders & arms with zero machines",
            minutes: 35,
            difficulty: .beginner,
            categories: [.upper, .strength, .home],
            equipment: [.dumbbells, .bench],
            exerciseIDs: ["bench-press", "chest-supported-row", "db-arnold-press", "lateral-raise", "preacher-curl", "skull-crusher"],
            symbol: "dumbbell.fill"
        ),
        WorkoutTemplate(
            id: "db-only-lower",
            title: "Dumbbell-Only Lower Body",
            subtitle: "Goblet squats, RDLs, walking lunges & calves at home",
            minutes: 35,
            difficulty: .beginner,
            categories: [.lower, .strength, .home],
            equipment: [.dumbbells],
            exerciseIDs: ["goblet", "db-rdl", "walking-lunge", "bulgarian-split", "calf", "farmer-carry"],
            symbol: "figure.step.training"
        ),
        WorkoutTemplate(
            id: "calisthenics-upper-mastery",
            title: "Calisthenics Upper Mastery",
            subtitle: "Pull-ups, dips, pike push-ups, diamond push-ups & hollow hold",
            minutes: 35,
            difficulty: .intermediate,
            categories: [.upper, .bodyweight, .strength, .home],
            equipment: [.pullupBar, .bench],
            exerciseIDs: ["pullup", "dips", "pike-pushup", "inverted-row", "diamond-pushup", "hollow-hold"],
            symbol: "figure.gymnastics"
        ),
        WorkoutTemplate(
            id: "calisthenics-full-body-zero-gear",
            title: "Zero-Gear Athletic Calisthenics",
            subtitle: "Push-ups, pike press, jump squats, lunges & core anywhere",
            minutes: 30,
            difficulty: .beginner,
            categories: [.fullBody, .bodyweight, .home, .strength],
            equipment: [],
            exerciseIDs: ["pushup", "pike-pushup", "squat", "reverse-lunge", "diamond-pushup", "hollow-hold"],
            symbol: "figure.strengthtraining.functional"
        ),
        WorkoutTemplate(
            id: "chest-triceps-blast",
            title: "Chest & Triceps Builder",
            subtitle: "Focused pressing volume and full-stretch tricep finishers",
            minutes: 40,
            difficulty: .intermediate,
            categories: [.push, .upper, .strength, .gym],
            equipment: [.dumbbells, .bench, .cable],
            exerciseIDs: ["bench-press", "db-incline-press", "cable-fly", "dips", "overhead-tricep", "pressdown"],
            symbol: "flame.fill"
        ),
        WorkoutTemplate(
            id: "back-biceps-builder",
            title: "Back & Biceps Builder",
            subtitle: "Pull-ups, rows, pulldowns, incline curls & hammer curls",
            minutes: 40,
            difficulty: .intermediate,
            categories: [.pull, .upper, .strength, .gym],
            equipment: [.pullupBar, .cable, .dumbbells, .bench],
            exerciseIDs: ["pullup", "seated-cable-row", "pulldown", "rear-delt-fly", "incline-db-curl", "hammer-curl"],
            symbol: "figure.climbing"
        ),
        WorkoutTemplate(
            id: "abs-core-gym-15",
            title: "Weighted Abs & Hanging Core",
            subtitle: "Hanging leg raises, cable crunches, hollow hold & side plank",
            minutes: 15,
            difficulty: .intermediate,
            categories: [.core, .short, .gym],
            equipment: [.pullupBar, .cable],
            exerciseIDs: ["hanging-leg-raise", "cable-crunch", "hollow-hold", "side-plank"],
            symbol: "figure.core.training"
        ),
        WorkoutTemplate(
            id: "sprint-athletic-conditioning",
            title: "Sprint & Athletic Conditioning",
            subtitle: "Explosive strides, jump squats, mountain climbers & core",
            minutes: 25,
            difficulty: .advanced,
            categories: [.running, .cardio, .bodyweight],
            equipment: [],
            exerciseIDs: ["worlds-greatest", "sprint-intervals", "jump-squat", "mountain-climbers", "hamstring-stretch"],
            symbol: "figure.run"
        ),
        WorkoutTemplate(
            id: "rowing-full-body-metcon",
            title: "Rowing & Strength Metcon",
            subtitle: "Erg intervals paired with push-ups, squats & carries",
            minutes: 30,
            difficulty: .intermediate,
            categories: [.cardio, .fullBody, .gym],
            equipment: [.cable, .dumbbells],
            exerciseIDs: ["rower", "goblet", "pushup", "farmer-carry", "plank"],
            symbol: "figure.rower"
        ),
        WorkoutTemplate(
            id: "quick-15-dumbbell-pump",
            title: "15-Minute Dumbbell Upper Pump",
            subtitle: "Fast high-density upper-body session when short on time",
            minutes: 15,
            difficulty: .beginner,
            categories: [.short, .upper, .home],
            equipment: [.dumbbells],
            exerciseIDs: ["floor-press", "row", "db-overhead", "hammer-curl", "overhead-tricep"],
            symbol: "bolt.fill"
        ),
        WorkoutTemplate(
            id: "barbell-5x5-foundation",
            title: "Barbell 5×5 Strength Classic",
            subtitle: "Squat, bench press, barbell row & hanging core",
            minutes: 50,
            difficulty: .intermediate,
            categories: [.fullBody, .strength, .gym],
            equipment: [.barbell, .rack, .bench, .pullupBar],
            exerciseIDs: ["bar-squat", "bar-bench", "barbell-row", "barbell-ohp", "hanging-leg-raise"],
            symbol: "figure.strengthtraining.traditional"
        )
    ]

    public static let templates: [WorkoutTemplate] = {
        let existing = Set(flagshipTemplates.map(\.id))
        return flagshipTemplates + WorkoutProgramBuilder.buildCuratedLibrary(existingIDs: existing)
    }()

    public static func filter(
        category: WorkoutCategory = .all,
        duration: WorkoutDurationFilter = .any,
        difficulty: TrainingExperience? = nil,
        bodyweightOnly: Bool = false,
        favoritesOnly: Bool = false,
        favoriteIDs: Set<String> = [],
        query: String = ""
    ) -> [WorkoutTemplate] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return templates.filter { t in
            if category != .all && !t.categories.contains(category) { return false }
            if !duration.matches(t.minutes) { return false }
            if let difficulty, t.difficulty != difficulty { return false }
            if bodyweightOnly && !t.equipment.isEmpty { return false }
            if favoritesOnly && !favoriteIDs.contains(t.id) { return false }
            if !q.isEmpty {
                let hay = "\(t.title) \(t.subtitle) \(t.categories.map(\.rawValue).joined(separator: " "))".lowercased()
                if !hay.contains(q) { return false }
            }
            return true
        }
    }
}

public extension TrainingState {
    func inferredGoal(for template: WorkoutTemplate) -> TrainingGoal {
        if template.categories.contains(.fatLoss) { return .fatLoss }
        if template.categories.contains(.hypertrophy) { return .muscle }
        if template.categories.contains(.strength) { return .strength }
        if template.categories.contains(.running) { return .running }
        if template.categories.contains(.walking) { return .walking }
        if template.categories.contains(.cycling) { return .cycling }
        if template.categories.contains(.mobility) || template.categories.contains(.flexibility) || template.categories.contains(.recovery) { return .mobility }
        if template.categories.contains(.bodyweight) || template.categories.contains(.calisthenics) { return .bodyweight }
        if template.categories.contains(.cardio) { return .endurance }
        return .general
    }

    func previewPrescriptions(
        for template: WorkoutTemplate,
        preset: LiveIntensityPreset = .normal,
        now: Date = Date()
    ) -> [TrainingPrescription] {
        let goal = inferredGoal(for: template)
        let is5x5 = template.title.contains("5×5") || template.title.lowercased().contains("5x5")
        let validIDs = template.exerciseIDs.filter { exercise(id: $0) != nil }
        return validIDs.compactMap { id -> TrainingPrescription? in
            guard let ex = exercise(id: id) else { return nil }
            var base = prescription(for: ex, goal: goal, easy: preset == .lighter, minutes: template.minutes, now: now)
            if is5x5 && [.squat, .hinge, .push, .pull, .overhead].contains(ex.movement) {
                base.sets = 5
                base.reps = 5
                base.rest = 150
            }
            return scalePrescription(base, preset: preset)
        }
    }

    @discardableResult
    mutating func startTemplate(
        _ template: WorkoutTemplate,
        preset: LiveIntensityPreset = .normal,
        now: Date = Date(),
        forceReplaceActive: Bool = false
    ) -> Bool {
        if active != nil {
            if forceReplaceActive || isStaleActive(asOf: now) {
                active = nil
            } else {
                return false
            }
        }
        let items = previewPrescriptions(for: template, preset: preset, now: now)
        guard !items.isEmpty else { return false }
        active = TrainingWorkout(
            title: template.title,
            startedAt: now,
            planDate: nil,
            items: items,
            sets: []
        )
        return true
    }
}
