import SwiftUI
import FitnessCore

/// Clean, realistic 2-bone Inverse Kinematics human athlete exercise visualizer.
/// Renders a smooth, recognizable human figure (head, neck, tapered torso, limbs, athletic shoes)
/// alongside accurate gym equipment (Treadmill, Rowing Machine, Barbell + Plates, Flat/Incline Bench,
/// Dumbbells, Kettlebell, Pull-Up Bar, Cable Pulley, Stationary Bike) in both Dark & Light Mode.
struct TrainingDemo: View {
    static let supported: Set<String> = Set(TrainingLibrary.exercises.map(\.id))

    let exerciseID: String
    let movement: TrainingMovement
    var showControls: Bool = true
    var forcedPaused: Bool = false
    var frameless: Bool = false
    var canvasHeight: CGFloat? = nil

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL
    @State private var playing = true
    @State private var freeze: Date?
    @ScaledMetric private var defaultHeight = 220.0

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
        let isDark = colorScheme == .dark

        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                RadialGradient(
                    colors: [Theme.mint.opacity(frameless ? 0.12 : 0.09), Color.clear],
                    center: .center,
                    startRadius: 8,
                    endRadius: frameless ? 185 : 160
                )
                .allowsHitTesting(false)

                TimelineView(.animation(minimumInterval: 1 / 45.0, paused: isPaused)) { time in
                    Canvas { canvas, size in
                        let vw: CGFloat = 230
                        let vh: CGFloat = 156
                        let scale = min(size.width / vw, size.height / vh)
                        canvas.translateBy(x: (size.width - vw * scale) / 2, y: (size.height - vh * scale) / 2)
                        canvas.scaleBy(x: scale, y: scale)

                        let seconds = (freeze ?? time.date).timeIntervalSinceReferenceDate
                        let phase = CGFloat(reduceMotion ? 0.85 : (1 - cos(seconds * .pi / 1.45)) / 2)
                        let cycle = CGFloat(reduceMotion ? 0.5 : (seconds * 1.2).truncatingRemainder(dividingBy: 1.0))
                        drawAthleteScene(in: &canvas, t: phase, cycle: cycle, primaryMuscles: primary, isDark: isDark)
                    }
                }
            }
            .frame(height: canvasHeight ?? defaultHeight)
            .background {
                if !frameless {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Theme.surfaceDeep)
                        .overlay(
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .strokeBorder(Theme.borderSubtle, lineWidth: 1)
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

    // MARK: - 2-Bone Inverse Kinematics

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

    private func spineHead(hip: CGPoint, shoulder: CGPoint, neckLen: CGFloat = 14.5) -> CGPoint {
        let dx = shoulder.x - hip.x
        let dy = shoulder.y - hip.y
        let len = max(0.001, hypot(dx, dy))
        return CGPoint(x: shoulder.x + (dx / len) * neckLen, y: shoulder.y + (dy / len) * neckLen)
    }

    // MARK: - Realistic Human Athlete & Equipment Renderer

    private func drawAthleteScene(in c: inout GraphicsContext, t: CGFloat, cycle: CGFloat, primaryMuscles: Set<String>, isDark: Bool) {
        let thighL: CGFloat = 30
        let shinL: CGFloat = 29
        let torsoL: CGFloat = 35
        let upperArmL: CGFloat = 20.5
        let forearmL: CGFloat = 19.5

        // Warm, natural human silhouette palette (adaptive for Dark & Light Mode)
        let skinFill = isDark ? Color(red: 0.80, green: 0.67, blue: 0.60) : Color(red: 0.72, green: 0.56, blue: 0.48)
        let shirtFill = isDark ? Color(red: 0.25, green: 0.20, blue: 0.18) : Color(red: 0.24, green: 0.18, blue: 0.16)
        let shortsFill = isDark ? Color(red: 0.18, green: 0.15, blue: 0.14) : Color(red: 0.17, green: 0.13, blue: 0.12)
        let farLimbFill = isDark ? Color(red: 0.54, green: 0.44, blue: 0.39) : Color(red: 0.54, green: 0.42, blue: 0.36)
        let shoeFill = isDark ? Color(red: 0.90, green: 0.85, blue: 0.82) : Color(red: 0.18, green: 0.14, blue: 0.13)
        let hairFill = isDark ? Color(red: 0.14, green: 0.10, blue: 0.09) : Color(red: 0.14, green: 0.10, blue: 0.08)
        let equipMetal = isDark ? Color(red: 0.62, green: 0.57, blue: 0.55) : Color(red: 0.38, green: 0.32, blue: 0.30)
        let equipPad = isDark ? Color(red: 0.22, green: 0.18, blue: 0.16) : Color(red: 0.28, green: 0.22, blue: 0.20)
        let equipDark = isDark ? Color(red: 0.14, green: 0.11, blue: 0.10) : Color(red: 0.20, green: 0.15, blue: 0.14)
        let floorColor = isDark ? Color.white.opacity(0.11) : Color(red: 0.43, green: 0.28, blue: 0.23).opacity(0.18)
        let shadowColor = isDark ? Color.black.opacity(0.35) : Color(red: 0.35, green: 0.22, blue: 0.18).opacity(0.14)
        let activePulse = 0.42 + 0.45 * Double(t)
        let muscleGlow = Theme.mint.opacity(activePulse)

        func isTargeted(_ keys: [String]) -> Bool { keys.contains { primaryMuscles.contains($0) } }
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        func lerp(_ a: CGPoint, _ b: CGPoint, _ f: CGFloat) -> CGPoint {
            CGPoint(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f)
        }
        func pointFrom(_ origin: CGPoint, angleDeg: CGFloat, length: CGFloat) -> CGPoint {
            let rad = angleDeg * .pi / 180
            return CGPoint(x: origin.x + cos(rad) * length, y: origin.y + sin(rad) * length)
        }

        /// Smooth rounded tapered limb (human anatomical feel — zero jagged polygons).
        func drawLimb(from a: CGPoint, to b: CGPoint, startW: CGFloat, endW: CGFloat, fill: Color) {
            let dx = b.x - a.x
            let dy = b.y - a.y
            let len = max(0.001, hypot(dx, dy))
            let nx = -dy / len
            let ny = dx / len
            let sR = startW / 2
            let eR = endW / 2

            var path = Path()
            path.move(to: CGPoint(x: a.x + nx * sR, y: a.y + ny * sR))
            path.addLine(to: CGPoint(x: b.x + nx * eR, y: b.y + ny * eR))
            path.addLine(to: CGPoint(x: b.x - nx * eR, y: b.y - ny * eR))
            path.addLine(to: CGPoint(x: a.x - nx * sR, y: a.y - ny * sR))
            path.closeSubpath()

            c.fill(path, with: .color(fill))
            c.fill(Path(ellipseIn: CGRect(x: a.x - sR, y: a.y - sR, width: startW, height: startW)), with: .color(fill))
            c.fill(Path(ellipseIn: CGRect(x: b.x - eR, y: b.y - eR, width: endW, height: endW)), with: .color(fill))
        }

        /// Soft glowing highlight on active target muscle group.
        func drawTargetHighlight(along a: CGPoint, to b: CGPoint, pos: CGFloat, offset: CGFloat, length: CGFloat, width: CGFloat, keys: [String]) {
            guard isTargeted(keys) else { return }
            let dx = b.x - a.x
            let dy = b.y - a.y
            let angle = atan2(dy, dx)
            let len = max(0.001, hypot(dx, dy))
            let nx = -dy / len
            let ny = dx / len
            let mid = lerp(a, b, pos)
            let center = CGPoint(x: mid.x + nx * offset, y: mid.y + ny * offset)

            c.drawLayer { layer in
                layer.translateBy(x: center.x, y: center.y)
                layer.rotate(by: Angle(radians: Double(angle)))
                let pill = Path(roundedRect: CGRect(x: -length / 2, y: -width / 2, width: length, height: width), cornerRadius: width / 2)
                layer.fill(pill, with: .color(muscleGlow))
            }
        }

        func drawSneaker(ankle: CGPoint, toe: CGPoint, fill: Color) {
            drawLimb(from: ankle, to: toe, startW: 6.4, endW: 5.0, fill: fill)
            // Subtle copper sole accent
            var sole = Path()
            sole.move(to: CGPoint(x: ankle.x - 2, y: ankle.y + 2.8))
            sole.addLine(to: CGPoint(x: toe.x + 2, y: toe.y + 2.2))
            c.stroke(sole, with: .color(Theme.mint.opacity(0.75)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
        }

        func drawHumanHead(center: CGPoint, facingRight: Bool) {
            let r: CGFloat = 8.4
            let headRect = CGRect(x: center.x - r * 0.92, y: center.y - r, width: r * 1.84, height: r * 2.0)
            c.fill(Path(ellipseIn: headRect), with: .color(skinFill))
            // Natural athletic hair cap on top/back of head
            var hair = Path()
            let dir: CGFloat = facingRight ? 1 : -1
            hair.addArc(center: CGPoint(x: center.x - dir * 0.8, y: center.y - 1.2), radius: r * 0.96, startAngle: .degrees(facingRight ? 155 : -25), endAngle: .degrees(facingRight ? 345 : 205), clockwise: false)
            hair.closeSubpath()
            c.fill(hair, with: .color(hairFill))
        }

        func drawFloor(y: CGFloat = 138) {
            c.fill(Path(ellipseIn: CGRect(x: 42, y: y - 2.5, width: 146, height: 5.5)), with: .color(shadowColor))
            var line = Path(); line.move(to: pt(20, y)); line.addLine(to: pt(210, y))
            c.stroke(line, with: .color(floorColor), lineWidth: 1.0)
        }

        // MARK: Equipment Props

        func drawDumbbell(at p: CGPoint) {
            c.fill(Path(roundedRect: CGRect(x: p.x - 4, y: p.y - 1.6, width: 8, height: 3.2), cornerRadius: 1.2), with: .color(equipMetal))
            c.fill(Path(roundedRect: CGRect(x: p.x - 8.5, y: p.y - 5.2, width: 5.0, height: 10.4), cornerRadius: 2), with: .color(equipDark))
            c.fill(Path(roundedRect: CGRect(x: p.x + 3.5, y: p.y - 5.2, width: 5.0, height: 10.4), cornerRadius: 2), with: .color(equipDark))
            c.stroke(Path(roundedRect: CGRect(x: p.x - 8.5, y: p.y - 5.2, width: 5.0, height: 10.4), cornerRadius: 2), with: .color(Theme.mint.opacity(0.75)), lineWidth: 1.0)
            c.stroke(Path(roundedRect: CGRect(x: p.x + 3.5, y: p.y - 5.2, width: 5.0, height: 10.4), cornerRadius: 2), with: .color(Theme.mint.opacity(0.75)), lineWidth: 1.0)
        }

        func drawBarbell(at p: CGPoint, plateRadius: CGFloat = 12) {
            // Side-view Olympic bumper plate + steel sleeve
            let plateRect = CGRect(x: p.x - plateRadius, y: p.y - plateRadius, width: plateRadius * 2, height: plateRadius * 2)
            c.fill(Path(ellipseIn: plateRect), with: .color(equipDark))
            c.stroke(Path(ellipseIn: plateRect), with: .color(Theme.mint), lineWidth: 2.2)
            let innerR = plateRadius * 0.56
            c.stroke(Path(ellipseIn: CGRect(x: p.x - innerR, y: p.y - innerR, width: innerR * 2, height: innerR * 2)), with: .color(equipMetal.opacity(0.45)), lineWidth: 1.0)
            c.fill(Path(ellipseIn: CGRect(x: p.x - 3.6, y: p.y - 3.6, width: 7.2, height: 7.2)), with: .color(equipMetal))
        }

        func drawKettlebell(at p: CGPoint) {
            c.stroke(Path(ellipseIn: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 7)), with: .color(equipMetal), lineWidth: 2.2)
            c.fill(Path(ellipseIn: CGRect(x: p.x - 6.5, y: p.y + 1, width: 13, height: 13)), with: .color(equipDark))
            c.stroke(Path(ellipseIn: CGRect(x: p.x - 6.5, y: p.y + 1, width: 13, height: 13)), with: .color(Theme.mint.opacity(0.8)), lineWidth: 1.2)
        }

        func drawFlatBench(x1: CGFloat, x2: CGFloat, y: CGFloat, withRack: Bool = false) {
            // Bench uprights / rack posts for barbell bench press
            if withRack {
                var rack = Path()
                rack.move(to: pt(x1 + 14, y - 34)); rack.addLine(to: pt(x1 + 14, 138))
                rack.move(to: pt(x1 + 10, y - 30)); rack.addLine(to: pt(x1 + 18, y - 30))
                c.stroke(rack, with: .color(equipMetal.opacity(0.7)), style: StrokeStyle(lineWidth: 2.8, lineCap: .round))
            }
            // Frame & legs
            var legs = Path()
            legs.move(to: pt(x1 + 10, y + 7)); legs.addLine(to: pt(x1 + 6, 138))
            legs.move(to: pt(x2 - 10, y + 7)); legs.addLine(to: pt(x2 - 6, 138))
            legs.move(to: pt(x1 + 8, y + 18)); legs.addLine(to: pt(x2 - 8, y + 18))
            c.stroke(legs, with: .color(equipMetal), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
            // Padded cushion
            let pad = Path(roundedRect: CGRect(x: x1, y: y, width: x2 - x1, height: 7.5), cornerRadius: 3)
            c.fill(pad, with: .color(equipPad))
            c.stroke(pad, with: .color(Theme.border), lineWidth: 0.9)
        }

        func drawInclineBench(seatX: CGFloat, y: CGFloat) {
            // Support legs
            var legs = Path()
            legs.move(to: pt(seatX - 24, y - 10)); legs.addLine(to: pt(seatX - 28, 138))
            legs.move(to: pt(seatX + 20, y + 4)); legs.addLine(to: pt(seatX + 24, 138))
            c.stroke(legs, with: .color(equipMetal), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
            // Seat pad
            c.fill(Path(roundedRect: CGRect(x: seatX - 4, y: y, width: 32, height: 7), cornerRadius: 3), with: .color(equipPad))
            // Angled backrest pad
            drawLimb(from: pt(seatX - 2, y + 2), to: pt(seatX - 30, y - 28), startW: 7.5, endW: 7.5, fill: equipPad)
        }

        func drawTreadmill(cycle: CGFloat, incline: Bool) {
            let deckY: CGFloat = 128
            let tilt: CGFloat = incline ? 9 : 0
            // Base frame & running deck
            var deck = Path()
            deck.move(to: pt(48, deckY))
            deck.addLine(to: pt(168, deckY - tilt))
            c.stroke(deck, with: .color(equipDark), style: StrokeStyle(lineWidth: 8, lineCap: .round))
            c.stroke(deck, with: .color(equipMetal.opacity(0.6)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))

            // Animated belt ticks moving backward
            for i in 0..<5 {
                let frac = (CGFloat(i) / 5.0 - cycle).truncatingRemainder(dividingBy: 1.0)
                let norm = frac < 0 ? frac + 1 : frac
                let bx = 54 + norm * 106
                let by = deckY - norm * tilt
                c.fill(Path(ellipseIn: CGRect(x: bx - 1.5, y: by - 1.5, width: 3, height: 3)), with: .color(Theme.mint.opacity(0.75)))
            }

            // Motor hood, upright mast, console & handrail
            c.fill(Path(roundedRect: CGRect(x: 156, y: deckY - tilt - 11, width: 22, height: 14), cornerRadius: 4), with: .color(equipPad))
            var mast = Path()
            mast.move(to: pt(164, deckY - tilt - 8))
            mast.addLine(to: pt(154, 62))
            mast.move(to: pt(156, 78))
            mast.addLine(to: pt(136, 82))
            c.stroke(mast, with: .color(equipMetal), style: StrokeStyle(lineWidth: 3.6, lineCap: .round))
            // Console display
            var console = Path()
            console.move(to: pt(146, 56))
            console.addLine(to: pt(164, 64))
            c.stroke(console, with: .color(Theme.mint), style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
        }

        func drawRower(seatX: CGFloat, handle: CGPoint, cycle: CGFloat) {
            let railY: CGFloat = 114
            // Rear & front stabilizer legs
            var frame = Path()
            frame.move(to: pt(44, railY)); frame.addLine(to: pt(40, 138))
            frame.move(to: pt(148, railY)); frame.addLine(to: pt(152, 138))
            frame.move(to: pt(154, railY)); frame.addLine(to: pt(178, 92))
            c.stroke(frame, with: .color(equipMetal), style: StrokeStyle(lineWidth: 3.0, lineCap: .round))

            // Monorail slide track
            var rail = Path()
            rail.move(to: pt(42, railY)); rail.addLine(to: pt(156, railY))
            c.stroke(rail, with: .color(equipMetal), style: StrokeStyle(lineWidth: 4.2, lineCap: .round))

            // Sliding seat under athlete's hips
            c.fill(Path(roundedRect: CGRect(x: seatX - 9, y: railY - 6, width: 18, height: 6), cornerRadius: 2.5), with: .color(equipPad))

            // Foot stretchers
            var footPlate = Path()
            footPlate.move(to: pt(140, railY - 2)); footPlate.addLine(to: pt(150, railY - 18))
            c.stroke(footPlate, with: .color(equipPad), style: StrokeStyle(lineWidth: 4.0, lineCap: .round))

            // Flywheel fan cage
            let wheelCenter = pt(178, 92)
            let wheelRect = CGRect(x: wheelCenter.x - 16, y: wheelCenter.y - 16, width: 32, height: 32)
            c.fill(Path(ellipseIn: wheelRect), with: .color(equipDark))
            c.stroke(Path(ellipseIn: wheelRect), with: .color(Theme.mint), lineWidth: 2.2)
            let spokeAngle = cycle * .pi * 4
            var spokes = Path()
            for k in 0..<3 {
                let a = spokeAngle + CGFloat(k) * (.pi / 3)
                spokes.move(to: CGPoint(x: wheelCenter.x - cos(a) * 12, y: wheelCenter.y - sin(a) * 12))
                spokes.addLine(to: CGPoint(x: wheelCenter.x + cos(a) * 12, y: wheelCenter.y + sin(a) * 12))
            }
            c.stroke(spokes, with: .color(equipMetal.opacity(0.6)), lineWidth: 1.2)

            // Taut rowing chain from flywheel to hands
            var chain = Path()
            chain.move(to: pt(164, 92))
            chain.addLine(to: handle)
            c.stroke(chain, with: .color(Theme.mint.opacity(0.85)), lineWidth: 1.8)
            c.fill(Path(roundedRect: CGRect(x: handle.x - 2, y: handle.y - 5, width: 4, height: 10), cornerRadius: 2), with: .color(equipMetal))
        }

        drawFloor()

        let id = exerciseID.lowercased()
        let exName = (exercise?.name ?? "").lowercased()
        let hasBarbell = exercise?.equipment.contains(.barbell) == true || exName.contains("barbell")
        let hasDumbbell = exercise?.equipment.contains(.dumbbells) == true || exName.contains("dumbbell")
        let hasKettlebell = exercise?.equipment.contains(.kettlebell) == true || exName.contains("kettlebell")
        let hasBench = exercise?.equipment.contains(.bench) == true || exName.contains("bench")
        let hasPullup = exercise?.equipment.contains(.pullupBar) == true
        let isRower = exercise?.equipment.contains(.rower) == true || id.contains("rower") || exName.contains("rowing machine") || exName.contains("erg")
        let isTreadmill = exercise?.equipment.contains(.treadmill) == true || id.contains("treadmill") || exName.contains("treadmill")
        let isIncline = id.contains("incline") || exName.contains("incline")
        let isJump = id.contains("jump") || exName.contains("jump")

        var ankle, foot, knee, hip, shoulder, elbow, hand, head: CGPoint
        var backKnee: CGPoint? = nil
        var backAnkle: CGPoint? = nil
        var backElbow: CGPoint? = nil
        var backHand: CGPoint? = nil
        var facingRight = true
        var drawPropAfterArm: (() -> Void)? = nil

        if isRower {
            // Authentic Seated Rowing Machine Stroke (catch -> drive -> finish)
            let seatX: CGFloat = 114 - 44 * t
            hip = pt(seatX, 106)
            let torsoAngle: CGFloat = -66 - 46 * t // leans forward at catch, leans back at finish
            shoulder = pointFrom(hip, angleDeg: torsoAngle, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
            ankle = pt(145, 106)
            foot = pt(151, 98)
            knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
            // Handle stays extended until legs finish, then pulls cleanly to lower ribs
            let pullPhase = max(0, (t - 0.35) / 0.65)
            hand = pt(shoulder.x + 34 - 22 * pullPhase, shoulder.y + 18 - 4 * pullPhase)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
            drawRower(seatX: seatX, handle: hand, cycle: cycle)

        } else if isTreadmill {
            // Authentic Treadmill Walk / Run on Moving Deck
            let inclineWalk = movement == .walk || isIncline
            drawTreadmill(cycle: cycle, incline: inclineWalk)
            let deckY: CGFloat = inclineWalk ? 120 : 124
            let stride = sin(cycle * .pi * 2)
            let strideLen: CGFloat = inclineWalk ? 18 : 24
            hip = pt(106, deckY - 56 - abs(stride) * (inclineWalk ? 2 : 5))
            shoulder = pointFrom(hip, angleDeg: inclineWalk ? -82 : -76, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
            ankle = pt(106 + strideLen * stride, deckY - max(0, -stride) * (inclineWalk ? 5 : 11))
            foot = pt(ankle.x + 10, ankle.y + 2)
            knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
            let bAnk = pt(106 - strideLen * stride, deckY - max(0, stride) * (inclineWalk ? 5 : 11))
            backAnkle = bAnk
            backKnee = solveIK2Bone(root: hip, target: bAnk, len1: thighL, len2: shinL, bendSign: -1)
            hand = pt(shoulder.x + 12 - 15 * stride, shoulder.y + 22 - stride * 7)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
            let bHand = pt(shoulder.x + 12 + 15 * stride, shoulder.y + 22 + stride * 7)
            backHand = bHand
            backElbow = solveIK2Bone(root: shoulder, target: bHand, len1: upperArmL, len2: forearmL, bendSign: 1)

        } else if isJump {
            // Explosive Jump Squat: deep squat -> airborne vertical jump with arms swinging!
            let squatPhase = max(0, 1 - t * 2.0) // 1 at bottom of squat, 0 at takeoff
            let airPhase = max(0, (t - 0.5) * 2.0) // 0 at takeoff, 1 at peak height
            let airLift = 22 * sin(airPhase * .pi / 2)
            ankle = pt(115, 132 - airLift)
            foot = pt(127, 135 - airLift * 0.85)
            hip = pt(112 - 18 * squatPhase, 76 + 24 * squatPhase - airLift)
            knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
            shoulder = pointFrom(hip, angleDeg: -88 + 20 * squatPhase, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
            hand = pt(shoulder.x + 16 * squatPhase - 6 * airPhase, shoulder.y + 18 - 28 * airPhase)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)

        } else if id.contains("leg-extension") || exName.contains("leg extension") {
            drawFlatBench(x1: 74, x2: 124, y: 94)
            hip = pt(96, 89)
            shoulder = pointFrom(hip, angleDeg: -96, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
            knee = pt(125, 89)
            ankle = pointFrom(knee, angleDeg: 88 - 84 * t, length: shinL)
            foot = pointFrom(ankle, angleDeg: (88 - 84 * t) - 70, length: 9)
            hand = pt(98, 95)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)

        } else if id.contains("leg-curl") || exName.contains("leg curl") || exName.contains("hamstring curl") {
            drawFlatBench(x1: 60, x2: 154, y: 104)
            shoulder = pt(140, 99)
            hip = pt(105, 99)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13.5)
            knee = pt(75, 99)
            ankle = pointFrom(knee, angleDeg: 178 - 108 * t, length: shinL)
            foot = pt(ankle.x - 6, ankle.y + 4)
            hand = pt(150, 108)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)

        } else if id.contains("calf") || exName.contains("calf") {
            let lift = 10 * t
            foot = pt(122, 134)
            ankle = pt(112, 130 - lift)
            hip = pt(112, 73 - lift)
            knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
            shoulder = pointFrom(hip, angleDeg: -90, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
            hand = pt(shoulder.x + 2, shoulder.y + upperArmL + forearmL - 4)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
            if hasDumbbell { drawPropAfterArm = { drawDumbbell(at: hand) } }
            else if hasBarbell { drawPropAfterArm = { drawBarbell(at: pt(shoulder.x - 2, shoulder.y - 3), plateRadius: 11) } }

        } else if id.contains("dip") || exName.contains("dip") {
            var bar = Path(); bar.move(to: pt(90, 78)); bar.addLine(to: pt(138, 78))
            c.stroke(bar, with: .color(equipMetal), style: StrokeStyle(lineWidth: 3.6, lineCap: .round))
            let drop = 19 * t
            hand = pt(114, 78)
            shoulder = pt(114, 41 + drop)
            hip = pt(110, shoulder.y + torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13.5)
            knee = pt(112, hip.y + thighL * 0.85)
            ankle = pt(102, min(133, knee.y + shinL * 0.7)); foot = pt(ankle.x + 7, ankle.y + 2)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)

        } else if id.contains("pulldown") || exName.contains("pulldown") {
            drawFlatBench(x1: 88, x2: 128, y: 102)
            var cable = Path(); cable.move(to: pt(116, 10)); cable.addLine(to: pt(116, 22 + 34 * t))
            c.stroke(cable, with: .color(Theme.mint.opacity(0.65)), lineWidth: 1.6)
            hip = pt(106, 97)
            shoulder = pointFrom(hip, angleDeg: -95, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
            knee = pt(134, 97); ankle = pt(134, 130); foot = pt(146, 133)
            hand = pt(116, 22 + 34 * t)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)

        } else if id.contains("seated-cable-row") || exName.contains("cable row") {
            drawFlatBench(x1: 68, x2: 112, y: 106)
            hip = pt(90, 101)
            shoulder = pointFrom(hip, angleDeg: -88, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
            knee = pt(120, 106); ankle = pt(148, 116); foot = pt(154, 106)
            hand = pt(138 - 28 * t, 78)
            var cable = Path(); cable.move(to: pt(198, 78)); cable.addLine(to: hand)
            c.stroke(cable, with: .color(Theme.mint.opacity(0.65)), lineWidth: 1.6)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)

        } else if id.contains("skull") || exName.contains("skull") {
            facingRight = false
            drawFlatBench(x1: 62, x2: 152, y: 104)
            shoulder = pt(94, 99)
            hip = pt(94 + torsoL, 100)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13.5)
            ankle = pt(164, 132); foot = pt(175, 135)
            knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
            elbow = pt(shoulder.x, shoulder.y - upperArmL)
            hand = pointFrom(elbow, angleDeg: -90 - 102 * t, length: forearmL)
            drawPropAfterArm = { hasBarbell ? drawBarbell(at: hand, plateRadius: 8) : drawDumbbell(at: hand) }

        } else if id.contains("crunch") || id.contains("vup") || id.contains("sit-up") || exName.contains("crunch") {
            hip = pt(116, 131)
            ankle = pt(160, 131); foot = pt(172, 134)
            knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
            shoulder = pointFrom(hip, angleDeg: -172 + 44 * t, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13.5)
            hand = pt(shoulder.x + 14, shoulder.y - 6)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)

        } else {
            switch movement {
            case .squat:
                let d = id.contains("wall-sit") ? 0.92 + 0.03 * t : t
                if id.contains("wall-sit") {
                    var wall = Path(); wall.move(to: pt(78, 20)); wall.addLine(to: pt(78, 138))
                    c.stroke(wall, with: .color(equipMetal), lineWidth: 3.0)
                }
                ankle = pt(116, 132); foot = pt(129, 135)
                hip = pt(112 - 22 * d, 76 + 26 * d)
                knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
                let torsoTilt: CGFloat = id.contains("wall-sit") ? -90 : (-88 + 20 * d)
                shoulder = pointFrom(hip, angleDeg: torsoTilt, length: torsoL)
                head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
                if hasBarbell {
                    hand = pt(shoulder.x - 3, shoulder.y - 2)
                    elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
                    drawPropAfterArm = { drawBarbell(at: hand, plateRadius: 12) }
                } else if hasDumbbell || hasKettlebell {
                    hand = pt(shoulder.x + 14, shoulder.y + 8)
                    elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
                    drawPropAfterArm = { hasKettlebell ? drawKettlebell(at: hand) : drawDumbbell(at: hand) }
                } else {
                    hand = pt(shoulder.x + 26 * d + 8, shoulder.y + 18 - 18 * d)
                    elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
                }

            case .lunge:
                let d = t
                ankle = pt(138, 132); foot = pt(151, 135)
                hip = pt(110, 76 + 24 * d)
                knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
                let bAnkle = pt(78, 130)
                backAnkle = bAnkle
                backKnee = solveIK2Bone(root: hip, target: bAnkle, len1: thighL, len2: shinL, bendSign: -1)
                shoulder = pointFrom(hip, angleDeg: -86 + 6 * d, length: torsoL)
                head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
                if hasBarbell {
                    hand = pt(shoulder.x - 2, shoulder.y - 2)
                    elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
                    drawPropAfterArm = { drawBarbell(at: hand, plateRadius: 11) }
                } else {
                    hand = pt(shoulder.x + 2, shoulder.y + upperArmL + forearmL - 4)
                    elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
                    if hasDumbbell { drawPropAfterArm = { drawDumbbell(at: hand) } }
                }

            case .hinge:
                if id.contains("bridge") || id.contains("thrust") {
                    facingRight = false
                    if hasBench { drawFlatBench(x1: 52, x2: 92, y: 100) }
                    ankle = pt(160, 132); foot = pt(172, 135)
                    shoulder = pt(82, hasBench ? 97 : 128)
                    hip = pt(118, (hasBench ? 118 : 130) - 24 * t)
                    knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
                    head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13.5)
                    hand = pt(hip.x, hip.y - 3)
                    elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: -1)
                    if hasBarbell { drawPropAfterArm = { drawBarbell(at: hand, plateRadius: 11) } }
                } else {
                    let d = t
                    ankle = pt(112, 132); foot = pt(125, 135)
                    hip = pt(108 - 16 * d, 76 + 5 * d)
                    knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
                    shoulder = pointFrom(hip, angleDeg: -86 + 64 * d, length: torsoL)
                    head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
                    hand = pt(shoulder.x + 2, min(126, shoulder.y + upperArmL + forearmL - 3))
                    elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
                    if hasBarbell { drawPropAfterArm = { drawBarbell(at: hand, plateRadius: 12) } }
                    else if hasKettlebell { drawPropAfterArm = { drawKettlebell(at: hand) } }
                    else if hasDumbbell { drawPropAfterArm = { drawDumbbell(at: hand) } }
                }

            case .push:
                if isIncline && (hasBench || hasBarbell || hasDumbbell) {
                    // Angled Incline Bench Press (Barbell or Dumbbells)
                    drawInclineBench(seatX: 112, y: 104)
                    hip = pt(116, 100)
                    shoulder = pointFrom(hip, angleDeg: -135, length: torsoL)
                    head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13.5)
                    ankle = pt(148, 132); foot = pt(160, 135)
                    knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
                    hand = pt(shoulder.x + 10 + 4 * t, shoulder.y - 10 - 26 * t)
                    elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
                    drawPropAfterArm = { hasBarbell ? drawBarbell(at: hand, plateRadius: 11) : drawDumbbell(at: hand) }
                } else if hasBench || id.contains("floor-press") {
                    facingRight = false
                    let benchY: CGFloat = hasBench ? 104 : 130
                    if hasBench { drawFlatBench(x1: 62, x2: 152, y: benchY, withRack: hasBarbell) }
                    shoulder = pt(94, benchY - 4)
                    hip = pt(94 + torsoL, benchY - 3)
                    head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13.5)
                    ankle = pt(162, 132); foot = pt(173, 135)
                    knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
                    hand = pt(96, benchY - 16 - 26 * t)
                    elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: -1)
                    drawPropAfterArm = { hasBarbell ? drawBarbell(at: hand, plateRadius: 12) : drawDumbbell(at: hand) }
                } else {
                    let bodyAngleDeg: CGFloat = -24 + 17 * t
                    ankle = pt(58, 132); foot = pt(54, 135)
                    knee = pointFrom(ankle, angleDeg: bodyAngleDeg, length: shinL)
                    hip = pointFrom(knee, angleDeg: bodyAngleDeg, length: thighL)
                    shoulder = pointFrom(hip, angleDeg: bodyAngleDeg, length: torsoL)
                    head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
                    hand = pt(150, 134)
                    elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
                }

            case .pull:
                if hasPullup || id.contains("pullup") || id.contains("chinup") {
                    var bar = Path(); bar.move(to: pt(64, 18)); bar.addLine(to: pt(164, 18))
                    c.stroke(bar, with: .color(equipMetal), style: StrokeStyle(lineWidth: 3.8, lineCap: .round))
                    hand = pt(114, 20)
                    let shoulderY: CGFloat = 58 - 24 * t
                    shoulder = pt(114, shoulderY)
                    hip = pt(114, shoulderY + torsoL)
                    head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13.5)
                    knee = pt(116, hip.y + thighL * 0.85)
                    ankle = pt(110, min(133, knee.y + shinL * 0.72)); foot = pt(ankle.x + 8, ankle.y + 2)
                    elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: -1)
                } else {
                    ankle = pt(100, 132); foot = pt(113, 135)
                    hip = pt(94, 78)
                    knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
                    shoulder = pointFrom(hip, angleDeg: -34, length: torsoL)
                    head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
                    hand = pt(shoulder.x + 6 - 18 * t, shoulder.y + 34 - 22 * t)
                    elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
                    if hasBarbell { drawPropAfterArm = { drawBarbell(at: hand, plateRadius: 11) } }
                    else if hasDumbbell { drawPropAfterArm = { drawDumbbell(at: hand) } }
                }

            case .overhead:
                ankle = pt(112, 132); foot = pt(125, 135)
                hip = pt(112, 74)
                knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
                shoulder = pointFrom(hip, angleDeg: -90, length: torsoL)
                head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
                hand = pt(shoulder.x + 6 - 4 * t, shoulder.y - 6 - 29 * t)
                elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: -1)
                if hasBarbell { drawPropAfterArm = { drawBarbell(at: hand, plateRadius: 10) } }
                else if hasDumbbell { drawPropAfterArm = { drawDumbbell(at: hand) } }

            case .isolation:
                ankle = pt(112, 132); foot = pt(125, 135)
                hip = pt(112, 74)
                knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
                shoulder = pointFrom(hip, angleDeg: -90, length: torsoL)
                head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
                if id.contains("lateral") || id.contains("fly") {
                    hand = pointFrom(shoulder, angleDeg: 78 - 76 * t, length: upperArmL + forearmL - 4)
                    elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
                } else if id.contains("tricep") || id.contains("pressdown") {
                    elbow = pt(shoulder.x + 4, shoulder.y + upperArmL)
                    hand = pointFrom(elbow, angleDeg: -50 + 135 * t, length: forearmL)
                } else {
                    elbow = pt(shoulder.x + 2, shoulder.y + upperArmL)
                    hand = pointFrom(elbow, angleDeg: 82 - 140 * t, length: forearmL)
                }
                drawPropAfterArm = { hasBarbell ? drawBarbell(at: hand, plateRadius: 8.5) : drawDumbbell(at: hand) }

            case .core:
                if id.contains("hanging") {
                    var bar = Path(); bar.move(to: pt(64, 18)); bar.addLine(to: pt(164, 18))
                    c.stroke(bar, with: .color(equipMetal), style: StrokeStyle(lineWidth: 3.8, lineCap: .round))
                    hand = pt(108, 20); elbow = pt(108, 20 + forearmL); shoulder = pt(108, 20 + forearmL + upperArmL)
                    hip = pt(108, shoulder.y + torsoL)
                    head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13.5)
                    knee = pointFrom(hip, angleDeg: 85 - 78 * t, length: thighL)
                    ankle = pointFrom(knee, angleDeg: 90 - 45 * t, length: shinL)
                    foot = pt(ankle.x + 8, ankle.y + 2)
                } else {
                    let bodyAngle: CGFloat = -13 - 2 * t
                    ankle = pt(56, 132); foot = pt(52, 135)
                    knee = pointFrom(ankle, angleDeg: bodyAngle, length: shinL)
                    hip = pointFrom(knee, angleDeg: bodyAngle, length: thighL)
                    shoulder = pointFrom(hip, angleDeg: bodyAngle, length: torsoL)
                    head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
                    elbow = pt(shoulder.x - 2, 132)
                    hand = pt(elbow.x + forearmL - 2, 134)
                }

            case .walk, .run, .cycle, .sport:
                let stride = sin(cycle * .pi * 2)
                hip = pt(114, 76 - abs(stride) * 3.5)
                shoulder = pointFrom(hip, angleDeg: -82, length: torsoL)
                head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
                ankle = pt(114 + 24 * stride, 131 - max(0, -stride) * 9)
                foot = pt(ankle.x + 10, ankle.y + 3)
                knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
                let bAnk = pt(114 - 24 * stride, 131 - max(0, stride) * 9)
                backAnkle = bAnk
                backKnee = solveIK2Bone(root: hip, target: bAnk, len1: thighL, len2: shinL, bendSign: -1)
                hand = pt(shoulder.x + 10 - 16 * stride, shoulder.y + 24 - stride * 8)
                elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)

            case .mobility:
                ankle = pt(114, 132); foot = pt(127, 135)
                hip = pt(112, 74)
                knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
                shoulder = pointFrom(hip, angleDeg: -90 + 18 * t, length: torsoL)
                head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
                hand = pointFrom(shoulder, angleDeg: -35 - 40 * t, length: upperArmL + forearmL - 3)
                elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
            }
        }

        // 1. Far-side limbs (subtle depth separation)
        if let be = backElbow, let bh = backHand {
            drawLimb(from: shoulder, to: be, startW: 8.4, endW: 6.6, fill: farLimbFill)
            drawLimb(from: be, to: bh, startW: 6.2, endW: 4.8, fill: farLimbFill)
        }
        if let bk = backKnee, let ba = backAnkle {
            drawLimb(from: hip, to: bk, startW: 12.2, endW: 8.8, fill: shortsFill.opacity(0.85))
            drawLimb(from: bk, to: ba, startW: 8.2, endW: 5.8, fill: farLimbFill)
            drawSneaker(ankle: ba, toe: pt(ba.x + 9, ba.y + 2.5), fill: shoeFill.opacity(0.75))
        }

        // 2. Near Leg (athletic shorts on upper thigh, natural skin lower leg, crisp sneaker)
        let midThigh = lerp(hip, knee, 0.58)
        drawLimb(from: hip, to: midThigh, startW: 14.5, endW: 11.4, fill: shortsFill)
        drawLimb(from: midThigh, to: knee, startW: 10.6, endW: 8.8, fill: skinFill)
        drawLimb(from: knee, to: ankle, startW: 8.8, endW: 5.8, fill: skinFill)
        drawSneaker(ankle: ankle, toe: foot, fill: shoeFill)

        drawTargetHighlight(along: hip, to: knee, pos: 0.18, offset: -3.2, length: 11, width: 6.8, keys: ["glutes"])
        drawTargetHighlight(along: hip, to: knee, pos: 0.50, offset: 2.8, length: 17, width: 5.8, keys: ["quadriceps"])
        drawTargetHighlight(along: hip, to: knee, pos: 0.52, offset: -2.8, length: 15, width: 5.0, keys: ["hamstrings"])
        drawTargetHighlight(along: knee, to: ankle, pos: 0.36, offset: -2.2, length: 13, width: 4.6, keys: ["calves"])

        // 3. Athletic Torso (clean fitted top + active muscle glow)
        drawLimb(from: shoulder, to: hip, startW: 17.5, endW: 13.0, fill: shirtFill)
        drawTargetHighlight(along: shoulder, to: hip, pos: 0.24, offset: 3.4, length: 13, width: 6.4, keys: ["chest"])
        drawTargetHighlight(along: shoulder, to: hip, pos: 0.30, offset: -3.6, length: 16, width: 6.0, keys: ["lats", "upperBack", "spinalErectors", "traps"])
        drawTargetHighlight(along: shoulder, to: hip, pos: 0.66, offset: 2.6, length: 14, width: 5.2, keys: ["abdominals", "obliques", "hipFlexors"])

        // 4. Natural Neck & Smooth Human Head
        drawLimb(from: shoulder, to: lerp(shoulder, head, 0.58), startW: 6.2, endW: 5.2, fill: skinFill)
        drawHumanHead(center: head, facingRight: facingRight)

        // 5. Near Arm (short sleeve + skin forearm + rounded hand)
        let sleeveEnd = lerp(shoulder, elbow, 0.42)
        drawLimb(from: shoulder, to: sleeveEnd, startW: 9.8, endW: 8.2, fill: shirtFill)
        drawLimb(from: sleeveEnd, to: elbow, startW: 7.8, endW: 6.8, fill: skinFill)
        drawLimb(from: elbow, to: hand, startW: 6.6, endW: 4.8, fill: skinFill)
        c.fill(Path(ellipseIn: CGRect(x: hand.x - 3.0, y: hand.y - 3.0, width: 6.0, height: 6.0)), with: .color(skinFill))

        drawTargetHighlight(along: shoulder, to: elbow, pos: 0.14, offset: 0, length: 8.5, width: 7.5, keys: ["frontDelts", "sideDelts", "rearDelts"])
        drawTargetHighlight(along: shoulder, to: elbow, pos: 0.52, offset: 1.8, length: 10, width: 4.2, keys: ["biceps"])
        drawTargetHighlight(along: shoulder, to: elbow, pos: 0.52, offset: -1.8, length: 10, width: 4.2, keys: ["triceps"])
        drawTargetHighlight(along: elbow, to: hand, pos: 0.36, offset: 0.6, length: 9, width: 3.6, keys: ["forearms"])

        // 6. Equipment held in hands (drawn cleanly over grip!)
        drawPropAfterArm?()
    }
}
