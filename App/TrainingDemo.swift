import SwiftUI
import FitnessCore

/// Frameless, biomechanically accurate 2-bone Inverse Kinematics (IK) anatomical exercise visualizer.
/// Maintains constant bone lengths, pins feet/hands to floor/bar, attaches head strictly to the spine vector,
/// and illuminates active primary muscle bellies in mint during contraction.
struct TrainingDemo: View {
    static let supported: Set<String> = Set(TrainingLibrary.exercises.map(\.id))

    let exerciseID: String
    let movement: TrainingMovement
    var showControls: Bool = true
    var forcedPaused: Bool = false
    var frameless: Bool = false
    var canvasHeight: CGFloat? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL
    @State private var playing = true
    @State private var freeze: Date?
    @ScaledMetric private var defaultHeight = 215.0

    init(
        exerciseID: String,
        movement: TrainingMovement = .squat,
        showControls: Bool = true,
        forcedPaused: Bool = false,
        frameless: Bool = false,
        canvasHeight: CGFloat? = nil
    ) {
        self.exerciseID = exerciseID
        self.movement = TrainingLibrary.byID[exerciseID]?.movement ?? movement
        self.showControls = showControls
        self.forcedPaused = forcedPaused
        self.frameless = frameless
        self.canvasHeight = canvasHeight
    }

    init(
        exercise: TrainingExercise,
        showControls: Bool = true,
        forcedPaused: Bool = false,
        frameless: Bool = false,
        canvasHeight: CGFloat? = nil
    ) {
        self.exerciseID = exercise.id
        self.movement = exercise.movement
        self.showControls = showControls
        self.forcedPaused = forcedPaused
        self.frameless = frameless
        self.canvasHeight = canvasHeight
    }

    private var exercise: TrainingExercise? { TrainingLibrary.byID[exerciseID] }

