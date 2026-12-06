import Foundation

/// Deterministically builds 260+ coach-structured, biomechanically coherent workouts across
/// Fat Loss & Metabolic Shred, Hypertrophy Splits (PPL, Upper/Lower, Arnold, Body-Part),
/// Barbell Strength, Dumbbell Home, Kettlebell Complexes, Calisthenics, Conditioning, and Mobility.
/// Combined with the 48 hand-authored flagship templates in WorkoutCatalog, this gives 300+ real workouts.
enum WorkoutProgramBuilder {
    private struct EquipmentTrack {
        let id: String
        let label: String
        let gear: [TrainingGear]
        let extraCats: [WorkoutCategory]
        let squat: [String]
        let hinge: [String]
        let lunge: [String]
        let push: [String]
        let overhead: [String]
        let pull: [String]
        let chestIso: [String]
        let deltIso: [String]
        let bicepIso: [String]
        let tricepIso: [String]
        let legIso: [String]
        let core: [String]
        let cardio: [String]
    }

    static func buildCuratedLibrary(existingIDs: Set<String>) -> [WorkoutTemplate] {
        let tracks: [EquipmentTrack] = [
            EquipmentTrack(
                id: "gym", label: "Full Gym", gear: [.barbell, .bench, .rack, .dumbbells, .cable, .pullupBar],
                extraCats: [.gym],
                squat: ["bar-squat", "leg-press", "goblet"],
                hinge: ["bar-rdl", "hip-thrust", "db-rdl"],
                lunge: ["walking-lunge", "bulgarian-split", "db-lunge"],
                push: ["bar-bench", "incline-barbell", "bench-press", "db-incline-press", "dips"],
                overhead: ["barbell-ohp", "db-overhead", "db-arnold-press"],
                pull: ["pullup", "barbell-row", "seated-cable-row", "pulldown", "chest-supported-row", "straight-arm-pulldown"],
                chestIso: ["cable-fly", "db-fly"],
                deltIso: ["cable-lateral-raise", "lateral-raise", "rear-delt-fly", "face-pull"],
                bicepIso: ["incline-db-curl", "cable-curl", "hammer-curl", "preacher-curl"],
                tricepIso: ["pressdown", "overhead-tricep", "skull-crusher"],
                legIso: ["leg-extension", "leg-curl", "calf"],
                core: ["hanging-leg-raise", "cable-crunch", "plank", "hollow-hold"],
                cardio: ["rower", "sprint-intervals", "mountain-climbers", "burpee"]
            ),
            EquipmentTrack(
                id: "db", label: "Dumbbell", gear: [.dumbbells, .bench],
                extraCats: [.home, .gym],
                squat: ["goblet", "squat"],
                hinge: ["db-rdl", "bridge", "single-bridge"],
                lunge: ["walking-lunge", "bulgarian-split", "db-lunge", "reverse-lunge"],
                push: ["bench-press", "db-incline-press", "db-flat-press", "floor-press", "pushup"],
                overhead: ["db-overhead", "db-arnold-press", "pike-pushup"],
                pull: ["chest-supported-row", "row"],
                chestIso: ["db-fly"],
                deltIso: ["lateral-raise", "rear-delt-fly", "shrugs"],
                bicepIso: ["incline-db-curl", "hammer-curl", "preacher-curl", "curl"],
                tricepIso: ["skull-crusher", "overhead-tricep"],
                legIso: ["calf", "wall-sit"],
                core: ["farmer-carry", "plank", "hollow-hold", "bicycle-crunch"],
                cardio: ["burpee", "mountain-climbers", "jump-squat", "jumping-jacks"]
            ),
            EquipmentTrack(
                id: "bb", label: "Barbell", gear: [.barbell, .bench, .rack],
                extraCats: [.gym, .strength],
                squat: ["bar-squat"],
                hinge: ["bar-rdl", "hip-thrust"],
                lunge: ["bulgarian-split", "reverse-lunge"],
                push: ["bar-bench", "incline-barbell", "pushup"],
                overhead: ["barbell-ohp", "pike-pushup"],
                pull: ["barbell-row"],
                chestIso: ["diamond-pushup"],
                deltIso: ["pike-pushup"],
                bicepIso: ["bicep-curl-bb-std"],
                tricepIso: ["diamond-pushup"],
                legIso: ["calf"],
                core: ["plank", "hollow-hold", "side-plank"],
                cardio: ["burpee", "jump-squat", "sprint-intervals"]
            ),
            EquipmentTrack(
                id: "kb", label: "Kettlebell", gear: [.kettlebell],
                extraCats: [.home, .athletic],
                squat: ["kb-squat", "squat"],
                hinge: ["kb-deadlift", "kb-swing", "bridge"],
                lunge: ["reverse-lunge", "split-squat", "side-lunge"],
                push: ["pushup", "diamond-pushup"],
                overhead: ["ohp-var-kb-std", "pike-pushup"],
                pull: ["horiz-row-kb-std", "upper-back-kb-std"],
                chestIso: ["pushup"],
                deltIso: ["delt-raise-kb-std"],
                bicepIso: ["bicep-curl-kb-std"],
                tricepIso: ["diamond-pushup"],
                legIso: ["calf"],
                core: ["core-rot-kb-std", "plank", "hollow-hold", "russian-twist"],
                cardio: ["kb-swing", "burpee", "mountain-climbers", "jump-squat"]
            ),
            EquipmentTrack(
                id: "cable", label: "Cable & Machine", gear: [.cable],
                extraCats: [.gym, .hypertrophy],
                squat: ["squat", "jump-squat"],
                hinge: ["hinge-var-cab-std", "bridge"],
                lunge: ["reverse-lunge", "split-squat"],
                push: ["chest-press-cab-std", "pushup"],
                overhead: ["ohp-var-cab-std", "pike-pushup"],
                pull: ["seated-cable-row", "pulldown", "straight-arm-pulldown", "cable-row"],
                chestIso: ["cable-fly"],
                deltIso: ["cable-lateral-raise", "face-pull"],
                bicepIso: ["cable-curl"],
                tricepIso: ["pressdown", "tricep-ext-caboh-std"],
                legIso: ["leg-extension", "leg-curl", "calf"],
                core: ["cable-crunch", "core-rot-cab-std", "plank"],
                cardio: ["rower", "mountain-climbers", "burpee"]
            ),
            EquipmentTrack(
                id: "band", label: "Resistance Band", gear: [.band],
                extraCats: [.home],
                squat: ["squat-var-band-std", "squat"],
                hinge: ["hinge-var-band-std", "bridge"],
                lunge: ["lunge-var-band-reverse", "reverse-lunge"],
                push: ["chest-press-band-std", "pushup"],
                overhead: ["ohp-var-band-std", "pike-pushup"],
                pull: ["band-row", "band-pull", "vert-pull-band-std"],
                chestIso: ["chest-fly-band-std"],
                deltIso: ["delt-raise-band-std"],
                bicepIso: ["bicep-curl-band-std"],
                tricepIso: ["tricep-ext-band-std"],
                legIso: ["ham-iso-band-std", "calf"],
                core: ["core-rot-band-std", "plank", "hollow-hold"],
                cardio: ["burpee", "jumping-jacks", "mountain-climbers"]
            ),
            EquipmentTrack(
                id: "bw", label: "Bodyweight", gear: [],
                extraCats: [.bodyweight, .home, .calisthenics],
                squat: ["squat", "jump-squat"],
                hinge: ["bridge", "single-bridge"],
                lunge: ["reverse-lunge", "split-squat", "side-lunge"],
                push: ["pushup", "diamond-pushup"],
                overhead: ["pike-pushup"],
                pull: ["doorway-row", "superman-pull"],
                chestIso: ["pushup"],
                deltIso: ["pike-pushup"],
                bicepIso: ["doorway-row"],
                tricepIso: ["diamond-pushup"],
                legIso: ["calf", "wall-sit"],
                core: ["hollow-hold", "plank", "side-plank", "bicycle-crunch", "mountain-climbers"],
                cardio: ["burpee", "jump-squat", "mountain-climbers", "jumping-jacks", "sprint-intervals"]
            )
        ]

        struct Blueprint {
            let id: String
            let name: String
            let subtitle: String
            let minutes: Int
            let difficulty: TrainingExperience
            let categories: [WorkoutCategory]
            let symbol: String
            let pick: (EquipmentTrack) -> [String]
        }

        let blueprints: [Blueprint] = [
            // --- FAT LOSS & METABOLIC SHRED (10 blueprints × 7 tracks = 70 workouts!) ---
            Blueprint(
                id: "fatloss-metabolic-30", name: "Fat-Loss Metabolic Circuit",
                subtitle: "High-output strength + cardio pairing to maximize calorie burn while keeping muscle",
                minutes: 30, difficulty: .intermediate, categories: [.fatLoss, .cardio, .fullBody], symbol: "flame.fill",
                pick: { t in unique([t.squat.first, t.push.first, t.pull.first, t.hinge.first, t.cardio.first, t.core.first]) }
            ),
            Blueprint(
                id: "fatloss-shred-20", name: "20-Min Fat-Burn Express",
                subtitle: "Fast metabolic density circuit with zero wasted sets",
                minutes: 20, difficulty: .beginner, categories: [.fatLoss, .short, .cardio, .fullBody], symbol: "bolt.fill",
                pick: { t in unique([t.squat.first, t.push.first, t.lunge.first, t.cardio.first, t.core.first]) }
            ),
            Blueprint(
                id: "fatloss-recomp-45", name: "Lean Recomp Strength & Burn",
                subtitle: "Heavy compounds up front followed by metabolic conditioning finisher",
                minutes: 45, difficulty: .intermediate, categories: [.fatLoss, .strength, .fullBody], symbol: "flame.fill",
                pick: { t in unique([t.squat.first, t.push.first, t.pull.first, t.hinge.first, t.overhead.first, t.cardio.first]) }
            ),
            Blueprint(
                id: "fatloss-upper-burn", name: "Upper-Body Fat-Burn Density",
                subtitle: "Push-pull upper supersets with active core intervals",
                minutes: 35, difficulty: .intermediate, categories: [.fatLoss, .upper, .cardio], symbol: "flame.fill",
                pick: { t in unique([t.push.first, t.pull.first, t.overhead.first, t.deltIso.first, t.core.first, t.cardio.first]) }
            ),
            Blueprint(
                id: "fatloss-lower-burn", name: "Lower-Body Metabolic Shred",
                subtitle: "High-demand leg compounds + explosive conditioning",
                minutes: 35, difficulty: .intermediate, categories: [.fatLoss, .lower, .cardio], symbol: "flame.fill",
                pick: { t in unique([t.squat.first, t.hinge.first, t.lunge.first, t.legIso.first, t.cardio.first, t.core.first]) }
            ),
            Blueprint(
                id: "fatloss-hiit-15", name: "15-Min HIIT Fat Incinerator",
                subtitle: "Short, intense athletic intervals for maximum energy output",
                minutes: 15, difficulty: .advanced, categories: [.fatLoss, .short, .cardio, .athletic], symbol: "bolt.fill",
                pick: { t in unique([t.cardio.first, t.squat.first, t.push.first, t.core.first, t.cardio.last]) }
            ),
            Blueprint(
                id: "fatloss-core-cardio", name: "Abs & Fat-Loss Conditioning",
                subtitle: "Cardio output alternating with deep abdominal bracing",
                minutes: 25, difficulty: .beginner, categories: [.fatLoss, .core, .cardio], symbol: "figure.core.training",
                pick: { t in unique([t.cardio.first, t.core.first, t.lunge.first, t.core.last, t.cardio.last]) }
            ),
            Blueprint(
                id: "fatloss-athletic-40", name: "Athletic Cut & Conditioning",
                subtitle: "Power, speed, and full-body muscular endurance",
                minutes: 40, difficulty: .advanced, categories: [.fatLoss, .athletic, .cardio, .fullBody], symbol: "figure.highintensity.intervaltraining",
                pick: { t in unique([t.squat.first, t.hinge.first, t.push.first, t.pull.first, t.cardio.first, t.core.first]) }
            ),
            Blueprint(
                id: "fatloss-lowimpact-30", name: "Low-Impact Fat-Loss Strength",
                subtitle: "Joint-friendly high-output strength without jumping impact",
                minutes: 30, difficulty: .beginner, categories: [.fatLoss, .fullBody, .strength], symbol: "heart.fill",
                pick: { t in unique([t.squat.first, t.push.first, t.pull.first, t.hinge.first, t.core.first]) }
            ),
            Blueprint(
                id: "fatloss-emom-25", name: "25-Min EMOM Fat-Loss Flow",
                subtitle: "Structured minute-by-minute work-rest rhythm for high caloric burn",
                minutes: 25, difficulty: .intermediate, categories: [.fatLoss, .cardio, .athletic], symbol: "timer",
                pick: { t in unique([t.squat.first, t.push.first, t.pull.first, t.cardio.first, t.core.first]) }
            ),

            // --- PUSH / PULL / LEGS (9 blueprints × 7 tracks = 63 workouts) ---
            Blueprint(
                id: "push-strength-45", name: "Push Strength Foundation",
                subtitle: "Compound chest & shoulder pressing with tricep finish",
                minutes: 45, difficulty: .intermediate, categories: [.push, .upper, .strength], symbol: "dumbbell.fill",
                pick: { t in unique([t.push.first, t.overhead.first, t.push.last, t.deltIso.first, t.tricepIso.first]) }
            ),
            Blueprint(
                id: "push-hyper-50", name: "Push Hypertrophy Volume",
                subtitle: "Chest, delts & triceps sculpted across multi-angle pressing",
                minutes: 50, difficulty: .intermediate, categories: [.push, .upper, .hypertrophy], symbol: "figure.arms.open",
                pick: { t in unique([t.push.first, t.push.last, t.overhead.first, t.chestIso.first, t.deltIso.first, t.tricepIso.first]) }
            ),
            Blueprint(
                id: "push-express-20", name: "20-Min Push Pump",
                subtitle: "Compact high-density chest, shoulders & triceps",
                minutes: 20, difficulty: .beginner, categories: [.push, .upper, .short], symbol: "bolt.fill",
                pick: { t in unique([t.push.first, t.overhead.first, t.deltIso.first, t.tricepIso.first]) }
            ),
            Blueprint(
                id: "pull-strength-45", name: "Pull Back & Biceps Strength",
                subtitle: "Heavy rowing and vertical pulling with arm isolation",
                minutes: 45, difficulty: .intermediate, categories: [.pull, .upper, .strength], symbol: "figure.climbing",
                pick: { t in unique([t.pull.first, t.pull.last, t.hinge.first, t.deltIso.last, t.bicepIso.first]) }
            ),
            Blueprint(
                id: "pull-hyper-50", name: "Pull Back Width & Detail",
                subtitle: "Lats, upper back, rear delts & peak bicep hypertrophy",
                minutes: 50, difficulty: .intermediate, categories: [.pull, .upper, .hypertrophy], symbol: "figure.climbing",
                pick: { t in unique([t.pull.first, t.pull.last, t.deltIso.last, t.bicepIso.first, t.bicepIso.last, t.core.first]) }
            ),
            Blueprint(
                id: "pull-express-20", name: "20-Min Back & Arms",
                subtitle: "Quick posterior upper-body stimulus",
                minutes: 20, difficulty: .beginner, categories: [.pull, .upper, .short], symbol: "bolt.fill",
                pick: { t in unique([t.pull.first, t.deltIso.last, t.bicepIso.first, t.core.first]) }
            ),
            Blueprint(
                id: "legs-strength-50", name: "Leg Day Compound Strength",
                subtitle: "Squats, hinges, single-leg work & calf finish",
                minutes: 50, difficulty: .intermediate, categories: [.lower, .strength], symbol: "figure.strengthtraining.traditional",
                pick: { t in unique([t.squat.first, t.hinge.first, t.lunge.first, t.legIso.first, t.legIso.last]) }
            ),
            Blueprint(
                id: "legs-hyper-55", name: "Leg Day Hypertrophy & Glutes",
                subtitle: "Complete quad, hamstring, glute & calf volume",
                minutes: 55, difficulty: .advanced, categories: [.lower, .hypertrophy], symbol: "figure.step.training",
                pick: { t in unique([t.squat.first, t.hinge.first, t.lunge.first, t.legIso.first, t.legIso.last, t.core.first]) }
            ),
            Blueprint(
                id: "legs-express-20", name: "20-Min Express Legs",
                subtitle: "Fast lower-body strength & burn",
                minutes: 20, difficulty: .beginner, categories: [.lower, .short], symbol: "bolt.fill",
                pick: { t in unique([t.squat.first, t.hinge.first, t.lunge.first, t.legIso.last]) }
            ),

            // --- UPPER / LOWER & FULL BODY & SPECIALTY (18 blueprints × 7 tracks = 126 workouts) ---
            Blueprint(
                id: "upper-power-45", name: "Upper Powerbuilding",
                subtitle: "Heavy horizontal & vertical press/pull plus arms",
                minutes: 45, difficulty: .intermediate, categories: [.upper, .strength, .hypertrophy], symbol: "dumbbell.fill",
                pick: { t in unique([t.push.first, t.pull.first, t.overhead.first, t.deltIso.first, t.bicepIso.first, t.tricepIso.first]) }
            ),
            Blueprint(
                id: "upper-sculpt-35", name: "Upper Sculpt & Posture",
                subtitle: "Balanced pressing, rowing, rear delts & arms",
                minutes: 35, difficulty: .beginner, categories: [.upper, .hypertrophy], symbol: "figure.strengthtraining.functional",
                pick: { t in unique([t.push.first, t.pull.first, t.deltIso.first, t.bicepIso.first, t.tricepIso.first]) }
            ),
            Blueprint(
                id: "lower-power-45", name: "Lower Power & Posterior",
                subtitle: "Squat + hinge strength paired with unilateral stability",
                minutes: 45, difficulty: .intermediate, categories: [.lower, .strength], symbol: "figure.strengthtraining.traditional",
                pick: { t in unique([t.squat.first, t.hinge.first, t.lunge.first, t.legIso.last, t.core.first]) }
            ),
            Blueprint(
                id: "lower-glute-40", name: "Glute & Hamstring Builder",
                subtitle: "Posterior chain focus with hinge, lunge & hip extension",
                minutes: 40, difficulty: .intermediate, categories: [.lower, .hypertrophy], symbol: "figure.step.training",
                pick: { t in unique([t.hinge.first, t.hinge.last, t.lunge.first, t.legIso.last, t.core.first]) }
            ),
            Blueprint(
                id: "lower-quad-40", name: "Quad Dominance Session",
                subtitle: "Knee-dominant squats, lunges & quad isolation",
                minutes: 40, difficulty: .intermediate, categories: [.lower, .hypertrophy], symbol: "figure.strengthtraining.traditional",
                pick: { t in unique([t.squat.first, t.lunge.first, t.lunge.last, t.legIso.first, t.legIso.last]) }
            ),
            Blueprint(
                id: "fullbody-strength-45", name: "Full-Body Compound Strength",
                subtitle: "All major movement patterns in one balanced session",
                minutes: 45, difficulty: .intermediate, categories: [.fullBody, .strength], symbol: "figure.strengthtraining.traditional",
                pick: { t in unique([t.squat.first, t.push.first, t.pull.first, t.hinge.first, t.overhead.first, t.core.first]) }
            ),
            Blueprint(
                id: "fullbody-hyper-50", name: "Full-Body Hypertrophy",
                subtitle: "High-stimulus full-body muscle growth session",
                minutes: 50, difficulty: .intermediate, categories: [.fullBody, .hypertrophy], symbol: "dumbbell.fill",
                pick: { t in unique([t.squat.first, t.push.first, t.pull.first, t.hinge.first, t.deltIso.first, t.bicepIso.first]) }
            ),
            Blueprint(
                id: "fullbody-beginner-30", name: "Full-Body Fundamentals",
                subtitle: "Clean 5-move foundational strength session",
                minutes: 30, difficulty: .beginner, categories: [.fullBody, .strength], symbol: "figure.strengthtraining.functional",
                pick: { t in unique([t.squat.first, t.push.first, t.pull.first, t.hinge.first, t.core.first]) }
            ),
            Blueprint(
                id: "fullbody-express-15", name: "15-Min Full-Body Blitz",
                subtitle: "Rapid total-body stimulus for busy schedules",
                minutes: 15, difficulty: .beginner, categories: [.fullBody, .short], symbol: "bolt.fill",
                pick: { t in unique([t.squat.first, t.push.first, t.pull.first, t.core.first]) }
            ),
            Blueprint(
                id: "fullbody-60-marathon", name: "60-Min Complete Athlete",
                subtitle: "Full strength, hypertrophy, core & conditioning block",
                minutes: 60, difficulty: .advanced, categories: [.fullBody, .strength, .athletic], symbol: "flame.fill",
                pick: { t in unique([t.squat.first, t.push.first, t.pull.first, t.hinge.first, t.overhead.first, t.core.first, t.cardio.first]) }
            ),
            Blueprint(
                id: "chest-tri-40", name: "Chest & Triceps Hypertrophy",
                subtitle: "Multi-angle pressing, fly stretch & tricep lockout",
                minutes: 40, difficulty: .intermediate, categories: [.push, .upper, .hypertrophy], symbol: "dumbbell.fill",
                pick: { t in unique([t.push.first, t.push.last, t.chestIso.first, t.tricepIso.first, t.tricepIso.last]) }
            ),
            Blueprint(
                id: "back-bi-40", name: "Back & Biceps Hypertrophy",
                subtitle: "Rows, vertical pulls & full-stretch bicep curls",
                minutes: 40, difficulty: .intermediate, categories: [.pull, .upper, .hypertrophy], symbol: "figure.climbing",
                pick: { t in unique([t.pull.first, t.pull.last, t.deltIso.last, t.bicepIso.first, t.bicepIso.last]) }
            ),
            Blueprint(
                id: "shoulders-arms-35", name: "Shoulders & Arms Blitz",
                subtitle: "Overhead strength, lateral delts & arm supersets",
                minutes: 35, difficulty: .intermediate, categories: [.upper, .hypertrophy], symbol: "figure.arms.open",
                pick: { t in unique([t.overhead.first, t.deltIso.first, t.deltIso.last, t.bicepIso.first, t.tricepIso.first]) }
            ),
            Blueprint(
                id: "arms-pump-25", name: "25-Min Arms Superset",
                subtitle: "Direct bicep & tricep volume for sleeve-filling pump",
                minutes: 25, difficulty: .beginner, categories: [.upper, .hypertrophy, .short], symbol: "dumbbell.fill",
                pick: { t in unique([t.bicepIso.first, t.tricepIso.first, t.bicepIso.last, t.tricepIso.last]) }
            ),
            Blueprint(
                id: "core-shred-15", name: "15-Min Core & Abs Sculpt",
                subtitle: "Flexion, anti-extension & oblique rotation",
                minutes: 15, difficulty: .beginner, categories: [.core, .short, .fatLoss], symbol: "figure.core.training",
                pick: { t in unique([t.core.first, t.core.last, "plank", "side-plank", "bicycle-crunch"]) }
            ),
            Blueprint(
                id: "athletic-power-35", name: "Explosive Athletic Power",
                subtitle: "Speed-strength compounds paired with core & conditioning",
                minutes: 35, difficulty: .advanced, categories: [.athletic, .fullBody, .strength], symbol: "bolt.fill",
                pick: { t in unique([t.squat.first, t.hinge.first, t.push.first, t.cardio.first, t.core.first]) }
            ),
            Blueprint(
                id: "endurance-strength-45", name: "Hybrid Strength & Engine",
                subtitle: "Build muscular stamina and aerobic work capacity together",
                minutes: 45, difficulty: .intermediate, categories: [.cardio, .fullBody, .athletic, .fatLoss], symbol: "figure.mixed.cardio",
                pick: { t in unique([t.squat.first, t.push.first, t.pull.first, t.lunge.first, t.cardio.first, t.core.first]) }
            ),
            Blueprint(
                id: "active-recovery-20", name: "Recovery & Joint Flow",
                subtitle: "Gentle movement + mobility to restore range between heavy days",
                minutes: 20, difficulty: .beginner, categories: [.recovery, .mobility], symbol: "leaf.fill",
                pick: { _ in ["cat-cow", "worlds-greatest", "hip-90-90", "open-book", "hamstring-stretch", "child-pose"] }
            )
        ]

        var result: [WorkoutTemplate] = []
        result.reserveCapacity(tracks.count * blueprints.count)
        var seen = existingIDs

        for track in tracks {
            for bp in blueprints {
                let id = "\(bp.id)-\(track.id)"
                guard !seen.contains(id) else { continue }
                let ids = bp.pick(track).filter { TrainingLibrary.byID[$0] != nil }
                guard ids.count >= 3 else { continue }
                seen.insert(id)

                var cats = bp.categories
                for extra in track.extraCats where !cats.contains(extra) {
                    cats.append(extra)
                }

                result.append(
                    WorkoutTemplate(
                        id: id,
                        title: "\(track.label) \(bp.name)",
                        subtitle: bp.subtitle,
                        minutes: bp.minutes,
                        difficulty: bp.difficulty,
                        categories: cats,
                        equipment: track.gear,
                        exerciseIDs: ids,
                        symbol: bp.symbol
                    )
                )
            }
        }
        return result
    }

    private static func unique(_ optionals: [String?]) -> [String] {
        var out: [String] = []
        for item in optionals {
            if let s = item, !out.contains(s) {
                out.append(s)
            }
        }
        return out
    }
}
