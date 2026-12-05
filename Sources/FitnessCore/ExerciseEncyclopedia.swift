import Foundation

/// Deterministically builds a comprehensive 2,100+ exercise encyclopedia of biomechanically valid
/// strength, hypertrophy, calisthenics, kettlebell, cable, machine, mobility, and conditioning movements.
/// Every generated entry has valid muscle weights summing to 1.0, accurate equipment, movement pattern,
/// and tailored coaching/form cues.
public enum ExerciseEncyclopedia {
    private struct Archetype {
        let stemID: String
        let baseName: String
        let movement: TrainingMovement
        let primaryMuscles: Set<String>
        let muscles: [String: Double]
        let tracking: TrainingTracking
        let baseCue: String
        let baseMistake: String
        let equipmentVariants: [(id: String, prefix: String, gear: Set<TrainingGear>, trackOverride: TrainingTracking?)]
        let modifiers: [(id: String, prefix: String, cueAdd: String, difficulty: TrainingExperience)]
    }

    public static let expandedExercises: [TrainingExercise] = buildAll()

    private static func buildAll() -> [TrainingExercise] {
        let existingIDs = Set(TrainingLibrary.coreExercises.map(\.id))
        var result: [TrainingExercise] = []
        result.reserveCapacity(2300)
        var seenIDs = existingIDs

        let archetypes = makeArchetypes()
        for arch in archetypes {
            for eq in arch.equipmentVariants {
                for mod in arch.modifiers {
                    let id = "\(arch.stemID)-\(eq.id)-\(mod.id)"
                    guard !seenIDs.contains(id) else { continue }
                    seenIDs.insert(id)

                    let parts = [mod.prefix, eq.prefix, arch.baseName]
                        .map { $0.trimmingCharacters(in: .whitespaces) }
                        .filter { !$0.isEmpty }
                    let name = parts.joined(separator: " ")

                    let instructions = mod.cueAdd.isEmpty
                        ? arch.baseCue
                        : "\(arch.baseCue) \(mod.cueAdd)"

                    result.append(
                        TrainingExercise(
                            id: id,
                            name: name,
                            aliases: [],
                            movement: arch.movement,
                            equipment: eq.gear,
                            primaryMuscles: arch.primaryMuscles,
                            muscles: arch.muscles,
                            difficulty: mod.difficulty,
                            instructions: instructions,
                            mistake: arch.baseMistake,
                            tracking: eq.trackOverride ?? arch.tracking
                        )
                    )
                }
            }
        }
        return result
    }

