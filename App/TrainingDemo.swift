import SwiftUI
import FitnessCore

/// Universal procedural kinematic demonstrations covering every exercise in FitnessCore (and custom exercises by movement).
/// Smooth, clean, anatomically coherent motion rendered locally with zero network or third-party assets.
struct TrainingDemo: View {
    static let supported: Set<String> = Set(TrainingLibrary.exercises.map(\.id))

    let exerciseID: String
    let movement: TrainingMovement
    var showControls: Bool = true
    var forcedPaused: Bool = false
    var canvasHeight: CGFloat? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var playing = true
    @State private var freeze: Date?
    @ScaledMetric private var defaultHeight = 172.0

    init(exerciseID: String, movement: TrainingMovement = .squat, showControls: Bool = true, forcedPaused: Bool = false, canvasHeight: CGFloat? = nil) {
        self.exerciseID = exerciseID
        self.movement = TrainingLibrary.byID[exerciseID]?.movement ?? movement
        self.showControls = showControls
        self.forcedPaused = forcedPaused
        self.canvasHeight = canvasHeight
    }

    init(exercise: TrainingExercise, showControls: Bool = true, forcedPaused: Bool = false, canvasHeight: CGFloat? = nil) {
        self.exerciseID = exercise.id
        self.movement = exercise.movement
        self.showControls = showControls
        self.forcedPaused = forcedPaused
        self.canvasHeight = canvasHeight
    }