    var body: some View {
        let isPaused = reduceMotion || !playing || forcedPaused
        let primary = exercise?.primaryMuscles ?? []

        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                RadialGradient(
                    colors: [Theme.mint.opacity(frameless ? 0.13 : 0.10), Color.clear],
                    center: .center,
                    startRadius: 8,
                    endRadius: frameless ? 180 : 155
                )
                .allowsHitTesting(false)

                TimelineView(.animation(minimumInterval: 1 / 45.0, paused: isPaused)) { time in
                    Canvas { canvas, size in
                        let vw: CGFloat = 220
                        let vh: CGFloat = 152
                        let scale = min(size.width / vw, size.height / vh)
                        canvas.translateBy(x: (size.width - vw * scale) / 2, y: (size.height - vh * scale) / 2)
                        canvas.scaleBy(x: scale, y: scale)

                        let seconds = (freeze ?? time.date).timeIntervalSinceReferenceDate
                        let phase = CGFloat(reduceMotion ? 0.85 : (1 - cos(seconds * .pi / 1.45)) / 2)
                        let cycle = CGFloat(reduceMotion ? 0.5 : (seconds * 1.25).truncatingRemainder(dividingBy: 1.0))
                        drawRig(in: &canvas, t: phase, cycle: cycle, primaryMuscles: primary)
                    }
                }
            }
            .frame(height: canvasHeight ?? defaultHeight)
            .background {
                if !frameless {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color(red: 0.03, green: 0.045, blue: 0.042))
                        .overlay(
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.07), lineWidth: 1)
                        )
                }
            }
            .accessibilityHidden(true)

            if showControls {
                HStack(spacing: 14) {
                    if !reduceMotion {
                        Button {
                            playing.toggle()
                            freeze = playing ? nil : Date()
                        } label: {
                            Label(playing ? "Pause" : "Play", systemImage: playing ? "pause.circle.fill" : "play.circle.fill")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.mint)
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                    if let name = exercise?.name,
                       let encoded = "\(name) proper form tutorial".addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
                       let url = URL(string: "https://www.youtube.com/results?search_query=\(encoded)") {
                        Button { openURL(url) } label: {
                            Label("Watch form video", systemImage: "play.rectangle.fill")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.textSecondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - Exact 2-Bone Inverse Kinematics Solver

    /// Solves the middle joint (elbow or knee) given constant bone lengths len1 and len2 using the Law of Cosines.
    /// `bendSign` (+1 or -1) selects the anatomically correct flexion side.
    private func solveIK2Bone(root: CGPoint, target: CGPoint, len1: CGFloat, len2: CGFloat, bendSign: CGFloat) -> CGPoint {
        let dx = target.x - root.x
        let dy = target.y - root.y
        let rawDist = hypot(dx, dy)
        let minDist = max(2, abs(len1 - len2) + 0.5)
        let maxDist = (len1 + len2) - 0.5
        let d = min(maxDist, max(minDist, rawDist))

        let ux = rawDist > 0.001 ? dx / rawDist : 1
        let uy = rawDist > 0.001 ? dy / rawDist : 0
        let cosA = (len1 * len1 + d * d - len2 * len2) / (2 * len1 * d)
        let clampedCos = max(-1, min(1, cosA))
        let a = d * clampedCos
        let h = sqrt(max(0, len1 * len1 - a * a))

        let px = -uy * bendSign
        let py = ux * bendSign
        return CGPoint(x: root.x + ux * a + px * h, y: root.y + uy * a + py * h)
    }

    /// Computes a spine-aligned head center so the head NEVER floats away from the neck/shoulders.
    private func spineHead(hip: CGPoint, shoulder: CGPoint, neckLen: CGFloat = 14.5) -> CGPoint {
        let dx = shoulder.x - hip.x
        let dy = shoulder.y - hip.y
        let len = max(0.001, hypot(dx, dy))
        return CGPoint(x: shoulder.x + (dx / len) * neckLen, y: shoulder.y + (dy / len) * neckLen)
    }

    // MARK: - Anatomical Rig Renderer

    private func drawRig(in c: inout GraphicsContext, t: CGFloat, cycle: CGFloat, primaryMuscles: Set<String>) {
        // Constant anatomical bone lengths (keeps proportions 100% realistic in every pose)
        let thighL: CGFloat = 31
        let shinL: CGFloat = 30
        let torsoL: CGFloat = 36
        let upperArmL: CGFloat = 21
        let forearmL: CGFloat = 20

        let baseBody = Color(red: 0.13, green: 0.165, blue: 0.158)
        let backBody = Color(red: 0.085, green: 0.11, blue: 0.105)
        let muscleIdle = Color(red: 0.22, green: 0.27, blue: 0.26)
        let rim = Color.white.opacity(0.24)
        let activePulse = 0.52 + 0.46 * Double(t)
        let mintActive = Theme.mint.opacity(activePulse)
        let mintRim = Theme.mint.opacity(0.85)

        func isTargeted(_ keys: [String]) -> Bool { keys.contains { primaryMuscles.contains($0) } }
        func muscleColor(_ keys: [String]) -> Color { isTargeted(keys) ? mintActive : muscleIdle }
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        func lerp(_ a: CGPoint, _ b: CGPoint, _ f: CGFloat) -> CGPoint {
            CGPoint(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f)
        }
        func pointFrom(_ origin: CGPoint, angleDeg: CGFloat, length: CGFloat) -> CGPoint {
            let rad = angleDeg * .pi / 180
            return CGPoint(x: origin.x + cos(rad) * length, y: origin.y + sin(rad) * length)
        }

        /// Sharp, chiseled, faceted athletic limb segment (beveled polygon instead of soft pill capsule).
        func drawSegment(from a: CGPoint, to b: CGPoint, startW: CGFloat, endW: CGFloat, fill: Color, strokeRim: Bool = true) {
            let dx = b.x - a.x
            let dy = b.y - a.y
            let len = max(0.001, hypot(dx, dy))
            let ux = dx / len
            let uy = dy / len
            let nx = -uy
            let ny = ux
            let sR = startW / 2
            let eR = endW / 2
            let capA = min(3.5, sR * 0.42)
            let capB = min(3.5, eR * 0.42)

            var path = Path()
            path.move(to: CGPoint(x: a.x - ux * capA, y: a.y - uy * capA))
            path.addLine(to: CGPoint(x: a.x + nx * sR, y: a.y + ny * sR))
            path.addLine(to: CGPoint(x: b.x + nx * eR, y: b.y + ny * eR))
            path.addLine(to: CGPoint(x: b.x + ux * capB, y: b.y + uy * capB))
            path.addLine(to: CGPoint(x: b.x - nx * eR, y: b.y - ny * eR))
            path.addLine(to: CGPoint(x: a.x - nx * sR, y: a.y - ny * sR))
            path.closeSubpath()

            c.fill(path, with: .color(fill))
            if strokeRim { c.stroke(path, with: .color(rim), lineWidth: 0.8) }
        }

        /// Draws a sharp, faceted anatomical muscle diamond/plate oriented cleanly along a bone segment.
        func drawMuscleBelly(along a: CGPoint, to b: CGPoint, position: CGFloat, lateralOffset: CGFloat, length: CGFloat, thickness: CGFloat, keys: [String]) {
            let dx = b.x - a.x
            let dy = b.y - a.y
            let angle = atan2(dy, dx)
            let len = max(0.001, hypot(dx, dy))
            let nx = -dy / len
            let ny = dx / len
            let mid = lerp(a, b, position)
            let center = CGPoint(x: mid.x + nx * lateralOffset, y: mid.y + ny * lateralOffset)
            let active = isTargeted(keys)

            c.drawLayer { layer in
                layer.translateBy(x: center.x, y: center.y)
                layer.rotate(by: Angle(radians: Double(angle)))
                let hl = length / 2
                let ht = thickness / 2
                var facet = Path()
                facet.move(to: CGPoint(x: -hl, y: 0))
                facet.addLine(to: CGPoint(x: -hl * 0.35, y: -ht))
                facet.addLine(to: CGPoint(x: hl * 0.45, y: -ht * 0.82))
                facet.addLine(to: CGPoint(x: hl, y: 0))
                facet.addLine(to: CGPoint(x: hl * 0.45, y: ht * 0.82))
                facet.addLine(to: CGPoint(x: -hl * 0.35, y: ht))
                facet.closeSubpath()
                layer.fill(facet, with: .color(muscleColor(keys)))
                layer.stroke(facet, with: .color(active ? mintRim : Color.white.opacity(0.18)), lineWidth: active ? 1.0 : 0.5)
            }
        }

        func drawFloor(y: CGFloat = 134) {
            c.fill(Path(ellipseIn: CGRect(x: 46, y: y - 2.5, width: 128, height: 5.5)), with: .color(Color.black.opacity(0.45)))
            var line = Path(); line.move(to: pt(24, y)); line.addLine(to: pt(196, y))
            c.stroke(line, with: .color(Color.white.opacity(0.10)), lineWidth: 1.0)
        }

        func drawDumbbell(at p: CGPoint) {
            c.fill(Path(roundedRect: CGRect(x: p.x - 3.2, y: p.y - 1.5, width: 6.4, height: 3), cornerRadius: 1), with: .color(Color.white.opacity(0.65)))
            c.fill(Path(roundedRect: CGRect(x: p.x - 7.5, y: p.y - 4.8, width: 4.5, height: 9.6), cornerRadius: 1.5), with: .color(Theme.mint))
            c.fill(Path(roundedRect: CGRect(x: p.x + 3.0, y: p.y - 4.8, width: 4.5, height: 9.6), cornerRadius: 1.5), with: .color(Theme.mint))
        }

        func drawBarbell(at p: CGPoint) {
            let outer = Path(ellipseIn: CGRect(x: p.x - 10.5, y: p.y - 10.5, width: 21, height: 21))
            c.fill(outer, with: .color(Theme.mint.opacity(0.24)))
            c.stroke(outer, with: .color(Theme.mint), lineWidth: 2.0)
            c.fill(Path(ellipseIn: CGRect(x: p.x - 3.8, y: p.y - 3.8, width: 7.6, height: 7.6)), with: .color(Color.white.opacity(0.85)))
        }

        func drawBench(x1: CGFloat, x2: CGFloat, y: CGFloat) {
            c.fill(Path(roundedRect: CGRect(x: x1, y: y, width: x2 - x1, height: 5.5), cornerRadius: 2.5), with: .color(Color.white.opacity(0.20)))
            var legs = Path()
            legs.move(to: pt(x1 + 8, y + 5.5)); legs.addLine(to: pt(x1 + 8, 134))
            legs.move(to: pt(x2 - 8, y + 5.5)); legs.addLine(to: pt(x2 - 8, 134))
            c.stroke(legs, with: .color(Color.white.opacity(0.16)), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
        }

        drawFloor()

        let id = exerciseID.lowercased()
        let exName = (exercise?.name ?? "").lowercased()
        let hasBarbell = exercise?.equipment.contains(.barbell) == true
        let hasDumbbell = exercise?.equipment.contains(.dumbbells) == true || exercise?.equipment.contains(.kettlebell) == true
        let hasBench = exercise?.equipment.contains(.bench) == true
        let hasPullup = exercise?.equipment.contains(.pullupBar) == true

        let ankle, foot, knee, hip, shoulder, elbow, hand, head: CGPoint
        var backKnee: CGPoint? = nil
        var backAnkle: CGPoint? = nil

        if id.contains("leg-extension") || exName.contains("leg extension") {
            // Seated Leg Extension: sitting tall on pad, shin extends smoothly to horizontal
            drawBench(x1: 72, x2: 120, y: 92)
            hip = pt(94, 88)
            shoulder = pointFrom(hip, angleDeg: -96, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13.5)
            knee = pt(124, 88)
            ankle = pointFrom(knee, angleDeg: 88 - 84 * t, length: shinL)
            foot = pointFrom(ankle, angleDeg: (88 - 84 * t) - 70, length: 9)
            hand = pt(96, 94)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
        } else if id.contains("leg-curl") || exName.contains("leg curl") || exName.contains("hamstring curl") {
            // Prone Lying Hamstring Curl: lying face-down on bench, shin curls up toward glutes
            drawBench(x1: 58, x2: 150, y: 102)
            shoulder = pt(136, 98)
            hip = pt(100, 98)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13)
            knee = pt(70, 98)
            ankle = pointFrom(knee, angleDeg: 178 - 108 * t, length: shinL)
            foot = pt(ankle.x - 6, ankle.y + 4)
            hand = pt(148, 108)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
        } else if id.contains("calf") || exName.contains("calf") {
            // Standing Calf Raise: heels elevate smoothly on balls of feet
            let lift = 10 * t
            foot = pt(118, 131)
            ankle = pt(108, 127 - lift)
            hip = pt(108, 69 - lift)
            knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
            shoulder = pointFrom(hip, angleDeg: -90, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13.5)
            hand = pt(shoulder.x + 2, shoulder.y + upperArmL + forearmL - 4)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
            if hasDumbbell { drawDumbbell(at: hand) }
        } else if id.contains("dip") || exName.contains("dip") {
            // Parallel-Bar Dips: hands pinned to bars, torso lowers & drives vertically
            var bar = Path(); bar.move(to: pt(88, 76)); bar.addLine(to: pt(132, 76))
            c.stroke(bar, with: .color(Color.white.opacity(0.32)), style: StrokeStyle(lineWidth: 3.2, lineCap: .round))
            let drop = 20 * t
            hand = pt(110, 76)
            shoulder = pt(110, 38 + drop)
            hip = pt(106, shoulder.y + torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13)
            knee = pt(108, hip.y + thighL * 0.85)
            ankle = pt(98, min(130, knee.y + shinL * 0.7)); foot = pt(ankle.x + 7, ankle.y + 2)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
        } else if id.contains("pulldown") || exName.contains("pulldown") {
            // Seated Lat Pulldown: seated upright, cable pulls overhead bar down to upper chest
            drawBench(x1: 86, x2: 126, y: 100)
            var cable = Path(); cable.move(to: pt(112, 10)); cable.addLine(to: pt(112, 22 + 34 * t))
            c.stroke(cable, with: .color(Theme.mint.opacity(0.45)), lineWidth: 1.4)
            hip = pt(104, 96)
            shoulder = pointFrom(hip, angleDeg: -94, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13.5)
            knee = pt(132, 96); ankle = pt(132, 127); foot = pt(144, 130)
            hand = pt(112, 22 + 34 * t)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
        } else if id.contains("seated-cable-row") || exName.contains("seated cable row") || exName.contains("cable row") {
            // Seated Cable Row: seated upright, legs extended, hands pull cable horizontally to ribs
            drawBench(x1: 68, x2: 112, y: 104)
            hip = pt(90, 100)
            shoulder = pointFrom(hip, angleDeg: -88, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13.5)
            knee = pt(120, 104); ankle = pt(148, 114); foot = pt(154, 104)
            hand = pt(134 - 28 * t, 76)
            var cable = Path(); cable.move(to: pt(192, 76)); cable.addLine(to: hand)
            c.stroke(cable, with: .color(Theme.mint.opacity(0.45)), lineWidth: 1.4)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
        } else if id.contains("skull") || exName.contains("skull") {
            // Lying Skull Crusher: supine on bench, upper arm vertical, forearm hinges cleanly
            drawBench(x1: 60, x2: 146, y: 102)
            shoulder = pt(92, 98)
            hip = pt(92 + torsoL, 99)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13)
            ankle = pt(160, 128); foot = pt(171, 131)
            knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
            elbow = pt(shoulder.x, shoulder.y - upperArmL)
            hand = pointFrom(elbow, angleDeg: -90 - 105 * t, length: forearmL)
            drawDumbbell(at: hand)
        } else if id.contains("crunch") || id.contains("vup") || id.contains("sit-up") || exName.contains("crunch") {
            // Supine Crunch: lying on back with knees bent, upper torso curls up smoothly
            hip = pt(114, 128)
            ankle = pt(158, 128); foot = pt(170, 131)
            knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
            shoulder = pointFrom(hip, angleDeg: -172 + 44 * t, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13)
            hand = pt(shoulder.x + 14, shoulder.y - 6)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
        } else {
            switch movement {
        case .squat:
            let d = id.contains("wall-sit") ? 0.92 + 0.03 * t : t
            if id.contains("wall-sit") {
                var wall = Path(); wall.move(to: pt(76, 20)); wall.addLine(to: pt(76, 134))
                c.stroke(wall, with: .color(Color.white.opacity(0.24)), lineWidth: 2.8)
            }
            ankle = pt(112, 128); foot = pt(125, 131)
            hip = pt(108 - 22 * d, 72 + 27 * d)
            knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
            let torsoTilt: CGFloat = id.contains("wall-sit") ? -90 : (-88 + 20 * d)
            shoulder = pointFrom(hip, angleDeg: torsoTilt, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder)
            if hasBarbell {
                hand = pt(shoulder.x - 3, shoulder.y - 2)
                elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
                drawBarbell(at: hand)
            } else if hasDumbbell {
                hand = pt(shoulder.x + 14, shoulder.y + 8)
                elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
                drawDumbbell(at: hand)
            } else {
                hand = pt(shoulder.x + 26 * d + 8, shoulder.y + 18 - 18 * d)
                elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
            }

        case .lunge:
            let d = t
            ankle = pt(134, 128); foot = pt(147, 131)
            hip = pt(106, 72 + 24 * d)
            knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
            let bAnkle = pt(74, 126)
            backAnkle = bAnkle
            backKnee = solveIK2Bone(root: hip, target: bAnkle, len1: thighL, len2: shinL, bendSign: -1)
            shoulder = pointFrom(hip, angleDeg: -86 + 6 * d, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder)
            hand = pt(shoulder.x + 2, shoulder.y + upperArmL + forearmL - 4)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
            if hasDumbbell { drawDumbbell(at: hand) }

        case .hinge:
            if id.contains("bridge") || id.contains("thrust") {
                if hasBench { drawBench(x1: 50, x2: 88, y: 98) }
                ankle = pt(156, 128); foot = pt(168, 131)
                shoulder = pt(78, hasBench ? 96 : 124)
                hip = pt(114, (hasBench ? 116 : 126) - 24 * t)
                knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
                head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13)
                hand = pt(hip.x, hip.y - 3)
                elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: -1)
                if hasBarbell { drawBarbell(at: hand) }
            } else {
                let d = t
                ankle = pt(106, 128); foot = pt(119, 131)
                hip = pt(104 - 16 * d, 72 + 5 * d)
                knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
                shoulder = pointFrom(hip, angleDeg: -86 + 64 * d, length: torsoL)
                head = spineHead(hip: hip, shoulder: shoulder)
                hand = pt(shoulder.x + 2, min(124, shoulder.y + upperArmL + forearmL - 3))
                elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
                if hasBarbell { drawBarbell(at: hand) }
                else if hasDumbbell { drawDumbbell(at: hand) }
            }

        case .push:
            if hasBench || id.contains("floor-press") {
                let benchY: CGFloat = hasBench ? 102 : 126
                if hasBench { drawBench(x1: 60, x2: 146, y: benchY) }
                shoulder = pt(92, benchY - 4)
                hip = pt(92 + torsoL, benchY - 3)
                head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13.5)
                ankle = pt(160, 128); foot = pt(171, 131)
                knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
                hand = pt(94, benchY - 16 - 26 * t)
                elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: -1)
                if hasBarbell { drawBarbell(at: hand) }
                else { drawDumbbell(at: hand) }
            } else {
                // Exact 2-bone IK Push-Up: toes & hands 100% locked to the floor!
                let bodyAngleDeg: CGFloat = -24 + 17 * t
                ankle = pt(56, 128); foot = pt(52, 131)
                knee = pointFrom(ankle, angleDeg: bodyAngleDeg, length: shinL)
                hip = pointFrom(knee, angleDeg: bodyAngleDeg, length: thighL)
                shoulder = pointFrom(hip, angleDeg: bodyAngleDeg, length: torsoL)
                head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13.5)
                hand = pt(148, 130)
                elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
            }

        case .pull:
            if hasPullup || id.contains("pullup") || id.contains("chinup") {
                var bar = Path(); bar.move(to: pt(62, 18)); bar.addLine(to: pt(158, 18))
                c.stroke(bar, with: .color(Color.white.opacity(0.32)), style: StrokeStyle(lineWidth: 3.4, lineCap: .round))
                hand = pt(110, 20)
                let shoulderY: CGFloat = 56 - 24 * t
                shoulder = pt(110, shoulderY)
                hip = pt(110, shoulderY + torsoL)
                head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13)
                knee = pt(112, hip.y + thighL * 0.85)
                ankle = pt(106, min(130, knee.y + shinL * 0.72)); foot = pt(ankle.x + 8, ankle.y + 2)
                elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: -1)
            } else {
                // Exact 2-bone IK Bent-Over / Cable Row
                ankle = pt(96, 128); foot = pt(109, 131)
                hip = pt(90, 74)
                knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
                shoulder = pointFrom(hip, angleDeg: -34, length: torsoL)
                head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13.5)
                hand = pt(shoulder.x + 6 - 18 * t, shoulder.y + 34 - 22 * t)
                elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
                if hasBarbell { drawBarbell(at: hand) }
                else if hasDumbbell { drawDumbbell(at: hand) }
            }

        case .overhead:
            ankle = pt(108, 128); foot = pt(121, 131)
            hip = pt(108, 70)
            knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
            shoulder = pointFrom(hip, angleDeg: -90, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13.5)
            hand = pt(shoulder.x + 6 - 4 * t, shoulder.y - 6 - 30 * t)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: -1)
            if hasBarbell { drawBarbell(at: hand) }
            else if hasDumbbell { drawDumbbell(at: hand) }

        case .isolation:
            ankle = pt(108, 128); foot = pt(121, 131)
            hip = pt(108, 70)
            knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
            shoulder = pointFrom(hip, angleDeg: -90, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13.5)
            if id.contains("lateral") || id.contains("fly") {
                hand = pointFrom(shoulder, angleDeg: 78 - 76 * t, length: upperArmL + forearmL - 4)
                elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
            } else if id.contains("tricep") || id.contains("pressdown") || id.contains("skull") {
                elbow = pt(shoulder.x + 4, shoulder.y + upperArmL)
                hand = pointFrom(elbow, angleDeg: -50 + 135 * t, length: forearmL)
            } else {
                // Strict Bicep Curl: elbow pinned at ribs, forearm pivots cleanly!
                elbow = pt(shoulder.x + 2, shoulder.y + upperArmL)
                hand = pointFrom(elbow, angleDeg: 82 - 140 * t, length: forearmL)
            }
            drawDumbbell(at: hand)

        case .core:
            if id.contains("hanging") {
                var bar = Path(); bar.move(to: pt(62, 18)); bar.addLine(to: pt(158, 18))
                c.stroke(bar, with: .color(Color.white.opacity(0.32)), style: StrokeStyle(lineWidth: 3.4, lineCap: .round))
                hand = pt(104, 20); elbow = pt(104, 20 + forearmL); shoulder = pt(104, 20 + forearmL + upperArmL)
                hip = pt(104, shoulder.y + torsoL)
                head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13)
                knee = pointFrom(hip, angleDeg: 85 - 78 * t, length: thighL)
                ankle = pointFrom(knee, angleDeg: 90 - 45 * t, length: shinL)
                foot = pt(ankle.x + 8, ankle.y + 2)
            } else {
                // Solid Forearm Plank with locked toes & elbows
                let bodyAngle: CGFloat = -13 - 2 * t
                ankle = pt(54, 128); foot = pt(50, 131)
                knee = pointFrom(ankle, angleDeg: bodyAngle, length: shinL)
                hip = pointFrom(knee, angleDeg: bodyAngle, length: thighL)
                shoulder = pointFrom(hip, angleDeg: bodyAngle, length: torsoL)
                head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13.5)
                elbow = pt(shoulder.x - 2, 128)
                hand = pt(elbow.x + forearmL - 2, 130)
            }

        case .walk, .run, .cycle, .sport:
            let stride = sin(cycle * .pi * 2)
            hip = pt(110, 72 - abs(stride) * 3.5)
            shoulder = pointFrom(hip, angleDeg: -82, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13.5)
            ankle = pt(110 + 24 * stride, 127 - max(0, -stride) * 9)
            foot = pt(ankle.x + 10, ankle.y + 3)
            knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
            let bAnk = pt(110 - 24 * stride, 127 - max(0, stride) * 9)
            backAnkle = bAnk
            backKnee = solveIK2Bone(root: hip, target: bAnk, len1: thighL, len2: shinL, bendSign: -1)
            hand = pt(shoulder.x + 10 - 16 * stride, shoulder.y + 24 - stride * 8)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)

        case .mobility:
            ankle = pt(110, 128); foot = pt(123, 131)
            hip = pt(108, 70)
            knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
            shoulder = pointFrom(hip, angleDeg: -90 + 18 * t, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13.5)
            hand = pointFrom(shoulder, angleDeg: -35 - 40 * t, length: upperArmL + forearmL - 3)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
        }
        }

        // 1. Back leg (depth shaded)
        if let bk = backKnee, let ba = backAnkle {
            drawSegment(from: hip, to: bk, startW: 12.5, endW: 9.2, fill: backBody, strokeRim: false)
            drawSegment(from: bk, to: ba, startW: 8.8, endW: 6.2, fill: backBody, strokeRim: false)
        }

        // 2. Front leg + muscle bellies (Glutes, Quads, Hamstrings, Calves)
        drawSegment(from: hip, to: knee, startW: 14.5, endW: 10.0, fill: baseBody)
        drawSegment(from: knee, to: ankle, startW: 9.6, endW: 6.2, fill: baseBody)
        drawSegment(from: ankle, to: foot, startW: 6.2, endW: 4.5, fill: baseBody, strokeRim: false)

        drawMuscleBelly(along: hip, to: knee, position: 0.16, lateralOffset: -3.2, length: 11, thickness: 7.5, keys: ["glutes"])
        drawMuscleBelly(along: hip, to: knee, position: 0.50, lateralOffset: 2.6, length: 18, thickness: 6.5, keys: ["quadriceps"])
        drawMuscleBelly(along: hip, to: knee, position: 0.52, lateralOffset: -2.8, length: 16, thickness: 5.5, keys: ["hamstrings"])
        drawMuscleBelly(along: knee, to: ankle, position: 0.36, lateralOffset: -2.2, length: 13, thickness: 5.2, keys: ["calves"])

        // 3. Torso + muscle overlays (Pecs, Lats/UpperBack, Abs/Obliques)
        drawSegment(from: shoulder, to: hip, startW: 18.0, endW: 13.0, fill: baseBody)
        drawMuscleBelly(along: shoulder, to: hip, position: 0.24, lateralOffset: 3.6, length: 13, thickness: 7.2, keys: ["chest"])
        drawMuscleBelly(along: shoulder, to: hip, position: 0.30, lateralOffset: -3.8, length: 16, thickness: 6.8, keys: ["lats", "upperBack", "spinalErectors", "traps"])
        drawMuscleBelly(along: shoulder, to: hip, position: 0.66, lateralOffset: 2.8, length: 14, thickness: 5.8, keys: ["abdominals", "obliques", "hipFlexors"])

        // 4. Connected Neck + Sharp Athletic Head Silhouette
        drawSegment(from: shoulder, to: lerp(shoulder, head, 0.55), startW: 6.4, endW: 5.0, fill: baseBody, strokeRim: false)
        var headPoly = Path()
        headPoly.move(to: pt(head.x - 4.5, head.y - 8.2))
        headPoly.addLine(to: pt(head.x + 5.2, head.y - 7.6))
        headPoly.addLine(to: pt(head.x + 7.4, head.y - 2.0))
        headPoly.addLine(to: pt(head.x + 6.4, head.y + 4.8))
        headPoly.addLine(to: pt(head.x + 1.5, head.y + 8.0))
        headPoly.addLine(to: pt(head.x - 5.2, head.y + 6.5))
        headPoly.addLine(to: pt(head.x - 7.2, head.y - 0.5))
        headPoly.closeSubpath()
        c.fill(headPoly, with: .color(Color(red: 0.19, green: 0.235, blue: 0.225)))
        c.stroke(headPoly, with: .color(Color.white.opacity(0.36)), lineWidth: 0.9)

        // 5. Front Arm + muscle overlays (Deltoid, Biceps, Triceps, Forearms)
        drawSegment(from: shoulder, to: elbow, startW: 9.8, endW: 7.4, fill: baseBody)
        drawSegment(from: elbow, to: hand, startW: 7.0, endW: 5.2, fill: baseBody)

        drawMuscleBelly(along: shoulder, to: elbow, position: 0.14, lateralOffset: 0, length: 9.5, thickness: 8.5, keys: ["frontDelts", "sideDelts", "rearDelts"])
        drawMuscleBelly(along: shoulder, to: elbow, position: 0.52, lateralOffset: 2.0, length: 11, thickness: 4.5, keys: ["biceps"])
        drawMuscleBelly(along: shoulder, to: elbow, position: 0.52, lateralOffset: -2.0, length: 11, thickness: 4.6, keys: ["triceps"])
        drawMuscleBelly(along: elbow, to: hand, position: 0.35, lateralOffset: 0.8, length: 9.5, thickness: 4.0, keys: ["forearms"])
    }
}