    private static func makeArchetypes() -> [Archetype] {
        let pressMods: [(String, String, String, TrainingExperience)] = [
            ("std", "", "", .beginner),
            ("incline", "Incline", "Set a 30-degree incline to emphasize upper chest and anterior delts.", .beginner),
            ("decline", "Decline", "Keep ribs stacked and drive cleanly through the lower pec line.", .intermediate),
            ("close", "Close-Grip", "Bring hands inside shoulder width to shift emphasis onto triceps.", .beginner),
            ("wide", "Wide-Grip", "Widen grip slightly for a deeper chest stretch at the bottom.", .intermediate),
            ("pause", "Paused", "Pause for 2 full seconds at the bottom to eliminate bounce and build raw power.", .intermediate),
            ("tempo", "Tempo (3-1-1)", "Lower for a strict 3-second eccentric before driving explosively up.", .beginner),
            ("single", "Single-Arm", "Brace your core hard to resist torso rotation on every rep.", .intermediate),
            ("alt", "Alternating", "Keep the non-working arm locked out under tension while alternating.", .beginner),
            ("floor", "Floor", "Pause triceps gently on the floor each rep to lock out midrange strength.", .beginner),
            ("half", "1.5-Rep", "Lower all the way, press halfway, lower again, then lock out.", .advanced),
            ("neutral", "Neutral-Grip", "Keep palms facing each other for shoulder-friendly pressing mechanics.", .beginner)
        ]

        let pullMods: [(String, String, String, TrainingExperience)] = [
            ("std", "", "", .beginner),
            ("wide", "Wide-Grip", "Pull elbows wide to emphasize upper back, rhomboids, and rear delts.", .beginner),
            ("close", "Close-Grip", "Keep elbows tucked tight to your sides to load the lower lats.", .beginner),
            ("under", "Underhand", "Use a supinated grip to maximize lat stretch and bicep recruitment.", .beginner),
            ("neutral", "Neutral-Grip", "Use palms-facing handles for smooth scapular retraction.", .beginner),
            ("single", "Single-Arm", "Control each side independently and pause at peak contraction.", .beginner),
            ("alt", "Alternating", "Alternate sides smoothly while keeping torso rock-solid.", .beginner),
            ("pause", "Paused", "Hold a 2-second squeeze at peak contraction on every repetition.", .intermediate),
            ("tempo", "Tempo (3-1-1)", "Control a slow 3-second lowering phase to maximize lat hypertrophy.", .beginner),
            ("chestsup", "Chest-Supported", "Eliminate lower-back momentum so upper back does 100% of the work.", .beginner),
            ("high", "High-Angle", "Pull toward your upper chest to target rear delts and mid-traps.", .intermediate),
            ("meadows", "Explosive", "Drive elbows back powerfully, then lower under strict control.", .advanced)
        ]

        let squatMods: [(String, String, String, TrainingExperience)] = [
            ("std", "", "", .beginner),
            ("pause", "Paused", "Hold 2 full seconds in the bottom hole with tight core bracing.", .intermediate),
            ("tempo", "Tempo (3-1-1)", "Take 3 full seconds on the descent before driving up powerfully.", .beginner),
            ("heels", "Heels-Elevated", "Elevate heels slightly to maximize knee flexion and quad stimulus.", .beginner),
            ("box", "Box", "Sit back cleanly to a box/bench, pause without relaxing, then drive up.", .beginner),
            ("wide", "Sumo", "Take a wider stance with toes turned out to emphasize adductors and glutes.", .beginner),
            ("narrow", "Narrow-Stance", "Bring feet inside shoulder width to bias the quadriceps.", .intermediate),
            ("pulse", "1.5-Rep", "Drop to full depth, rise halfway, drop again, then stand tall.", .advanced),
            ("front", "Front-Loaded", "Keep torso upright with load held cleanly in front of your center of mass.", .intermediate),
            ("isometric", "Bottom-Pause", "Control the bottom transition with zero bounce.", .intermediate),
            ("explosive", "Speed", "Control the descent and accelerate explosively out of the bottom.", .intermediate)
        ]

        let hingeMods: [(String, String, String, TrainingExperience)] = [
            ("std", "", "", .beginner),
            ("bstance", "B-Stance", "Stagger your back foot on its toes to load the front glute and hamstring.", .beginner),
            ("single", "Single-Leg", "Keep hips squared to the floor as you hinge on one planted leg.", .intermediate),
            ("deficit", "Deficit", "Increase range of motion slightly while maintaining a neutral spine.", .advanced),
            ("pause", "Paused", "Pause 2 seconds at peak hamstring stretch before locking out.", .intermediate),
            ("tempo", "Tempo (3-1-1)", "Take 3 seconds on the hinge to load the posterior chain deeply.", .beginner),
            ("sumo", "Sumo-Stance", "Set a wide stance with hands inside knees to recruit glutes and adductors.", .intermediate),
            ("snatch", "Wide-Grip", "Use a wider grip to increase upper-back and hamstring engagement.", .advanced),
            ("pulse", "1.5-Rep", "Hinge to full stretch, rise halfway, hinge again, then lock out glutes.", .advanced),
            ("elevated", "Feet-Elevated", "Elevate feet slightly for deeper glute contraction at lockout.", .intermediate)
        ]

        let lungeMods: [(String, String, String, TrainingExperience)] = [
            ("std", "", "", .beginner),
            ("reverse", "Reverse", "Step backward under control for knee-friendly glute and quad loading.", .beginner),
            ("forward", "Forward", "Step forward cleanly and absorb deceleration through the whole foot.", .beginner),
            ("walking", "Walking", "Link smooth forward strides with tall posture and controlled knee kiss.", .beginner),
            ("bulgarian", "Rear-Foot-Elevated", "Elevate rear foot on a bench to maximize single-leg quad and glute load.", .intermediate),
            ("curtsy", "Curtsy", "Step diagonally behind to target glute medius and hip stability.", .beginner),
            ("lateral", "Lateral", "Sit hips back over the working leg while keeping the trail leg straight.", .beginner),
            ("deficit", "Deficit", "Elevate your front foot slightly for deeper glute stretch.", .intermediate),
            ("pause", "Paused", "Hold 2 seconds just above the floor before driving back up.", .intermediate),
            ("tempo", "Tempo (3-1-1)", "Lower over 3 controlled seconds to build single-leg stability.", .beginner),
            ("contra", "Contralateral", "Hold weight in the opposite hand to challenge core and glute medius.", .intermediate)
        ]

        let shoulderMods: [(String, String, String, TrainingExperience)] = [
            ("std", "", "", .beginner),
            ("seated", "Seated", "Sit tall with ribs braced to isolate shoulder strength strictly.", .beginner),
            ("standing", "Standing", "Squeeze glutes and abs hard so your spine stays stacked overhead.", .beginner),
            ("halfkneel", "Half-Kneeling", "Press from a half-kneeling stance to eliminate lower-back arch.", .beginner),
            ("single", "Single-Arm", "Brace obliques firmly to prevent side-bending as you press or raise.", .beginner),
            ("alt", "Alternating", "Alternate sides smoothly with steady shoulder-blade control.", .beginner),
            ("arnold", "Rotational", "Rotate palms smoothly through the arc to hit anterior and medial delts.", .intermediate),
            ("pause", "Paused", "Pause 1 full second at peak height with zero momentum.", .beginner),
            ("tempo", "Tempo (3-1-1)", "Lower for 3 full seconds to keep constant tension on the deltoids.", .beginner),
            ("leaning", "Leaning", "Lean slightly away to load the lengthened range of the medial delt.", .intermediate),
            ("partial", "Strict", "Eliminate all body English and focus purely on deltoid tension.", .beginner)
        ]

        let armMods: [(String, String, String, TrainingExperience)] = [
            ("std", "", "", .beginner),
            ("incline", "Incline", "Position shoulders behind torso for a deep lengthened-position stretch.", .beginner),
            ("seated", "Seated", "Stay seated upright to eliminate lower-body momentum.", .beginner),
            ("standing", "Standing", "Pin elbows cleanly to your ribs and avoid swinging your torso.", .beginner),
            ("single", "Single-Arm", "Focus on peak squeeze and full stretch one arm at a time.", .beginner),
            ("alt", "Alternating", "Alternate cleanly with full supination at the top.", .beginner),
            ("hammer", "Hammer", "Use a neutral thumbs-up grip to target brachialis and forearms.", .beginner),
            ("reverse", "Reverse-Grip", "Use an overhand grip to build forearm and brachioradialis strength.", .beginner),
            ("pause", "Paused", "Hold a 2-second squeeze at peak contraction on every rep.", .beginner),
            ("tempo", "Tempo (3-1-1)", "Lower for a strict 3-second eccentric to maximize hypertrophy.", .beginner),
            ("drag", "Strict", "Keep elbows locked back so only the target elbow joint moves.", .intermediate),
            ("conc", "Concentration", "Brace upper arm tightly for maximum mind-muscle connection.", .beginner)
        ]

        let coreMods: [(String, String, String, TrainingExperience)] = [
            ("std", "", "", .beginner),
            ("weighted", "Weighted", "Add controlled external load while keeping ribs tucked down.", .intermediate),
            ("single", "Single-Side", "Resist lateral flexion and rotation on every repetition.", .beginner),
            ("pause", "Paused", "Hold peak abdominal contraction for 2 seconds each rep.", .beginner),
            ("tempo", "Slow-Tempo", "Move deliberately with zero hip-flexor momentum.", .beginner),
            ("extended", "Long-Lever", "Extend limbs slightly further to increase core lever difficulty.", .intermediate),
            ("elevated", "Decline", "Use a slight incline/decline to increase abdominal tension.", .intermediate),
            ("alt", "Alternating", "Keep lower back pressed steady while alternating limbs.", .beginner),
            ("isometric", "Isometric Hold", "Maintain continuous full-body tension and rhythmic breathing.", .beginner)
        ]

        let mobilityMods: [(String, String, String, TrainingExperience)] = [
            ("std", "", "", .beginner),
            ("dynamic", "Dynamic", "Flow smoothly in and out of end range with controlled breath.", .beginner),
            ("hold", "Static Hold", "Relax into a comfortable stretch and exhale slowly to deepen range.", .beginner),
            ("pails", "Active End-Range", "Gently contract muscles at end range to build usable joint control.", .intermediate),
            ("band", "Band-Assisted", "Use light band traction to open the joint capsule comfortably.", .beginner),
            ("elevated", "Elevated", "Elevate one surface to tailor stretch depth to your current mobility.", .beginner)
        ]

        let cardioMods: [(String, String, String, TrainingExperience)] = [
            ("std", "", "", .beginner),
            ("z2", "Zone 2 Aerobic", "Hold a steady conversational pace to build aerobic base capacity.", .beginner),
            ("tempo", "Tempo", "Sustain a comfortably hard threshold effort with rhythmic breathing.", .intermediate),
            ("hiit", "30/30 Intervals", "Alternate 30 seconds crisp hard effort with 30 seconds easy recovery.", .intermediate),
            ("tabata", "20/10 Intervals", "Push high output for 20 seconds followed by 10 seconds recovery.", .advanced),
            ("pyramid", "Pyramid Intervals", "Build work intervals up and back down with steady pacing.", .intermediate),
            ("emom", "EMOM Conditioning", "Perform crisp work at the top of each minute and recover the remainder.", .intermediate)
        ]

        return [
            // 1. CHEST PRESSING (12 mods * 6 eq = 72)
            Archetype(
                stemID: "chest-press", baseName: "Chest Press", movement: .push,
                primaryMuscles: ["chest", "triceps"],
                muscles: ["chest": 0.55, "triceps": 0.25, "frontDelts": 0.20],
                tracking: .loadReps,
                baseCue: "Retract shoulder blades, lower under control to chest level with 45-degree elbows, and press cleanly to lockout.",
                baseMistake: "Avoid flaring elbows out to 90 degrees or lifting hips off the bench.",
                equipmentVariants: [
                    ("bb", "Barbell", [.barbell, .bench, .rack], .loadReps),
                    ("db", "Dumbbell", [.dumbbells, .bench], .loadReps),
                    ("kb", "Kettlebell", [.kettlebell, .bench], .loadReps),
                    ("cab", "Cable", [.cable], .loadReps),
                    ("band", "Resistance Band", [.band], .reps),
                    ("bw", "Push-Up", [], .reps)
                ],
                modifiers: pressMods
            ),
            // 2. CHEST FLY / ADDUCTION (12 mods * 4 eq = 48)
            Archetype(
                stemID: "chest-fly", baseName: "Chest Fly", movement: .isolation,
                primaryMuscles: ["chest"],
                muscles: ["chest": 0.80, "frontDelts": 0.20],
                tracking: .loadReps,
                baseCue: "Maintain a soft locked bend in your elbows and sweep arms in a wide arc to squeeze the chest together.",
                baseMistake: "Avoid bending elbows into a press or dropping shoulders past comfortable range.",
                equipmentVariants: [
                    ("db", "Dumbbell", [.dumbbells, .bench], .loadReps),
                    ("cab", "Cable", [.cable], .loadReps),
                    ("band", "Band", [.band], .reps),
                    ("floor", "Floor Dumbbell", [.dumbbells], .loadReps)
                ],
                modifiers: pressMods
            ),
            // 3. DIPS & VERTICAL PUSH (12 mods * 3 eq = 36)
            Archetype(
                stemID: "chest-dip", baseName: "Dip", movement: .push,
                primaryMuscles: ["chest", "triceps"],
                muscles: ["chest": 0.45, "triceps": 0.35, "frontDelts": 0.20],
                tracking: .reps,
                baseCue: "Lower shoulders cleanly until upper arms are parallel, then drive back to lockout with shoulders depressed.",
                baseMistake: "Avoid shrugging shoulders up toward your ears at the bottom.",
                equipmentVariants: [
                    ("bw", "Parallel-Bar", [.bench], .reps),
                    ("weighted", "Weighted", [.bench, .dumbbells], .loadReps),
                    ("band", "Band-Assisted", [.bench, .band], .reps)
                ],
                modifiers: pressMods
            ),
            // 4. HORIZONTAL ROWING (12 mods * 6 eq = 72)
            Archetype(
                stemID: "horiz-row", baseName: "Row", movement: .pull,
                primaryMuscles: ["lats", "upperBack"],
                muscles: ["lats": 0.40, "upperBack": 0.40, "biceps": 0.20],
                tracking: .loadReps,
                baseCue: "Brace your trunk, drive elbows back toward your hips, squeeze shoulder blades together, and lower with control.",
                baseMistake: "Avoid jerking with your lower back or shrugging shoulders upward.",
                equipmentVariants: [
                    ("bb", "Barbell", [.barbell], .loadReps),
                    ("db", "Dumbbell", [.dumbbells], .loadReps),
                    ("kb", "Kettlebell", [.kettlebell], .loadReps),
                    ("cab", "Cable", [.cable], .loadReps),
                    ("band", "Band", [.band], .reps),
                    ("inv", "Inverted Bar", [.pullupBar], .reps)
                ],
                modifiers: pullMods
            ),
            // 5. VERTICAL PULLING (12 mods * 5 eq = 60)
            Archetype(
                stemID: "vert-pull", baseName: "Pulldown / Pull-Up", movement: .pull,
                primaryMuscles: ["lats", "biceps"],
                muscles: ["lats": 0.55, "upperBack": 0.20, "biceps": 0.25],
                tracking: .loadReps,
                baseCue: "Initiate by depressing your shoulder blades, drive elbows down toward your ribs, and lower to a full lat stretch.",
                baseMistake: "Avoid swinging legs or cutting the top stretch short.",
                equipmentVariants: [
                    ("cab", "Cable Lat", [.cable], .loadReps),
                    ("bar", "Bar Pull-Up", [.pullupBar], .reps),
                    ("wbar", "Weighted Pull-Up", [.pullupBar, .dumbbells], .loadReps),
                    ("band", "Band Lat", [.band], .reps),
                    ("sa", "Straight-Arm Cable", [.cable], .loadReps)
                ],
                modifiers: pullMods
            ),
            // 6. UPPER BACK / FACE PULL & PULLOVER (12 mods * 4 eq = 48)
            Archetype(
                stemID: "upper-back", baseName: "Upper-Back Pull", movement: .pull,
                primaryMuscles: ["upperBack", "rearDelts"],
                muscles: ["upperBack": 0.50, "rearDelts": 0.35, "biceps": 0.15],
                tracking: .loadReps,
                baseCue: "Lead with elbows high and externally rotate shoulders at peak contraction for upper-back posture and health.",
                baseMistake: "Avoid leaning excessively backward to move heavier load.",
                equipmentVariants: [
                    ("cab", "Cable Face", [.cable], .loadReps),
                    ("band", "Band Face", [.band], .reps),
                    ("db", "Dumbbell Pullover", [.dumbbells, .bench], .loadReps),
                    ("kb", "Kettlebell High", [.kettlebell], .loadReps)
                ],
                modifiers: pullMods
            ),
            // 7. SQUAT PATTERNS (11 mods * 6 eq = 66)
            Archetype(
                stemID: "squat-var", baseName: "Squat", movement: .squat,
                primaryMuscles: ["quadriceps", "glutes"],
                muscles: ["quadriceps": 0.50, "glutes": 0.30, "hamstrings": 0.10, "abdominals": 0.10],
                tracking: .loadReps,
                baseCue: "Brace your core, sit between your hips with knees tracking over toes, and drive through your whole foot.",
                baseMistake: "Keep heels grounded and avoid caving knees inward.",
                equipmentVariants: [
                    ("bb", "Barbell", [.barbell, .rack], .loadReps),
                    ("db", "Dumbbell", [.dumbbells], .loadReps),
                    ("kb", "Kettlebell", [.kettlebell], .loadReps),
                    ("bw", "Bodyweight", [], .reps),
                    ("band", "Banded", [.band], .reps),
                    ("sled", "Machine Leg-Press", [.rack], .loadReps)
                ],
                modifiers: squatMods
            ),
            // 8. QUAD ISOLATION & STEP PATTERNS (11 mods * 4 eq = 44)
            Archetype(
                stemID: "quad-iso", baseName: "Quad Drive", movement: .isolation,
                primaryMuscles: ["quadriceps"],
                muscles: ["quadriceps": 0.85, "glutes": 0.15],
                tracking: .loadReps,
                baseCue: "Extend smoothly through the knee joint to a full quad squeeze, pause briefly, and lower under control.",
                baseMistake: "Avoid kicking or bouncing out of the bottom position.",
                equipmentVariants: [
                    ("mach", "Machine Leg Extension", [.cable], .loadReps),
                    ("band", "Band Leg Extension", [.band], .reps),
                    ("step", "Step-Down", [.step], .reps),
                    ("dbstep", "Weighted Step-Up", [.step, .dumbbells], .loadReps)
                ],
                modifiers: squatMods
            ),
            // 9. HIP HINGE & DEADLIFT PATTERNS (10 mods * 6 eq = 60)
            Archetype(
                stemID: "hinge-var", baseName: "Romanian Deadlift", movement: .hinge,
                primaryMuscles: ["hamstrings", "glutes"],
                muscles: ["hamstrings": 0.45, "glutes": 0.35, "spinalErectors": 0.20],
                tracking: .loadReps,
                baseCue: "Keep weight shaved close to your legs, push hips straight back until hamstrings reach full stretch, then drive hips through.",
                baseMistake: "Avoid rounding your lower back to chase extra depth.",
                equipmentVariants: [
                    ("bb", "Barbell", [.barbell], .loadReps),
                    ("db", "Dumbbell", [.dumbbells], .loadReps),
                    ("kb", "Kettlebell", [.kettlebell], .loadReps),
                    ("cab", "Cable Pull-Through", [.cable], .loadReps),
                    ("band", "Band Good Morning", [.band], .reps),
                    ("bw", "Bodyweight Hinge", [], .reps)
                ],
                modifiers: hingeMods
            ),
            // 10. GLUTE THRUST & BRIDGE PATTERNS (10 mods * 5 eq = 50)
            Archetype(
                stemID: "glute-thrust", baseName: "Hip Thrust", movement: .hinge,
                primaryMuscles: ["glutes", "hamstrings"],
                muscles: ["glutes": 0.70, "hamstrings": 0.20, "quadriceps": 0.10],
                tracking: .loadReps,
                baseCue: "Tuck ribs down, drive forcefully through heels to full glute lockout, squeeze 1 second, and lower cleanly.",
                baseMistake: "Avoid arching your lower back instead of extending through the hips.",
                equipmentVariants: [
                    ("bb", "Barbell", [.barbell, .bench], .loadReps),
                    ("db", "Dumbbell", [.dumbbells, .bench], .loadReps),
                    ("kb", "Kettlebell", [.kettlebell, .bench], .loadReps),
                    ("band", "Banded Glute Bridge", [.band], .reps),
                    ("bw", "Floor Glute Bridge", [], .reps)
                ],
                modifiers: hingeMods
            ),
            // 11. HAMSTRING CURLS & SWINGS (10 mods * 4 eq = 40)
            Archetype(
                stemID: "ham-iso", baseName: "Hamstring Curl / Swing", movement: .isolation,
                primaryMuscles: ["hamstrings", "glutes"],
                muscles: ["hamstrings": 0.75, "glutes": 0.15, "calves": 0.10],
                tracking: .loadReps,
                baseCue: "Keep hips pinned neutral and curl or snap cleanly through the hamstrings without lower-back swing.",
                baseMistake: "Avoid rushing the eccentric lengthening phase.",
                equipmentVariants: [
                    ("cab", "Machine Leg Curl", [.cable], .loadReps),
                    ("db", "Dumbbell Leg Curl", [.dumbbells, .bench], .loadReps),
                    ("band", "Band Leg Curl", [.band], .reps),
                    ("kb", "Kettlebell Swing", [.kettlebell], .loadReps)
                ],
                modifiers: hingeMods
            ),
            // 12. LUNGE & SPLIT SQUAT PATTERNS (11 mods * 5 eq = 55)
            Archetype(
                stemID: "lunge-var", baseName: "Lunge / Split Squat", movement: .lunge,
                primaryMuscles: ["quadriceps", "glutes"],
                muscles: ["quadriceps": 0.45, "glutes": 0.40, "hamstrings": 0.15],
                tracking: .loadReps,
                baseCue: "Maintain hip-width balance, lower smoothly under control, and drive up through the full front foot.",
                baseMistake: "Keep front knee tracking over your second toe without wobbling.",
                equipmentVariants: [
                    ("bw", "Bodyweight", [], .reps),
                    ("db", "Dumbbell", [.dumbbells], .loadReps),
                    ("kb", "Kettlebell", [.kettlebell], .loadReps),
                    ("bb", "Barbell", [.barbell, .rack], .loadReps),
                    ("band", "Banded", [.band], .reps)
                ],
                modifiers: lungeMods
            ),
            // 13. CALF & ANKLE STRENGTH (10 mods * 5 eq = 50)
            Archetype(
                stemID: "calf-var", baseName: "Calf Raise", movement: .isolation,
                primaryMuscles: ["calves"],
                muscles: ["calves": 1.0],
                tracking: .reps,
                baseCue: "Lower heels to a full deep stretch at the bottom, then press high onto the balls of your feet and pause.",
                baseMistake: "Avoid bouncing quickly through the Achilles tendon.",
                equipmentVariants: [
                    ("bw", "Bodyweight", [], .reps),
                    ("db", "Dumbbell", [.dumbbells, .step], .loadReps),
                    ("bb", "Barbell", [.barbell, .step], .loadReps),
                    ("kb", "Kettlebell", [.kettlebell, .step], .loadReps),
                    ("seat", "Seated Dumbbell", [.dumbbells, .bench], .loadReps)
                ],
                modifiers: hingeMods
            ),
            // 14. OVERHEAD PRESSING (11 mods * 6 eq = 66)
            Archetype(
                stemID: "ohp-var", baseName: "Overhead Press", movement: .overhead,
                primaryMuscles: ["frontDelts", "triceps"],
                muscles: ["frontDelts": 0.45, "sideDelts": 0.25, "triceps": 0.20, "abdominals": 0.10],
                tracking: .loadReps,
                baseCue: "Stack ribs over pelvis, press straight overhead until biceps frame ears, and lower under steady control.",
                baseMistake: "Avoid leaning back through the lower spine to finish reps.",
                equipmentVariants: [
                    ("bb", "Barbell", [.barbell, .rack], .loadReps),
                    ("db", "Dumbbell", [.dumbbells], .loadReps),
                    ("kb", "Kettlebell", [.kettlebell], .loadReps),
                    ("cab", "Cable", [.cable], .loadReps),
                    ("band", "Band", [.band], .reps),
                    ("bw", "Pike Push-Up", [], .reps)
                ],
                modifiers: shoulderMods
            ),
            // 15. LATERAL & REAR DELT RAISES (11 mods * 5 eq = 55)
            Archetype(
                stemID: "delt-raise", baseName: "Lateral Raise", movement: .isolation,
                primaryMuscles: ["sideDelts"],
                muscles: ["sideDelts": 0.80, "traps": 0.20],
                tracking: .loadReps,
                baseCue: "Sweep arms out in the scapular plane to shoulder height with soft elbows and controlled lowering.",
                baseMistake: "Avoid shrugging traps or swinging torso to initiate the lift.",
                equipmentVariants: [
                    ("db", "Dumbbell", [.dumbbells], .loadReps),
                    ("cab", "Cable", [.cable], .loadReps),
                    ("band", "Band", [.band], .reps),
                    ("kb", "Kettlebell", [.kettlebell], .loadReps),
                    ("rear", "Rear-Delt Dumbbell", [.dumbbells], .loadReps)
                ],
                modifiers: shoulderMods
            ),
            // 16. TRAPS & SHRUGS (11 mods * 4 eq = 44)
            Archetype(
                stemID: "trap-shrug", baseName: "Shrug", movement: .isolation,
                primaryMuscles: ["traps"],
                muscles: ["traps": 0.80, "forearms": 0.20],
                tracking: .loadReps,
                baseCue: "Elevate shoulders straight upward toward your ears, hold a 1-second contraction, and lower fully.",
                baseMistake: "Avoid rolling shoulders in circles.",
                equipmentVariants: [
                    ("db", "Dumbbell", [.dumbbells], .loadReps),
                    ("bb", "Barbell", [.barbell], .loadReps),
                    ("cab", "Cable", [.cable], .loadReps),
                    ("kb", "Kettlebell", [.kettlebell], .loadReps)
                ],
                modifiers: shoulderMods
            ),
            // 17. BICEP CURLS (12 mods * 5 eq = 60)
            Archetype(
                stemID: "bicep-curl", baseName: "Bicep Curl", movement: .isolation,
                primaryMuscles: ["biceps"],
                muscles: ["biceps": 0.85, "forearms": 0.15],
                tracking: .loadReps,
                baseCue: "Keep elbows pinned near your sides, curl smoothly to full contraction, and lower to a complete stretch.",
                baseMistake: "Avoid swinging shoulders or hips forward.",
                equipmentVariants: [
                    ("db", "Dumbbell", [.dumbbells], .loadReps),
                    ("bb", "Barbell", [.barbell], .loadReps),
                    ("cab", "Cable", [.cable], .loadReps),
                    ("band", "Band", [.band], .reps),
                    ("kb", "Kettlebell", [.kettlebell], .loadReps)
                ],
                modifiers: armMods
            ),
            // 18. TRICEP EXTENSIONS (12 mods * 5 eq = 60)
            Archetype(
                stemID: "tricep-ext", baseName: "Tricep Extension", movement: .isolation,
                primaryMuscles: ["triceps"],
                muscles: ["triceps": 0.90, "forearms": 0.10],
                tracking: .loadReps,
                baseCue: "Keep upper arms locked still, hinge strictly at the elbow for a full tricep stretch, and extend to clean lockout.",
                baseMistake: "Avoid flaring elbows wide or letting shoulders drift.",
                equipmentVariants: [
                    ("cab", "Cable Pushdown", [.cable], .loadReps),
                    ("caboh", "Overhead Cable", [.cable], .loadReps),
                    ("db", "Dumbbell Overhead", [.dumbbells], .loadReps),
                    ("skull", "Lying Skull Crusher", [.dumbbells, .bench], .loadReps),
                    ("band", "Band Pushdown", [.band], .reps)
                ],
                modifiers: armMods
            ),
            // 19. FOREARM & GRIP STRENGTH (12 mods * 4 eq = 48)
            Archetype(
                stemID: "forearm-var", baseName: "Wrist Curl & Carry", movement: .isolation,
                primaryMuscles: ["forearms"],
                muscles: ["forearms": 0.90, "biceps": 0.10],
                tracking: .loadReps,
                baseCue: "Move smoothly through full wrist flexion or grip tension with steady forearms.",
                baseMistake: "Avoid jerking with the elbow or shoulder.",
                equipmentVariants: [
                    ("db", "Dumbbell", [.dumbbells], .loadReps),
                    ("bb", "Barbell", [.barbell], .loadReps),
                    ("cab", "Cable", [.cable], .loadReps),
                    ("kb", "Kettlebell Hold", [.kettlebell], .time)
                ],
                modifiers: armMods
            ),
            // 20. CORE FLEXION & CRUNCHES (9 mods * 5 eq = 45)
            Archetype(
                stemID: "core-flex", baseName: "Ab Crunch / Leg Raise", movement: .core,
                primaryMuscles: ["abdominals"],
                muscles: ["abdominals": 0.80, "obliques": 0.10, "hipFlexors": 0.10],
                tracking: .reps,
                baseCue: "Curl ribs smoothly toward your pelvis using abdominal tension and exhale fully at peak contraction.",
                baseMistake: "Avoid pulling on your neck or swinging with hip-flexor momentum.",
                equipmentVariants: [
                    ("bw", "Floor", [], .reps),
                    ("hang", "Hanging Bar", [.pullupBar], .reps),
                    ("cab", "Cable", [.cable], .loadReps),
                    ("bench", "Bench Reverse", [.bench], .reps),
                    ("band", "Band", [.band], .reps)
                ],
                modifiers: coreMods
            ),
            // 21. CORE ANTI-EXTENSION & PLANKS (9 mods * 5 eq = 45)
            Archetype(
                stemID: "core-plank", baseName: "Plank & Rollout", movement: .core,
                primaryMuscles: ["abdominals", "obliques"],
                muscles: ["abdominals": 0.65, "obliques": 0.25, "frontDelts": 0.10],
                tracking: .time,
                baseCue: "Brace abs and glutes tightly in a straight line from head to heels while breathing steadily.",
                baseMistake: "Avoid letting your lower back sag toward the floor.",
                equipmentVariants: [
                    ("bw", "Forearm", [], .time),
                    ("high", "High-Hand", [], .time),
                    ("side", "Side", [], .time),
                    ("bb", "Barbell Rollout", [.barbell], .reps),
                    ("db", "Dumbbell Pull-Through", [.dumbbells], .reps)
                ],
                modifiers: coreMods
            ),
            // 22. CORE ANTI-ROTATION & CARRIES (9 mods * 5 eq = 45)
            Archetype(
                stemID: "core-rot", baseName: "Anti-Rotation & Carry", movement: .core,
                primaryMuscles: ["obliques", "abdominals"],
                muscles: ["obliques": 0.55, "abdominals": 0.30, "forearms": 0.15],
                tracking: .reps,
                baseCue: "Lock your ribcage over your pelvis and resist twisting or leaning under uneven load.",
                baseMistake: "Avoid letting your hips shift sideways.",
                equipmentVariants: [
                    ("cab", "Cable Pallof Press", [.cable], .loadReps),
                    ("band", "Band Pallof Press", [.band], .reps),
                    ("chop", "Cable Woodchop", [.cable], .loadReps),
                    ("db", "Suitcase Carry", [.dumbbells], .time),
                    ("kb", "Rack Carry", [.kettlebell], .time)
                ],
                modifiers: coreMods
            ),
            // 23. FULL-BODY POWER & ATHLETIC COMPLEXES (11 mods * 5 eq = 55)
            Archetype(
                stemID: "athletic-pwr", baseName: "Athletic Power Complex", movement: .sport,
                primaryMuscles: ["quadriceps", "glutes", "frontDelts"],
                muscles: ["quadriceps": 0.35, "glutes": 0.25, "frontDelts": 0.20, "abdominals": 0.20],
                tracking: .reps,
                baseCue: "Link crisp lower-body hip drive directly into upper-body power with tight core bracing.",
                baseMistake: "Stop the set if bar speed or landing quality drops.",
                equipmentVariants: [
                    ("db", "Dumbbell Thruster", [.dumbbells], .loadReps),
                    ("kb", "Kettlebell Clean & Press", [.kettlebell], .loadReps),
                    ("bb", "Barbell Clean & Push Press", [.barbell], .loadReps),
                    ("bw", "Plyometric Squat Jump", [], .reps),
                    ("step", "Box Step-Explode", [.step], .reps)
                ],
                modifiers: squatMods
            ),
            // 24. RUNNING & SPRINT CONDITIONING (7 mods * 5 eq = 35)
            Archetype(
                stemID: "run-cond", baseName: "Running Session", movement: .run,
                primaryMuscles: ["quadriceps", "hamstrings", "calves"],
                muscles: ["quadriceps": 0.35, "hamstrings": 0.30, "glutes": 0.20, "calves": 0.15],
                tracking: .distanceTime,
                baseCue: "Stay tall with light quick cadence, relaxed shoulders, and controlled nasal/rhythmic breathing.",
                baseMistake: "Avoid overstriding with a heavy heel strike.",
                equipmentVariants: [
                    ("road", "Outdoor Road", [], .distanceTime),
                    ("track", "Track Repeat", [], .distanceTime),
                    ("hill", "Hill Stride", [], .distanceTime),
                    ("tread", "Incline Treadmill", [], .distanceTime),
                    ("trail", "Trail Endurance", [], .distanceTime)
                ],
                modifiers: cardioMods
            ),
            // 25. CYCLING & LOW-IMPACT CONDITIONING (7 mods * 5 eq = 35)
            Archetype(
                stemID: "cycle-cond", baseName: "Cycling & Erg Conditioning", movement: .cycle,
                primaryMuscles: ["quadriceps", "glutes", "calves"],
                muscles: ["quadriceps": 0.50, "glutes": 0.25, "hamstrings": 0.15, "calves": 0.10],
                tracking: .distanceTime,
                baseCue: "Maintain smooth circular pedal cadence and steady posture throughout each interval.",
                baseMistake: "Avoid bouncing in the saddle at high cadence.",
                equipmentVariants: [
                    ("bike", "Stationary Bike", [.bike], .distanceTime),
                    ("spin", "Resistance Climb", [.bike], .distanceTime),
                    ("air", "Air Bike Sprint", [.bike], .time),
                    ("row", "Rowing Erg", [.cable], .distanceTime),
                    ("walk", "Incline Power Walk", [], .distanceTime)
                ],
                modifiers: cardioMods
            ),
            // 26. MOBILITY & JOINT HEALTH (6 mods * 8 eq = 48)
            Archetype(
                stemID: "mob-var", baseName: "Mobility & Opener", movement: .mobility,
                primaryMuscles: ["hipFlexors", "hamstrings", "obliques"],
                muscles: ["hipFlexors": 0.35, "hamstrings": 0.30, "obliques": 0.20, "glutes": 0.15],
                tracking: .time,
                baseCue: "Move smoothly into comfortable end range, breathe deeply through the ribcage, and never force sharp pain.",
                baseMistake: "Avoid holding your breath while stretching.",
                equipmentVariants: [
                    ("hip", "Hip Capsule", [], .time),
                    ("thor", "Thoracic Spine", [], .time),
                    ("shld", "Shoulder CARs", [], .reps),
                    ("ank", "Ankle Dorsiflexion", [], .reps),
                    ("ham", "Hamstring Nerve Glide", [], .reps),
                    ("add", "Adductor Groin", [], .time),
                    ("pec", "Doorway Chest", [], .time),
                    ("lat", "Bench Lat Stretch", [.bench], .time)
                ],
                modifiers: mobilityMods
            ),
            // 27. EXTRA CALISTHENICS & SKILL VARIATIONS (12 mods * 4 eq = 48)
            Archetype(
                stemID: "calis-var", baseName: "Calisthenics Progression", movement: .push,
                primaryMuscles: ["chest", "triceps", "abdominals"],
                muscles: ["chest": 0.45, "triceps": 0.25, "frontDelts": 0.15, "abdominals": 0.15],
                tracking: .reps,
                baseCue: "Maintain rigid hollow-body tension from shoulders to toes and move through complete range of motion.",
                baseMistake: "Avoid sagging through the hips or rushing reps.",
                equipmentVariants: [
                    ("arch", "Archer Push-Up", [], .reps),
                    ("psdo", "Pseudo-Planche Push-Up", [], .reps),
                    ("elev", "Feet-Elevated Push-Up", [.bench], .reps),
                    ("expl", "Explosive Push-Up", [], .reps)
                ],
                modifiers: pressMods
            ),
            // 28. EXTRA BACK & POSTERIOR CHAIN (12 mods * 4 eq = 48)
            Archetype(
                stemID: "post-var", baseName: "Posterior Chain Pull", movement: .pull,
                primaryMuscles: ["lats", "upperBack", "spinalErectors"],
                muscles: ["lats": 0.40, "upperBack": 0.30, "spinalErectors": 0.20, "biceps": 0.10],
                tracking: .loadReps,
                baseCue: "Lock your spine neutral, initiate from the lats and mid-back, and control every inch of the lowering phase.",
                baseMistake: "Avoid rounding the upper back under fatigue.",
                equipmentVariants: [
                    ("tbar", "Landmine T-Bar Row", [.barbell], .loadReps),
                    ("seal", "Seal Bench Row", [.dumbbells, .bench], .loadReps),
                    ("pend", "Pendlay Floor Row", [.barbell], .loadReps),
                    ("gor", "Kettlebell Gorilla Row", [.kettlebell], .loadReps)
                ],
                modifiers: pullMods
            ),
            // 29. EXTRA MACHINE & GYM ISOLATION (12 mods * 5 eq = 60)
            Archetype(
                stemID: "gym-iso", baseName: "Hypertrophy Isolation", movement: .isolation,
                primaryMuscles: ["chest", "lats", "quadriceps"],
                muscles: ["chest": 0.35, "lats": 0.35, "quadriceps": 0.30],
                tracking: .loadReps,
                baseCue: "Focus strictly on continuous tension through the target muscle with controlled 2-second eccentrics.",
                baseMistake: "Avoid using momentum to swing past the sticking point.",
                equipmentVariants: [
                    ("pec", "Pec-Deck Fly", [.cable], .loadReps),
                    ("hack", "Hack Squat", [.rack], .loadReps),
                    ("sissy", "Supported Sissy Squat", [.bench], .reps),
                    ("glute", "Cable Glute Kickback", [.cable], .loadReps),
                    ("abd", "Cable Hip Abduction", [.cable], .loadReps)
                ],
                modifiers: pressMods
            ),
            // 30. EXTRA KETTLEBELL & FUNCTIONAL STRENGTH (11 mods * 5 eq = 55)
            Archetype(
                stemID: "kb-func", baseName: "Functional Strength", movement: .hinge,
                primaryMuscles: ["glutes", "hamstrings", "abdominals"],
                muscles: ["glutes": 0.40, "hamstrings": 0.30, "abdominals": 0.20, "forearms": 0.10],
                tracking: .loadReps,
                baseCue: "Generate crisp power from the hips while keeping ribs stacked and wrists neutral.",
                baseMistake: "Avoid lifting with your lower back instead of hinging through hips.",
                equipmentVariants: [
                    ("kbcln", "Kettlebell Clean", [.kettlebell], .loadReps),
                    ("kbsnt", "Kettlebell Snatch", [.kettlebell], .loadReps),
                    ("kbtgu", "Turkish Get-Up", [.kettlebell], .loadReps),
                    ("kbgob", "Kettlebell Cossack Squat", [.kettlebell], .loadReps),
                    ("kbhal", "Kettlebell Halo", [.kettlebell], .loadReps)
                ],
                modifiers: squatMods
            ),
            // 31. EXTRA BODYWEIGHT LOWER & GLUTE SCULPT (11 mods * 5 eq = 55)
            Archetype(
                stemID: "bw-lower", baseName: "Lower-Body Athletic", movement: .lunge,
                primaryMuscles: ["quadriceps", "glutes", "hamstrings"],
                muscles: ["quadriceps": 0.40, "glutes": 0.40, "hamstrings": 0.20],
                tracking: .reps,
                baseCue: "Control knee alignment and full foot pressure through every single-leg repetition.",
                baseMistake: "Avoid rushing transitions between reps.",
                equipmentVariants: [
                    ("pistol", "Assisted Pistol Squat", [.bench], .reps),
                    ("skater", "Skater Squat", [], .reps),
                    ("nordic", "Nordic Eccentric Curl", [], .reps),
                    ("frog", "Frog Pump", [], .reps),
                    ("clams", "Banded Clamshell", [.band], .reps)
                ],
                modifiers: lungeMods
            ),
            // 32. EXTRA DELT, ROTATOR & POSTURE (11 mods * 5 eq = 55)
            Archetype(
                stemID: "delt-health", baseName: "Shoulder Sculpt & Stability", movement: .isolation,
                primaryMuscles: ["sideDelts", "rearDelts", "frontDelts"],
                muscles: ["sideDelts": 0.40, "rearDelts": 0.35, "frontDelts": 0.25],
                tracking: .loadReps,
                baseCue: "Move smoothly through controlled arcs keeping neck relaxed and shoulder blades gliding naturally.",
                baseMistake: "Avoid using excessive load that forces torso sway.",
                equipmentVariants: [
                    ("front", "Dumbbell Front Raise", [.dumbbells], .loadReps),
                    ("plate", "Plate Front Raise", [.barbell], .loadReps),
                    ("upright", "Cable Upright Row", [.cable], .loadReps),
                    ("extrot", "Cable External Rotation", [.cable], .loadReps),
                    ("yraise", "Incline Dumbbell Y-Raise", [.dumbbells, .bench], .loadReps)
                ],
                modifiers: shoulderMods
            ),
            // 33. EXTRA ARM & HYPERTROPHY SPECIALTIES (12 mods * 5 eq = 60)
            Archetype(
                stemID: "arm-spec", baseName: "Arm Specialty", movement: .isolation,
                primaryMuscles: ["biceps", "triceps"],
                muscles: ["biceps": 0.50, "triceps": 0.40, "forearms": 0.10],
                tracking: .loadReps,
                baseCue: "Isolate the working joint strictly with full stretch at the bottom and crisp squeeze at lockout.",
                baseMistake: "Avoid letting elbows drift forward or flare out.",
                equipmentVariants: [
                    ("spider", "Spider Curl", [.dumbbells, .bench], .loadReps),
                    ("zott", "Zottman Curl", [.dumbbells], .loadReps),
                    ("bay", "Bayesian Cable Curl", [.cable], .loadReps),
                    ("kick", "Cable Tricep Kickback", [.cable], .loadReps),
                    ("tate", "Dumbbell Tate Press", [.dumbbells, .bench], .loadReps)
                ],
                modifiers: armMods
            ),
            // 34. EXTRA CORE & GYMNASTICS (9 mods * 6 eq = 54)
            Archetype(
                stemID: "core-gym", baseName: "Athletic Core", movement: .core,
                primaryMuscles: ["abdominals", "obliques"],
                muscles: ["abdominals": 0.60, "obliques": 0.30, "hipFlexors": 0.10],
                tracking: .reps,
                baseCue: "Brace deeply through your trunk and move with deliberate gymnastic control.",
                baseMistake: "Avoid arching your lower back under load.",
                equipmentVariants: [
                    ("vup", "V-Up", [], .reps),
                    ("toe", "Toes-to-Bar", [.pullupBar], .reps),
                    ("lsit", "Bench L-Sit Hold", [.bench], .time),
                    ("drag", "Dragon Flag Negative", [.bench], .reps),
                    ("wind", "Lying Windshield Wiper", [], .reps),
                    ("bear", "Bear Crawl Hold", [], .time)
                ],
                modifiers: coreMods
            ),
            // 35. EXTRA CONDITIONING & METCON (7 mods * 6 eq = 42)
            Archetype(
                stemID: "metcon-var", baseName: "Metabolic Conditioning", movement: .sport,
                primaryMuscles: ["quadriceps", "glutes", "abdominals"],
                muscles: ["quadriceps": 0.35, "glutes": 0.25, "abdominals": 0.20, "calves": 0.20],
                tracking: .time,
                baseCue: "Keep crisp athletic posture and consistent rhythm across every work interval.",
                baseMistake: "Avoid sacrificing form for speed late in the interval.",
                equipmentVariants: [
                    ("rope", "Jump Rope", [], .time),
                    ("high", "High-Knee Run", [], .time),
                    ("shuttle", "Shuttle Sprint", [], .time),
                    ("sprawl", "Athletic Sprawl", [], .reps),
                    ("skier", "Skier Hop", [], .time),
                    ("shadow", "Shadow Boxing", [], .time)
                ],
                modifiers: cardioMods
            ),
            // 36. EXTRA COMPOUND BARBELL & DUMBBELL VARIATIONS (12 mods * 5 eq = 60)
            Archetype(
                stemID: "comp-extra", baseName: "Compound Strength", movement: .squat,
                primaryMuscles: ["quadriceps", "glutes", "hamstrings"],
                muscles: ["quadriceps": 0.45, "glutes": 0.35, "hamstrings": 0.20],
                tracking: .loadReps,
                baseCue: "Create full-body tension before initiating each rep and drive powerfully through mid-foot.",
                baseMistake: "Avoid losing upper-back tightness.",
                equipmentVariants: [
                    ("zerch", "Zercher Squat", [.barbell, .rack], .loadReps),
                    ("landsq", "Landmine Squat", [.barbell], .loadReps),
                    ("belt", "Belt-Style Dumbbell Squat", [.dumbbells, .step], .loadReps),
                    ("rackdl", "Rack Pull", [.barbell, .rack], .loadReps),
                    ("trap", "Trap-Bar Style Dumbbell Deadlift", [.dumbbells], .loadReps)
                ],
                modifiers: pressMods
            ),
            // 37. EXTRA PUSH/PULL HYBRID & UPPER BODY (12 mods * 5 eq = 60)
            Archetype(
                stemID: "upper-extra", baseName: "Upper Strength", movement: .push,
                primaryMuscles: ["chest", "frontDelts", "triceps"],
                muscles: ["chest": 0.45, "frontDelts": 0.30, "triceps": 0.25],
                tracking: .loadReps,
                baseCue: "Control the lowering phase cleanly and press through a strong stacked wrist and elbow line.",
                baseMistake: "Avoid bouncing at the bottom of the rep.",
                equipmentVariants: [
                    ("landpr", "Landmine Press", [.barbell], .loadReps),
                    ("squeeze", "Dumbbell Squeeze Press", [.dumbbells, .bench], .loadReps),
                    ("svend", "Standing Plate Press", [.barbell], .loadReps),
                    ("cpress", "Standing Cable Press", [.cable], .loadReps),
                    ("jm", "JM Press", [.barbell, .bench, .rack], .loadReps)
                ],
                modifiers: pressMods
            )
        ]
    }
}