    var body: some View {
        let isPaused = reduceMotion || !playing || forcedPaused
        VStack(alignment: .leading, spacing: 8) {
            TimelineView(.animation(minimumInterval: 1 / 30.0, paused: isPaused)) { time in
                Canvas { canvas, size in
                    let scale = min(size.width / 180, size.height / 130)
                    canvas.translateBy(x: (size.width - 180 * scale) / 2, y: (size.height - 130 * scale) / 2)
                    canvas.scaleBy(x: scale, y: scale)
                    let seconds = (freeze ?? time.date).timeIntervalSinceReferenceDate
                    let phase = CGFloat(reduceMotion ? 0.85 : (1 - cos(seconds * .pi / 1.45)) / 2)
                    let cycle = CGFloat(reduceMotion ? 0.5 : (seconds * 1.35).truncatingRemainder(dividingBy: 1.0))
                    draw(in: &canvas, t: phase, cycle: cycle)
                }
            }
            .frame(height: canvasHeight ?? defaultHeight)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(
                        RadialGradient(
                            colors: [Theme.mint.opacity(0.08), Color(red: 0.035, green: 0.052, blue: 0.048)],
                            center: .center,
                            startRadius: 8,
                            endRadius: 150
                        )
                    )
            )
            .accessibilityHidden(true)

            if showControls && !reduceMotion {
                Button {
                    playing.toggle()
                    freeze = playing ? nil : Date()
                } label: {
                    Label(playing ? "Pause demo" : "Play demo", systemImage: playing ? "pause.circle" : "play.circle")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.mint)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func draw(in c: inout GraphicsContext, t: CGFloat, cycle: CGFloat) {
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        func stroke(_ pts: [CGPoint], _ color: Color, width: CGFloat) {
            var path = Path()
            guard let first = pts.first else { return }
            path.move(to: first)
            for p in pts.dropFirst() { path.addLine(to: p) }
            c.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        }
        func joint(_ p: CGPoint, r: CGFloat = 2.6) {
            c.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(Color.white.opacity(0.75)))
        }
        func drawHead(_ h: CGPoint) {
            c.fill(Path(ellipseIn: CGRect(x: h.x - 6.5, y: h.y - 6.5, width: 13, height: 13)), with: .color(.white))
        }

        // Studio floor reference line
        stroke([pt(12, 114), pt(168, 114)], Color.white.opacity(0.16), width: 1.4)

        let family = animationFamily()
        let foot, ankle, knee, hip, shoulder, elbow, hand, head: CGPoint
        var backLeg: [CGPoint]? = nil
        var backArm: [CGPoint]? = nil

        switch family {
        case .squat(let variant):
            if variant == .chair {
                stroke([pt(50, 84), pt(74, 84)], Color.white.opacity(0.32), width: 3)
                stroke([pt(52, 84), pt(52, 114)], Color.white.opacity(0.24), width: 2)
                stroke([pt(72, 84), pt(72, 114)], Color.white.opacity(0.24), width: 2)
            } else if variant == .wallSit {
                stroke([pt(62, 18), pt(62, 114)], Color.white.opacity(0.30), width: 3)
            }
            let depth: CGFloat = variant == .wallSit ? 0.92 + 0.04 * t : t
            foot = pt(106, 111); ankle = pt(91, 108)
            knee = pt(93 + 14 * depth, 84 + 6 * depth)
            hip = pt(90 - 18 * depth, 60 + 23 * depth)
            shoulder = pt(92 - (variant == .wallSit ? 20 * depth : 6 * depth), 32 + 23 * depth)
            head = pt(shoulder.x + 2, shoulder.y - 14)
            if variant == .loaded {
                elbow = pt(shoulder.x + 8, shoulder.y + 15)
                hand = pt(shoulder.x + 14, shoulder.y + 6)
                c.fill(Path(ellipseIn: CGRect(x: hand.x - 4.5, y: hand.y - 4.5, width: 9, height: 9)), with: .color(Theme.mint.opacity(0.85)))
            } else {
                elbow = pt(shoulder.x + 9 + 5 * depth, shoulder.y + 14 - 4 * depth)
                hand = pt(elbow.x + 10 + 7 * depth, elbow.y + 10 - 12 * depth)
            }

        case .lunge(let isStep):
            if isStep {
                stroke([pt(96, 98), pt(124, 98)], Color.white.opacity(0.32), width: 3.5)
                stroke([pt(98, 98), pt(98, 114)], Color.white.opacity(0.24), width: 2)
                stroke([pt(122, 98), pt(122, 114)], Color.white.opacity(0.24), width: 2)
            }
            let lift = isStep ? (1 - t) * 14 : 0
            foot = pt(114, isStep ? 96 : 111); ankle = pt(103, isStep ? 93 : 108)
            knee = pt(105 + 4 * t, (isStep ? 72 : 84) + 4 * t - lift)
            hip = pt(88 - 2 * t, 60 + 21 * t - lift)
            shoulder = pt(90 - 2 * t, 32 + 21 * t - lift)
            head = pt(shoulder.x + 1, shoulder.y - 14)
            elbow = pt(shoulder.x + 4, shoulder.y + 16)
            hand = pt(elbow.x + 3, elbow.y + 14)
            backLeg = [pt(56 - 6 * t, 111), pt(68 - 4 * t, 88 + 18 * t - lift * 0.5), hip]

        case .bridge(let singleLeg):
            foot = pt(140, 111); ankle = pt(130, 108)
            knee = pt(116 + 2 * t, 82 - 8 * t)
            hip = pt(82 + 2 * t, 106 - 22 * t)
            shoulder = pt(48, 107); head = pt(32, 103)
            elbow = pt(62, 110); hand = pt(82, 110)
            if singleLeg {
                backLeg = [hip, pt(114, 78 - 18 * t), pt(138, 60 - 20 * t)]
            }

        case .hinge(let loaded):
            foot = pt(106, 111); ankle = pt(90, 108)
            knee = pt(91 + 3 * t, 85 + 2 * t)
            hip = pt(89 - 20 * t, 61 + 8 * t)
            shoulder = pt(90 + 10 * t, 33 + 22 * t)
            head = pt(shoulder.x + 6 + 6 * t, shoulder.y - 13 + 7 * t)
            elbow = pt(shoulder.x + 2, shoulder.y + 17)
            hand = pt(elbow.x, elbow.y + 16)
            if loaded {
                c.fill(Path(ellipseIn: CGRect(x: hand.x - 5, y: hand.y - 5, width: 10, height: 10)), with: .color(Theme.mint.opacity(0.85)))
            }

        case .wallPush:
            stroke([pt(136, 16), pt(136, 114)], Color.white.opacity(0.32), width: 3)
            foot = pt(68, 111); ankle = pt(58, 108); knee = pt(67 + 3 * t, 88 + 2 * t)
            hip = pt(78 + 7 * t, 66 + 4 * t); shoulder = pt(92 + 16 * t, 40 + 6 * t)
            head = pt(shoulder.x + 5, shoulder.y - 13)
            elbow = pt(112 - 2 * t, 44 + 16 * t); hand = pt(133, 44)

        case .floorPush(let kneeling):
            foot = pt(32, 111); ankle = pt(36, 106)
            knee = kneeling ? pt(64, 110) : pt(60, 97 + 4 * t)
            hip = kneeling ? pt(76, 86 + 11 * t) : pt(86, 86 + 10 * t)
            shoulder = pt(118, 72 + 20 * t)
            head = pt(133, 66 + 20 * t)
            elbow = pt(112 - 5 * t, 90 + 7 * t)
            hand = pt(120, 111)

        case .benchPress:
            stroke([pt(46, 98), pt(118, 98)], Color.white.opacity(0.32), width: 3.5)
            stroke([pt(56, 98), pt(56, 114)], Color.white.opacity(0.24), width: 2)
            stroke([pt(108, 98), pt(108, 114)], Color.white.opacity(0.24), width: 2)
            foot = pt(138, 111); ankle = pt(128, 108); knee = pt(122, 86)
            hip = pt(96, 93); shoulder = pt(64, 93); head = pt(46, 91)
            elbow = pt(68, 94 - 16 * t)
            hand = pt(68, 80 - 30 * t)
            c.fill(Path(ellipseIn: CGRect(x: hand.x - 5, y: hand.y - 5, width: 10, height: 10)), with: .color(Theme.mint.opacity(0.85)))

        case .row:
            foot = pt(108, 111); ankle = pt(94, 108); knee = pt(96, 86)
            hip = pt(74, 68); shoulder = pt(104, 52); head = pt(118, 44)
            elbow = pt(102 - 14 * t, 74 - 16 * t)
            hand = pt(106 - 8 * t, 90 - 20 * t)
            c.fill(Path(ellipseIn: CGRect(x: hand.x - 4.5, y: hand.y - 4.5, width: 9, height: 9)), with: .color(Theme.mint.opacity(0.85)))

        case .verticalPull:
            stroke([pt(66, 18), pt(114, 18)], Color.white.opacity(0.35), width: 3)
            let lift = 22 * t
            foot = pt(88, 104 - lift); ankle = pt(88, 99 - lift); knee = pt(92, 80 - lift)
            hip = pt(90, 62 - lift); shoulder = pt(90, 38 - lift); head = pt(90, 26 - lift)
            elbow = pt(74 - 6 * t, 30 - lift * 0.4); hand = pt(84, 19)
            backArm = [shoulder, pt(106 + 6 * t, 30 - lift * 0.4), pt(96, 19)]

        case .overheadPress:
            foot = pt(98, 111); ankle = pt(88, 108); knee = pt(89, 84)
            hip = pt(88, 60); shoulder = pt(88, 34); head = pt(89, 20)
            elbow = pt(96, 44 - 16 * t)
            hand = pt(94, 30 - 20 * t)
            c.fill(Path(ellipseIn: CGRect(x: hand.x - 4.5, y: hand.y - 4.5, width: 9, height: 9)), with: .color(Theme.mint.opacity(0.85)))

        case .plank(let isBirdDog):
            if isBirdDog {
                foot = pt(56, 111); ankle = pt(64, 110); knee = pt(72, 108)
                hip = pt(72, 80); shoulder = pt(108, 78); head = pt(122, 72)
                elbow = pt(108, 94); hand = pt(108, 111)
                backLeg = [hip, pt(72 - 24 * t, 82 - 4 * t), pt(72 - 42 * t, 80 - 6 * t)]
                backArm = [shoulder, pt(108 + 20 * t, 76 - 6 * t), pt(108 + 38 * t, 72 - 8 * t)]
            } else {
                let breath = 1.5 * t
                foot = pt(34, 111); ankle = pt(38, 106); knee = pt(64, 99 + breath)
                hip = pt(88, 92 + breath); shoulder = pt(118, 89 + breath)
                head = pt(133, 86 + breath); elbow = pt(116, 109); hand = pt(134, 111)
            }

        case .isolation(let isArm):
            if isArm {
                foot = pt(98, 111); ankle = pt(88, 108); knee = pt(89, 84)
                hip = pt(88, 60); shoulder = pt(88, 34); head = pt(89, 20)
                elbow = pt(90, 52)
                hand = pt(92 + 12 * t, 68 - 26 * t)
                c.fill(Path(ellipseIn: CGRect(x: hand.x - 4.5, y: hand.y - 4.5, width: 9, height: 9)), with: .color(Theme.mint.opacity(0.85)))
            } else {
                // Calf raise / lower isolation
                let rise = 9 * t
                foot = pt(100, 111); ankle = pt(88, 106 - rise); knee = pt(88, 82 - rise)
                hip = pt(86, 59 - rise); shoulder = pt(88, 33 - rise); head = pt(89, 19 - rise)
                elbow = pt(90, 49 - rise); hand = pt(92, 63 - rise)
            }

        case .cardio(let isBike):
            let angle = cycle * 2 * .pi
            if isBike {
                c.stroke(Path(ellipseIn: CGRect(x: 42, y: 80, width: 32, height: 32)), with: .color(Color.white.opacity(0.28)), lineWidth: 2)
                c.stroke(Path(ellipseIn: CGRect(x: 112, y: 80, width: 32, height: 32)), with: .color(Color.white.opacity(0.28)), lineWidth: 2)
                let px = 88 + cos(angle) * 11
                let py = 96 + sin(angle) * 11
                foot = pt(px, py); ankle = pt(px - 2, py - 2)
                knee = pt(88 + cos(angle - 0.6) * 10, 74 + sin(angle) * 7)
                hip = pt(72, 62); shoulder = pt(98, 42); head = pt(110, 31)
                elbow = pt(110, 52); hand = pt(122, 58)
            } else {
                let stride = sin(angle)
                let bounce = abs(cos(angle)) * 4
                foot = pt(90 + stride * 18, 111 - max(0, -cos(angle)) * 8)
                ankle = pt(foot.x - 4, foot.y - 3)
                knee = pt(90 + stride * 14, 84 - bounce)
                hip = pt(86, 61 - bounce)
                shoulder = pt(92, 35 - bounce)
                head = pt(96, 22 - bounce)
                elbow = pt(90 - stride * 12, 49 - bounce)
                hand = pt(elbow.x + 11, elbow.y + 6 - stride * 6)
                backLeg = [pt(90 - stride * 18, 111 - max(0, cos(angle)) * 8), pt(90 - stride * 14, 84 - bounce), hip]
            }

        case .kbSwing:
            foot = pt(102, 111); ankle = pt(88, 108)
            knee = pt(91 + 4 * (1 - t), 85 + 3 * (1 - t))
            hip = pt(88 - 22 * (1 - t), 60 + 10 * (1 - t))
            shoulder = pt(90 + 12 * (1 - t), 34 + 22 * (1 - t))
            head = pt(shoulder.x + 4 + 5 * (1 - t), shoulder.y - 13 + 5 * (1 - t))
            elbow = pt(shoulder.x + 14 * t - 2 * (1 - t), shoulder.y + 18 * (1 - t) + 2 * t)
            hand = pt(elbow.x + 16 * t - 4 * (1 - t), elbow.y + 14 * (1 - t) - 2 * t)
            c.fill(Path(ellipseIn: CGRect(x: hand.x - 5.5, y: hand.y - 5.5, width: 11, height: 11)), with: .color(Theme.mint))

        case .mountainClimbers:
            let drive = sin(cycle * 2 * .pi)
            foot = pt(42 + max(0, drive) * 34, 111 - max(0, drive) * 8)
            ankle = pt(foot.x + 3, foot.y - 4)
            knee = pt(64 + max(0, drive) * 30, 96 - max(0, drive) * 6)
            hip = pt(84, 84)
            shoulder = pt(118, 78)
            head = pt(132, 72)
            elbow = pt(118, 95); hand = pt(118, 111)
            backLeg = [pt(42 + max(0, -drive) * 34, 111 - max(0, -drive) * 8), pt(64 + max(0, -drive) * 30, 96 - max(0, -drive) * 6), hip]

        case .jumpingJacks:
            let open = t
            foot = pt(90 + 18 * open, 111 - 5 * sin(open * .pi))
            ankle = pt(90 + 15 * open, 106 - 5 * sin(open * .pi))
            knee = pt(90 + 10 * open, 83 - 5 * sin(open * .pi))
            hip = pt(90, 60 - 5 * sin(open * .pi))
            shoulder = pt(90, 34 - 5 * sin(open * .pi))
            head = pt(90, 20 - 5 * sin(open * .pi))
            elbow = pt(90 + 14 + 6 * open, 48 - 22 * open)
            hand = pt(90 + 18 + 10 * open, 62 - 48 * open)
            backLeg = [pt(90 - 18 * open, 111 - 5 * sin(open * .pi)), pt(90 - 10 * open, 83 - 5 * sin(open * .pi)), hip]
            backArm = [shoulder, pt(90 - 14 - 6 * open, 48 - 22 * open), pt(90 - 18 - 10 * open, 62 - 48 * open)]

        case .crunch:
            foot = pt(138, 111); ankle = pt(128, 108); knee = pt(116, 84)
            hip = pt(84, 107)
            shoulder = pt(50 + 14 * t, 105 - 20 * t)
            head = pt(36 + 16 * t, 101 - 24 * t)
            elbow = pt(52 + 18 * t, 96 - 18 * t)
            hand = pt(44 + 18 * t, 94 - 22 * t)

        case .dips:
            stroke([pt(42, 82), pt(74, 82)], Color.white.opacity(0.34), width: 3.5)
            stroke([pt(46, 82), pt(46, 114)], Color.white.opacity(0.24), width: 2)
            stroke([pt(70, 82), pt(70, 114)], Color.white.opacity(0.24), width: 2)
            let drop = 16 * t
            foot = pt(132, 111); ankle = pt(122, 108); knee = pt(106, 88 + drop * 0.4)
            hip = pt(84, 84 + drop)
            shoulder = pt(74, 58 + drop)
            head = pt(76, 44 + drop)
            elbow = pt(60 - 4 * t, 70 + drop * 0.4)
            hand = pt(68, 82)

        case .mobility:
            // Smooth cat-cow / thoracic mobility flow
            foot = pt(54, 111); ankle = pt(62, 110); knee = pt(70, 108)
            hip = pt(72, 82)
            let midBack = pt(90, 82 - 12 * t + 6 * (1 - t))
            shoulder = pt(110, 80)
            head = pt(124, 72 + 10 * t)
            elbow = pt(110, 95); hand = pt(110, 111)
            stroke([hip, midBack, shoulder], .white, width: 6.5)
            stroke([foot, ankle, knee, hip], Theme.mint, width: 5)
            stroke([shoulder, elbow, hand], Theme.mint, width: 4)
            drawHead(head)
            return
        }

        if let backLeg { stroke(backLeg, Theme.mint.opacity(0.42), width: 4.5) }
        if let backArm { stroke(backArm, Theme.mint.opacity(0.42), width: 3.5) }
        stroke([foot, ankle, knee, hip], Theme.mint, width: 5.5)
        stroke([hip, shoulder], .white, width: 7.0)
        stroke([shoulder, elbow, hand], Theme.mint, width: 4.2)
        joint(hip, r: 2.8)
        joint(shoulder, r: 2.8)
        drawHead(head)
    }

    private enum SquatKind { case air, chair, wallSit, loaded }
    private enum AnimationFamily {
        case squat(SquatKind)
        case lunge(isStep: Bool)
        case bridge(singleLeg: Bool)
        case hinge(loaded: Bool)
        case wallPush
        case floorPush(kneeling: Bool)
        case benchPress
        case row
        case verticalPull
        case overheadPress
        case plank(isBirdDog: Bool)
        case isolation(isArm: Bool)
        case cardio(isBike: Bool)
        case kbSwing
        case mountainClimbers
        case jumpingJacks
        case crunch
        case dips
        case mobility
    }

    private func animationFamily() -> AnimationFamily {
        switch exerciseID {
        case "chair-squat": return .squat(.chair)
        case "wall-sit": return .squat(.wallSit)
        case "goblet", "kb-squat", "bar-squat": return .squat(.loaded)
        case "squat": return .squat(.air)
        case "step-up": return .lunge(isStep: true)
        case "reverse-lunge", "split-squat", "side-lunge", "db-lunge", "bulgarian-split": return .lunge(isStep: false)
        case "single-bridge": return .bridge(singleLeg: true)
        case "bridge": return .bridge(singleLeg: false)
        case "kb-swing": return .kbSwing
        case "db-rdl", "kb-deadlift", "bar-rdl": return .hinge(loaded: true)
        case "hip-hinge", "hamstring-stretch": return .hinge(loaded: false)
        case "wall-push": return .wallPush
        case "knee-push": return .floorPush(kneeling: true)
        case "pushup", "incline-push", "burpee": return .floorPush(kneeling: false)
        case "dips": return .dips
        case "floor-press", "bench-press", "bar-bench", "db-incline-press": return .benchPress
        case "pulldown", "chinup", "pullup": return .verticalPull
        case "row", "band-row", "cable-row", "prone-w", "band-pull", "face-pull": return .row
        case "db-overhead", "wall-slide", "db-arnold-press": return .overheadPress
        case "mountain-climbers": return .mountainClimbers
        case "jumping-jacks": return .jumpingJacks
        case "bicycle-crunch", "russian-twist": return .crunch
        case "bird-dog", "dead-bug": return .plank(isBirdDog: true)
        case "plank", "side-plank": return .plank(isBirdDog: false)
        case "curl", "lateral-raise", "pressdown", "tricep-pushdown", "hammer-curl": return .isolation(isArm: true)
        case "calf", "toe-lift", "clamshell", "hip-abduction": return .isolation(isArm: false)
        case "bike": return .cardio(isBike: true)
        case "walk", "march", "run-walk", "jog", "farmer-carry": return .cardio(isBike: false)
        default:
            switch movement {
            case .squat: return .squat(.air)
            case .lunge: return .lunge(isStep: false)
            case .hinge: return .hinge(loaded: false)
            case .push: return .floorPush(kneeling: false)
            case .pull: return .row
            case .overhead: return .overheadPress
            case .core: return .plank(isBirdDog: false)
            case .isolation: return .isolation(isArm: true)
            case .cycle: return .cardio(isBike: true)
            case .walk, .run, .sport: return .cardio(isBike: false)
            case .mobility: return .mobility
            }
        }
    }
}
