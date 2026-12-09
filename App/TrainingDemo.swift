import SwiftUI
import FitnessCore

/// High-craft 2-bone Inverse Kinematics human athlete exercise visualizer.
/// Features 35+ exercise-matched poses, 3D depth-layered two-arm/two-leg human anatomy,
/// realistic lifting-tempo easing, subtle motion-path guides, and accurate gym equipment
/// (Treadmill, Rowing Machine, Stationary Bike, Barbell + Plates + Rack, Flat/Incline Bench,
/// Dumbbells, Kettlebell, Plyo Box/Step, Pull-Up Bar, Dip Bars, Cable Stack, Wall, Mat).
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
    @ScaledMetric private var defaultHeight = 225.0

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

    /// Realistic lifting tempo curve: smooth eccentric -> brief stretch pause -> crisp concentric -> brief lockout pause.
    private func liftingTempo(_ raw: CGFloat) -> CGFloat {
        // raw in 0...1 over one full rep cycle (3.0s)
        if raw < 0.44 {
            // Controlled lowering (0 -> 1)
            let u = raw / 0.44
            return (1 - cos(u * .pi)) / 2
        } else if raw < 0.56 {
            // Brief stretch pause at bottom
            return 1.0
        } else if raw < 0.88 {
            // Crisp concentric drive (1 -> 0)
            let u = (raw - 0.56) / 0.32
            return (1 + cos(u * .pi)) / 2
        } else {
            // Brief lockout pause at top
            return 0.0
        }
    }

    var body: some View {
        let isPaused = reduceMotion || !playing || forcedPaused
        let primary = exercise?.primaryMuscles ?? []
        let isDark = colorScheme == .dark

        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                RadialGradient(
                    colors: [Theme.mint.opacity(frameless ? 0.11 : 0.08), Color.clear],
                    center: .center,
                    startRadius: 10,
                    endRadius: frameless ? 190 : 165
                )
                .allowsHitTesting(false)

                TimelineView(.animation(minimumInterval: 1 / 45.0, paused: isPaused)) { time in
                    Canvas { canvas, size in
                        let vw: CGFloat = 236
                        let vh: CGFloat = 158
                        let scale = min(size.width / vw, size.height / vh)
                        canvas.translateBy(x: (size.width - vw * scale) / 2, y: (size.height - vh * scale) / 2)
                        canvas.scaleBy(x: scale, y: scale)

                        let seconds = (freeze ?? time.date).timeIntervalSinceReferenceDate
                        let rawRep = CGFloat((seconds / 2.9).truncatingRemainder(dividingBy: 1.0))
                        let normRep = rawRep < 0 ? rawRep + 1 : rawRep
                        let phase = reduceMotion ? 0.82 : liftingTempo(normRep)
                        let rawCycle = CGFloat((seconds * 1.18).truncatingRemainder(dividingBy: 1.0))
                        let cycle = reduceMotion ? 0.45 : (rawCycle < 0 ? rawCycle + 1 : rawCycle)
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

    // MARK: - Realistic 3D-Layered Human Athlete & Equipment Renderer

    private func drawAthleteScene(in c: inout GraphicsContext, t: CGFloat, cycle: CGFloat, primaryMuscles: Set<String>, isDark: Bool) {
        let thighL: CGFloat = 30
        let shinL: CGFloat = 29
        let torsoL: CGFloat = 35
        let upperArmL: CGFloat = 20.5
        let forearmL: CGFloat = 19.5

        // Warm, realistic athletic human palette (adaptive for Dark & Light Mode)
        let skinFill = isDark ? Color(red: 0.82, green: 0.68, blue: 0.60) : Color(red: 0.74, green: 0.58, blue: 0.49)
        let farSkinFill = isDark ? Color(red: 0.54, green: 0.43, blue: 0.38) : Color(red: 0.54, green: 0.41, blue: 0.35)
        let shirtFill = isDark ? Color(red: 0.28, green: 0.22, blue: 0.20) : Color(red: 0.25, green: 0.19, blue: 0.17)
        let farShirtFill = isDark ? Color(red: 0.19, green: 0.15, blue: 0.14) : Color(red: 0.18, green: 0.13, blue: 0.12)
        let shortsFill = isDark ? Color(red: 0.18, green: 0.14, blue: 0.13) : Color(red: 0.17, green: 0.13, blue: 0.12)
        let shoeFill = isDark ? Color(red: 0.92, green: 0.88, blue: 0.85) : Color(red: 0.18, green: 0.14, blue: 0.13)
        let hairFill = isDark ? Color(red: 0.13, green: 0.09, blue: 0.08) : Color(red: 0.14, green: 0.10, blue: 0.08)
        let equipMetal = isDark ? Color(red: 0.64, green: 0.59, blue: 0.56) : Color(red: 0.38, green: 0.32, blue: 0.29)
        let equipPad = isDark ? Color(red: 0.23, green: 0.18, blue: 0.16) : Color(red: 0.29, green: 0.22, blue: 0.20)
        let equipDark = isDark ? Color(red: 0.13, green: 0.10, blue: 0.09) : Color(red: 0.20, green: 0.15, blue: 0.14)
        let floorColor = isDark ? Color.white.opacity(0.11) : Color(red: 0.43, green: 0.28, blue: 0.23).opacity(0.18)
        let shadowColor = isDark ? Color.black.opacity(0.36) : Color(red: 0.35, green: 0.22, blue: 0.18).opacity(0.14)
        let activePulse = 0.42 + 0.46 * Double(t)
        let muscleGlow = Theme.mint.opacity(activePulse)

        func isTargeted(_ keys: [String]) -> Bool { keys.contains { primaryMuscles.contains($0) } }
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        func offset(_ p: CGPoint, _ dx: CGFloat, _ dy: CGFloat) -> CGPoint { CGPoint(x: p.x + dx, y: p.y + dy) }
        func lerp(_ a: CGPoint, _ b: CGPoint, _ f: CGFloat) -> CGPoint {
            CGPoint(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f)
        }
        func pointFrom(_ origin: CGPoint, angleDeg: CGFloat, length: CGFloat) -> CGPoint {
            let rad = angleDeg * .pi / 180
            return CGPoint(x: origin.x + cos(rad) * length, y: origin.y + sin(rad) * length)
        }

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

        func drawMotionGuide(from a: CGPoint, to b: CGPoint) {
            var guide = Path()
            guide.move(to: a)
            guide.addLine(to: b)
            c.stroke(guide, with: .color(Theme.mint.opacity(0.32)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [3.5, 4]))
            c.fill(Path(ellipseIn: CGRect(x: a.x - 2, y: a.y - 2, width: 4, height: 4)), with: .color(Theme.mint.opacity(0.45)))
            c.fill(Path(ellipseIn: CGRect(x: b.x - 2, y: b.y - 2, width: 4, height: 4)), with: .color(Theme.mint.opacity(0.45)))
        }

        func drawTargetHighlight(along a: CGPoint, to b: CGPoint, pos: CGFloat, offset lat: CGFloat, length: CGFloat, width: CGFloat, keys: [String]) {
            guard isTargeted(keys) else { return }
            let dx = b.x - a.x
            let dy = b.y - a.y
            let angle = atan2(dy, dx)
            let len = max(0.001, hypot(dx, dy))
            let nx = -dy / len
            let ny = dx / len
            let mid = lerp(a, b, pos)
            let center = CGPoint(x: mid.x + nx * lat, y: mid.y + ny * lat)

            c.drawLayer { layer in
                layer.translateBy(x: center.x, y: center.y)
                layer.rotate(by: Angle(radians: Double(angle)))
                let pill = Path(roundedRect: CGRect(x: -length / 2, y: -width / 2, width: length, height: width), cornerRadius: width / 2)
                layer.fill(pill, with: .color(muscleGlow))
            }
        }

        func drawSneaker(ankle: CGPoint, toe: CGPoint, fill: Color, isFar: Bool = false) {
            drawLimb(from: ankle, to: toe, startW: 6.4, endW: 4.8, fill: fill)
            if !isFar {
                var sole = Path()
                sole.move(to: CGPoint(x: ankle.x - 2, y: ankle.y + 2.8))
                sole.addLine(to: CGPoint(x: toe.x + 2, y: toe.y + 2.2))
                c.stroke(sole, with: .color(Theme.mint.opacity(0.75)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
            }
        }

        func drawHumanHead(center: CGPoint, facingRight: Bool) {
            let r: CGFloat = 8.4
            let dir: CGFloat = facingRight ? 1 : -1
            let headRect = CGRect(x: center.x - r * 0.92, y: center.y - r, width: r * 1.84, height: r * 2.0)
            c.fill(Path(ellipseIn: headRect), with: .color(skinFill))
            // Subtle nose/profile hint so facing direction is unmistakably human
            c.fill(Path(ellipseIn: CGRect(x: center.x + dir * (r * 0.72) - 1.6, y: center.y - 1.2, width: 3.2, height: 3.0)), with: .color(skinFill))
            // Natural athletic hair cap
            var hair = Path()
            hair.addArc(center: CGPoint(x: center.x - dir * 0.8, y: center.y - 1.2), radius: r * 0.96, startAngle: .degrees(facingRight ? 152 : -22), endAngle: .degrees(facingRight ? 348 : 208), clockwise: false)
            hair.closeSubpath()
            c.fill(hair, with: .color(hairFill))
        }

        func drawFloor(y: CGFloat = 140) {
            c.fill(Path(ellipseIn: CGRect(x: 42, y: y - 2.5, width: 152, height: 5.5)), with: .color(shadowColor))
            var line = Path(); line.move(to: pt(18, y)); line.addLine(to: pt(218, y))
            c.stroke(line, with: .color(floorColor), lineWidth: 1.0)
        }

        func drawMat(x1: CGFloat = 46, x2: CGFloat = 190, y: CGFloat = 138) {
            let mat = Path(roundedRect: CGRect(x: x1, y: y - 3, width: x2 - x1, height: 4.5), cornerRadius: 2)
            c.fill(mat, with: .color(Theme.mint.opacity(0.22)))
            c.stroke(mat, with: .color(Theme.mint.opacity(0.45)), lineWidth: 0.7)
        }

        func drawBox(x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat) {
            let rect = CGRect(x: x, y: y, width: w, height: h)
            let box = Path(roundedRect: rect, cornerRadius: 4)
            c.fill(box, with: .color(equipPad))
            c.stroke(box, with: .color(equipMetal.opacity(0.6)), lineWidth: 1.2)
            var topLine = Path(); topLine.move(to: pt(x + 4, y + 4)); topLine.addLine(to: pt(x + w - 4, y + 4))
            c.stroke(topLine, with: .color(Theme.mint.opacity(0.5)), lineWidth: 1.5)
        }

        // MARK: Equipment Props

        func drawDumbbell(at p: CGPoint) {
            c.fill(Path(roundedRect: CGRect(x: p.x - 4, y: p.y - 1.6, width: 8, height: 3.2), cornerRadius: 1.2), with: .color(equipMetal))
            let leftW = Path(roundedRect: CGRect(x: p.x - 8.5, y: p.y - 5.2, width: 5.0, height: 10.4), cornerRadius: 2)
            let rightW = Path(roundedRect: CGRect(x: p.x + 3.5, y: p.y - 5.2, width: 5.0, height: 10.4), cornerRadius: 2)
            c.fill(leftW, with: .color(equipDark)); c.stroke(leftW, with: .color(Theme.mint.opacity(0.8)), lineWidth: 1.0)
            c.fill(rightW, with: .color(equipDark)); c.stroke(rightW, with: .color(Theme.mint.opacity(0.8)), lineWidth: 1.0)
        }

        func drawBarbell(at p: CGPoint, plateRadius: CGFloat = 12) {
            let plateRect = CGRect(x: p.x - plateRadius, y: p.y - plateRadius, width: plateRadius * 2, height: plateRadius * 2)
            c.fill(Path(ellipseIn: plateRect), with: .color(equipDark))
            c.stroke(Path(ellipseIn: plateRect), with: .color(Theme.mint), lineWidth: 2.2)
            let innerR = plateRadius * 0.56
            c.stroke(Path(ellipseIn: CGRect(x: p.x - innerR, y: p.y - innerR, width: innerR * 2, height: innerR * 2)), with: .color(equipMetal.opacity(0.45)), lineWidth: 1.0)
            c.fill(Path(ellipseIn: CGRect(x: p.x - 3.6, y: p.y - 3.6, width: 7.2, height: 7.2)), with: .color(equipMetal))
        }

        func drawKettlebell(at p: CGPoint) {
            c.stroke(Path(ellipseIn: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 7)), with: .color(equipMetal), lineWidth: 2.2)
            let bell = Path(ellipseIn: CGRect(x: p.x - 6.5, y: p.y + 1, width: 13, height: 13))
            c.fill(bell, with: .color(equipDark))
            c.stroke(bell, with: .color(Theme.mint.opacity(0.85)), lineWidth: 1.2)
        }

        func drawFlatBench(x1: CGFloat, x2: CGFloat, y: CGFloat, withRack: Bool = false) {
            if withRack {
                var rack = Path()
                rack.move(to: pt(x1 + 14, y - 34)); rack.addLine(to: pt(x1 + 14, 140))
                rack.move(to: pt(x1 + 10, y - 30)); rack.addLine(to: pt(x1 + 18, y - 30))
                c.stroke(rack, with: .color(equipMetal.opacity(0.75)), style: StrokeStyle(lineWidth: 2.8, lineCap: .round))
            }
            var legs = Path()
            legs.move(to: pt(x1 + 10, y + 7)); legs.addLine(to: pt(x1 + 6, 140))
            legs.move(to: pt(x2 - 10, y + 7)); legs.addLine(to: pt(x2 - 6, 140))
            legs.move(to: pt(x1 + 8, y + 18)); legs.addLine(to: pt(x2 - 8, y + 18))
            c.stroke(legs, with: .color(equipMetal), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
            let pad = Path(roundedRect: CGRect(x: x1, y: y, width: x2 - x1, height: 7.5), cornerRadius: 3)
            c.fill(pad, with: .color(equipPad))
            c.stroke(pad, with: .color(Theme.border), lineWidth: 0.9)
        }

        func drawInclineBench(seatX: CGFloat, y: CGFloat) {
            var legs = Path()
            legs.move(to: pt(seatX - 24, y - 10)); legs.addLine(to: pt(seatX - 28, 140))
            legs.move(to: pt(seatX + 20, y + 4)); legs.addLine(to: pt(seatX + 24, 140))
            c.stroke(legs, with: .color(equipMetal), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
            c.fill(Path(roundedRect: CGRect(x: seatX - 4, y: y, width: 32, height: 7), cornerRadius: 3), with: .color(equipPad))
            drawLimb(from: pt(seatX - 2, y + 2), to: pt(seatX - 30, y - 28), startW: 7.5, endW: 7.5, fill: equipPad)
        }

        func drawTreadmill(cycle: CGFloat, incline: Bool) {
            let deckY: CGFloat = 130
            let tilt: CGFloat = incline ? 9.5 : 0
            var deck = Path()
            deck.move(to: pt(48, deckY))
            deck.addLine(to: pt(170, deckY - tilt))
            c.stroke(deck, with: .color(equipDark), style: StrokeStyle(lineWidth: 8, lineCap: .round))
            c.stroke(deck, with: .color(equipMetal.opacity(0.6)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))

            for i in 0..<5 {
                let frac = (CGFloat(i) / 5.0 - cycle).truncatingRemainder(dividingBy: 1.0)
                let norm = frac < 0 ? frac + 1 : frac
                let bx = 54 + norm * 108
                let by = deckY - norm * tilt
                c.fill(Path(ellipseIn: CGRect(x: bx - 1.5, y: by - 1.5, width: 3, height: 3)), with: .color(Theme.mint.opacity(0.78)))
            }

            c.fill(Path(roundedRect: CGRect(x: 158, y: deckY - tilt - 11, width: 22, height: 14), cornerRadius: 4), with: .color(equipPad))
            var mast = Path()
            mast.move(to: pt(166, deckY - tilt - 8)); mast.addLine(to: pt(156, 62))
            mast.move(to: pt(158, 78)); mast.addLine(to: pt(138, 82))
            c.stroke(mast, with: .color(equipMetal), style: StrokeStyle(lineWidth: 3.6, lineCap: .round))
            var console = Path(); console.move(to: pt(148, 56)); console.addLine(to: pt(166, 64))
            c.stroke(console, with: .color(Theme.mint), style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
        }

        func drawRower(seatX: CGFloat, handle: CGPoint, cycle: CGFloat) {
            let railY: CGFloat = 116
            var frame = Path()
            frame.move(to: pt(44, railY)); frame.addLine(to: pt(40, 140))
            frame.move(to: pt(150, railY)); frame.addLine(to: pt(154, 140))
            frame.move(to: pt(156, railY)); frame.addLine(to: pt(180, 94))
            c.stroke(frame, with: .color(equipMetal), style: StrokeStyle(lineWidth: 3.0, lineCap: .round))

            var rail = Path(); rail.move(to: pt(42, railY)); rail.addLine(to: pt(158, railY))
            c.stroke(rail, with: .color(equipMetal), style: StrokeStyle(lineWidth: 4.2, lineCap: .round))

            c.fill(Path(roundedRect: CGRect(x: seatX - 9, y: railY - 6, width: 18, height: 6), cornerRadius: 2.5), with: .color(equipPad))

            var footPlate = Path(); footPlate.move(to: pt(142, railY - 2)); footPlate.addLine(to: pt(152, railY - 18))
            c.stroke(footPlate, with: .color(equipPad), style: StrokeStyle(lineWidth: 4.0, lineCap: .round))

            let wheelCenter = pt(180, 94)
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

            var chain = Path(); chain.move(to: pt(166, 94)); chain.addLine(to: handle)
            c.stroke(chain, with: .color(Theme.mint.opacity(0.85)), lineWidth: 1.8)
            c.fill(Path(roundedRect: CGRect(x: handle.x - 2, y: handle.y - 5, width: 4, height: 10), cornerRadius: 2), with: .color(equipMetal))
        }

        func drawStationaryBike(pedalAngle: CGFloat) {
            let wheelCenter = pt(158, 114)
            let crankCenter = pt(116, 116)
            // Base & frame
            var frame = Path()
            frame.move(to: pt(76, 138)); frame.addLine(to: pt(174, 138))
            frame.move(to: pt(92, 138)); frame.addLine(to: pt(92, 92)) // seat post
            frame.move(to: pt(92, 118)); frame.addLine(to: pt(158, 114)) // chainstay
            frame.move(to: pt(158, 114)); frame.addLine(to: pt(146, 68)) // handlebar stem
            frame.move(to: pt(146, 68)); frame.addLine(to: pt(134, 68)) // handlebars
            c.stroke(frame, with: .color(equipMetal), style: StrokeStyle(lineWidth: 3.2, lineCap: .round))
            // Seat
            c.fill(Path(roundedRect: CGRect(x: 80, y: 88, width: 22, height: 6), cornerRadius: 3), with: .color(equipPad))
            // Front flywheel
            let wheelRect = CGRect(x: wheelCenter.x - 18, y: wheelCenter.y - 18, width: 36, height: 36)
            c.fill(Path(ellipseIn: wheelRect), with: .color(equipDark))
            c.stroke(Path(ellipseIn: wheelRect), with: .color(Theme.mint), lineWidth: 2.2)
            // Crank circle
            c.stroke(Path(ellipseIn: CGRect(x: crankCenter.x - 9, y: crankCenter.y - 9, width: 18, height: 18)), with: .color(equipMetal.opacity(0.6)), lineWidth: 1.4)
            let pedalPt = CGPoint(x: crankCenter.x + cos(pedalAngle) * 14, y: crankCenter.y + sin(pedalAngle) * 14)
            var crank = Path(); crank.move(to: crankCenter); crank.addLine(to: pedalPt)
            c.stroke(crank, with: .color(equipMetal), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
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
        let isBike = exercise?.equipment.contains(.bike) == true || movement == .cycle || id.contains("bike") || exName.contains("bike") || exName.contains("cycling")
        let isIncline = id.contains("incline") || exName.contains("incline")
        let isJump = id.contains("jump") || exName.contains("jump")

        enum HeldProp {
            case barbell(CGPoint, CGFloat)
            case dumbbell(CGPoint)
            case kettlebell(CGPoint)
        }
        var heldProp: HeldProp? = nil
        var farHeldProp: HeldProp? = nil

        var ankle, foot, knee, hip, shoulder, elbow, hand, head: CGPoint
        var backKnee: CGPoint? = nil
        var backAnkle: CGPoint? = nil
        var backElbow: CGPoint? = nil
        var backHand: CGPoint? = nil
        var autoMirrorFarLimbs = true
        var facingRight = true

        // MARK: 35+ Exact Exercise-Matched Poses

        if isRower {
            autoMirrorFarLimbs = false
            let seatX: CGFloat = 114 - 44 * t
            hip = pt(seatX, 108)
            let torsoAngle: CGFloat = -66 - 46 * t
            shoulder = pointFrom(hip, angleDeg: torsoAngle, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
            ankle = pt(147, 108)
            foot = pt(153, 100)
            knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
            let pullPhase = max(0, (t - 0.35) / 0.65)
            hand = pt(shoulder.x + 34 - 22 * pullPhase, shoulder.y + 18 - 4 * pullPhase)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
            drawRower(seatX: seatX, handle: hand, cycle: cycle)

        } else if isBike {
            autoMirrorFarLimbs = false
            let pedalAngle = cycle * .pi * 2
            drawStationaryBike(pedalAngle: pedalAngle)
            hip = pt(91, 86)
            shoulder = pointFrom(hip, angleDeg: -56, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
            let crankCenter = pt(116, 116)
            ankle = CGPoint(x: crankCenter.x + cos(pedalAngle) * 14, y: crankCenter.y + sin(pedalAngle) * 14)
            foot = pt(ankle.x + 9, ankle.y + 1)
            knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
            let bAnk = CGPoint(x: crankCenter.x - cos(pedalAngle) * 14, y: crankCenter.y - sin(pedalAngle) * 14)
            backAnkle = bAnk
            backKnee = solveIK2Bone(root: hip, target: bAnk, len1: thighL, len2: shinL, bendSign: -1)
            hand = pt(136, 68)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)

        } else if isTreadmill {
            autoMirrorFarLimbs = false
            let inclineWalk = movement == .walk || isIncline
            drawTreadmill(cycle: cycle, incline: inclineWalk)
            let deckY: CGFloat = inclineWalk ? 122 : 126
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
            let squatPhase = max(0, 1 - t * 2.0)
            let airPhase = max(0, (t - 0.5) * 2.0)
            let airLift = 23 * sin(airPhase * .pi / 2)
            drawMotionGuide(from: pt(118, 134), to: pt(118, 108))
            ankle = pt(118, 134 - airLift)
            foot = pt(130, 137 - airLift * 0.85)
            hip = pt(114 - 18 * squatPhase, 78 + 24 * squatPhase - airLift)
            knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
            shoulder = pointFrom(hip, angleDeg: -88 + 20 * squatPhase, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
            hand = pt(shoulder.x + 18 * squatPhase - 6 * airPhase, shoulder.y + 18 - 30 * airPhase)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)

        } else if id.contains("bulgarian") || exName.contains("bulgarian") || exName.contains("rear-foot") {
            autoMirrorFarLimbs = false
            drawFlatBench(x1: 42, x2: 86, y: 108)
            ankle = pt(142, 134); foot = pt(154, 137)
            hip = pt(114, 78 + 24 * t)
            knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
            let bAnk = pt(74, 107)
            backAnkle = bAnk
            backKnee = solveIK2Bone(root: hip, target: bAnk, len1: thighL, len2: shinL, bendSign: -1)
            shoulder = pointFrom(hip, angleDeg: -84 + 6 * t, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
            hand = pt(shoulder.x + 2, shoulder.y + upperArmL + forearmL - 4)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
            if hasDumbbell { heldProp = .dumbbell(hand) }
            else if hasBarbell { heldProp = .barbell(pt(shoulder.x - 2, shoulder.y - 2), 11) }

        } else if id.contains("step-up") || exName.contains("step-up") || exName.contains("step up") {
            autoMirrorFarLimbs = false
            drawBox(x: 132, y: 112, w: 46, h: 28)
            let rise = t
            ankle = pt(148, 110); foot = pt(160, 112)
            hip = pt(112 + 30 * rise, 80 - 24 * rise)
            knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
            let bAnk = pt(96 + 38 * rise, 134 - 26 * rise)
            backAnkle = bAnk
            backKnee = solveIK2Bone(root: hip, target: bAnk, len1: thighL, len2: shinL, bendSign: -1)
            shoulder = pointFrom(hip, angleDeg: -84, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
            hand = pt(shoulder.x + 2, shoulder.y + upperArmL + forearmL - 4)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
            if hasDumbbell { heldProp = .dumbbell(hand) }

        } else if exName.contains("supported") && exName.contains("row") || (id == "row" && hasDumbbell) {
            // Supported Single-Arm Dumbbell Row: hand & knee planted ON bench!
            autoMirrorFarLimbs = false
            drawFlatBench(x1: 66, x2: 158, y: 106)
            ankle = pt(72, 134); foot = pt(84, 137)
            hip = pt(94, 82)
            knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
            let bKnee = pt(104, 105); let bAnk = pt(78, 106)
            backKnee = bKnee; backAnkle = bAnk
            shoulder = pointFrom(hip, angleDeg: -14, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13.5)
            // Far arm braced straight down on bench
            let braceHand = pt(142, 105)
            backHand = braceHand
            backElbow = solveIK2Bone(root: shoulder, target: braceHand, len1: upperArmL, len2: forearmL, bendSign: 1)
            // Near arm rowing dumbbell vertically to hip
            drawMotionGuide(from: pt(shoulder.x - 4, shoulder.y + 34), to: pt(shoulder.x - 10, shoulder.y + 10))
            hand = pt(shoulder.x - 4 - 6 * t, shoulder.y + 34 - 24 * t)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
            heldProp = .dumbbell(hand)

        } else if id.contains("swing") || exName.contains("swing") {
            // Kettlebell Swing: explosive hip snap pendulum
            ankle = pt(112, 134); foot = pt(125, 137)
            hip = pt(106 - 14 * (1 - t), 78 + 6 * (1 - t))
            knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
            shoulder = pointFrom(hip, angleDeg: -42 - 46 * t, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
            let armAngle: CGFloat = 115 - 125 * t
            hand = pointFrom(shoulder, angleDeg: armAngle, length: upperArmL + forearmL - 2)
            elbow = lerp(shoulder, hand, 0.52)
            heldProp = .kettlebell(hand)

        } else if id.contains("fly") || exName.contains("chest fly") || exName.contains("dumbbell fly") {
            // Supine Dumbbell Chest Fly on Flat Bench
            facingRight = false
            drawFlatBench(x1: 62, x2: 154, y: 106)
            shoulder = pt(94, 101)
            hip = pt(94 + torsoL, 102)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13.5)
            ankle = pt(164, 134); foot = pt(175, 137)
            knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
            drawMotionGuide(from: pt(96, 98), to: pt(96, 62))
            hand = pt(96, 98 - 36 * t)
            elbow = pt(shoulder.x + 8 * (1 - t), shoulder.y - 10 - 10 * t)
            heldProp = .dumbbell(hand)

        } else if exName.contains("overhead tricep") || exName.contains("tricep extension") {
            ankle = pt(114, 134); foot = pt(127, 137)
            hip = pt(114, 76)
            knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
            shoulder = pointFrom(hip, angleDeg: -90, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
            elbow = pt(shoulder.x + 2, shoulder.y - upperArmL)
            hand = pointFrom(elbow, angleDeg: -90 - 110 * (1 - t), length: forearmL)
            heldProp = .dumbbell(hand)

        } else if id.contains("kickback") || exName.contains("kickback") {
            ankle = pt(102, 134); foot = pt(115, 137)
            hip = pt(96, 78)
            knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
            shoulder = pointFrom(hip, angleDeg: -28, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13.5)
            elbow = pt(shoulder.x - 14, shoulder.y + 8)
            hand = pointFrom(elbow, angleDeg: 95 + 85 * t, length: forearmL)
            heldProp = .dumbbell(hand)

        } else if id.contains("climber") || exName.contains("mountain climber") {
            autoMirrorFarLimbs = false
            drawMat()
            let drive = sin(cycle * .pi * 2)
            shoulder = pt(146, 94)
            hip = pt(102, 98)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13.5)
            hand = pt(150, 134)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
            ankle = pt(64 + max(0, drive) * 44, 133 - max(0, drive) * 14)
            foot = pt(ankle.x - 5, ankle.y + 3)
            knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
            let bAnk = pt(64 + max(0, -drive) * 44, 133 - max(0, -drive) * 14)
            backAnkle = bAnk
            backKnee = solveIK2Bone(root: hip, target: bAnk, len1: thighL, len2: shinL, bendSign: -1)

        } else if id.contains("cat-cow") || exName.contains("cat and cow") {
            drawMat()
            hip = pt(86, 102)
            shoulder = pt(136, 102 - 5 * t)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13)
            knee = pt(86, 132); ankle = pt(58, 134); foot = pt(52, 135)
            hand = pt(138, 134)
            elbow = pt(137, 118)

        } else if id.contains("hip-flexor") || exName.contains("half-kneeling") {
            autoMirrorFarLimbs = false
            drawMat()
            ankle = pt(144, 134); foot = pt(156, 137)
            hip = pt(110 + 10 * t, 98 + 4 * t)
            knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
            let bKnee = pt(96, 133); let bAnk = pt(68, 134)
            backKnee = bKnee; backAnkle = bAnk
            shoulder = pointFrom(hip, angleDeg: -90, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
            hand = pt(hip.x + 4, hip.y - 2)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)

        } else if id.contains("wall-push") || exName.contains("wall push") || id.contains("calf-stretch") || id.contains("ankle-rock") {
            // Vertical Wall Exercise (Wall Push-Up / Wall Calf Stretch / Ankle Rocks)
            var wall = Path(); wall.move(to: pt(168, 22)); wall.addLine(to: pt(168, 140))
            c.stroke(wall, with: .color(equipMetal), lineWidth: 3.5)
            let lean = t
            ankle = pt(106, 134); foot = pt(118, 137)
            let bodyAngle: CGFloat = -66 + 14 * lean
            knee = pointFrom(ankle, angleDeg: bodyAngle, length: shinL)
            hip = pointFrom(knee, angleDeg: bodyAngle, length: thighL)
            shoulder = pointFrom(hip, angleDeg: bodyAngle, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13.5)
            hand = pt(166, shoulder.y + 4)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)

        } else if id.contains("incline-push") || exName.contains("incline push") {
            // Incline Push-Up: hands planted ON bench
            drawFlatBench(x1: 134, x2: 182, y: 104)
            let bodyAngleDeg: CGFloat = -36 + 14 * t
            ankle = pt(62, 134); foot = pt(58, 137)
            knee = pointFrom(ankle, angleDeg: bodyAngleDeg, length: shinL)
            hip = pointFrom(knee, angleDeg: bodyAngleDeg, length: thighL)
            shoulder = pointFrom(hip, angleDeg: bodyAngleDeg, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13.5)
            hand = pt(148, 103)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)

        } else if id.contains("knee-push") || exName.contains("kneeling push") {
            drawMat()
            let bodyAngleDeg: CGFloat = -32 + 18 * t
            knee = pt(74, 133); ankle = pt(48, 128); foot = pt(42, 126)
            hip = pointFrom(knee, angleDeg: bodyAngleDeg, length: thighL)
            shoulder = pointFrom(hip, angleDeg: bodyAngleDeg, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13.5)
            hand = pt(146, 134)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)

        } else if id.contains("leg-raise") || id.contains("dead-bug") || exName.contains("leg raise") || exName.contains("dead bug") {
            drawMat()
            facingRight = false
            shoulder = pt(74, 131)
            hip = pt(74 + torsoL, 132)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13)
            let legAngle: CGFloat = -6 - 78 * t
            knee = pointFrom(hip, angleDeg: legAngle, length: thighL)
            ankle = pointFrom(knee, angleDeg: legAngle, length: shinL)
            foot = pointFrom(ankle, angleDeg: legAngle - 75, length: 9)
            hand = pt(hip.x - 4, 134)
            elbow = pt(shoulder.x + 14, 134)

        } else if id.contains("leg-extension") || exName.contains("leg extension") {
            drawFlatBench(x1: 74, x2: 124, y: 96)
            hip = pt(96, 91)
            shoulder = pointFrom(hip, angleDeg: -96, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
            knee = pt(125, 91)
            ankle = pointFrom(knee, angleDeg: 88 - 84 * t, length: shinL)
            foot = pointFrom(ankle, angleDeg: (88 - 84 * t) - 70, length: 9)
            hand = pt(98, 97)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)

        } else if id.contains("leg-curl") || exName.contains("leg curl") || exName.contains("hamstring curl") {
            drawFlatBench(x1: 60, x2: 154, y: 106)
            shoulder = pt(140, 101)
            hip = pt(105, 101)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13.5)
            knee = pt(75, 101)
            ankle = pointFrom(knee, angleDeg: 178 - 108 * t, length: shinL)
            foot = pt(ankle.x - 6, ankle.y + 4)
            hand = pt(150, 110)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)

        } else if id.contains("calf") || exName.contains("calf") {
            let lift = 10 * t
            foot = pt(124, 136)
            ankle = pt(114, 132 - lift)
            hip = pt(114, 75 - lift)
            knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
            shoulder = pointFrom(hip, angleDeg: -90, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
            hand = pt(shoulder.x + 2, shoulder.y + upperArmL + forearmL - 4)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
            if hasDumbbell { heldProp = .dumbbell(hand) }
            else if hasBarbell { heldProp = .barbell(pt(shoulder.x - 2, shoulder.y - 3), 11) }

        } else if id.contains("dip") || exName.contains("dip") {
            var bar = Path(); bar.move(to: pt(90, 78)); bar.addLine(to: pt(142, 78))
            c.stroke(bar, with: .color(equipMetal), style: StrokeStyle(lineWidth: 3.6, lineCap: .round))
            let drop = 19 * t
            hand = pt(116, 78)
            shoulder = pt(116, 41 + drop)
            hip = pt(112, shoulder.y + torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13.5)
            knee = pt(114, hip.y + thighL * 0.85)
            ankle = pt(104, min(135, knee.y + shinL * 0.7)); foot = pt(ankle.x + 7, ankle.y + 2)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)

        } else if id.contains("pulldown") || exName.contains("pulldown") {
            drawFlatBench(x1: 88, x2: 128, y: 104)
            var cable = Path(); cable.move(to: pt(118, 10)); cable.addLine(to: pt(118, 22 + 34 * t))
            c.stroke(cable, with: .color(Theme.mint.opacity(0.65)), lineWidth: 1.6)
            hip = pt(108, 99)
            shoulder = pointFrom(hip, angleDeg: -95, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
            knee = pt(136, 99); ankle = pt(136, 132); foot = pt(148, 135)
            hand = pt(118, 22 + 34 * t)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)

        } else if id.contains("seated-cable-row") || exName.contains("cable row") {
            drawFlatBench(x1: 68, x2: 112, y: 108)
            hip = pt(90, 103)
            shoulder = pointFrom(hip, angleDeg: -88, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
            knee = pt(120, 108); ankle = pt(148, 118); foot = pt(154, 108)
            hand = pt(140 - 28 * t, 80)
            var cable = Path(); cable.move(to: pt(202, 80)); cable.addLine(to: hand)
            c.stroke(cable, with: .color(Theme.mint.opacity(0.65)), lineWidth: 1.6)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)

        } else if id.contains("skull") || exName.contains("skull") {
            facingRight = false
            drawFlatBench(x1: 62, x2: 154, y: 106)
            shoulder = pt(94, 101)
            hip = pt(94 + torsoL, 102)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13.5)
            ankle = pt(164, 134); foot = pt(175, 137)
            knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
            elbow = pt(shoulder.x, shoulder.y - upperArmL)
            hand = pointFrom(elbow, angleDeg: -90 - 102 * t, length: forearmL)
            heldProp = hasBarbell ? .barbell(hand, 8) : .dumbbell(hand)

        } else if id.contains("crunch") || id.contains("vup") || id.contains("sit-up") || exName.contains("crunch") || exName.contains("twist") {
            drawMat()
            hip = pt(118, 132)
            ankle = pt(162, 132); foot = pt(174, 135)
            knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
            shoulder = pointFrom(hip, angleDeg: -172 + 46 * t, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13.5)
            hand = pt(shoulder.x + 14, shoulder.y - 6)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)

        } else if id.contains("superman") || id.contains("prone-w") || exName.contains("superman") || exName.contains("prone") {
            drawMat()
            hip = pt(106, 132)
            knee = pt(76, 132 - 4 * t); ankle = pt(48, 131 - 9 * t); foot = pt(42, 132 - 9 * t)
            shoulder = pointFrom(hip, angleDeg: -8 - 14 * t, length: torsoL)
            head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13)
            hand = pt(shoulder.x + 22, shoulder.y - 6 - 10 * t)
            elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)

        } else {
            switch movement {
            case .squat:
                let d = id.contains("wall-sit") ? 0.92 + 0.03 * t : t
                if id.contains("wall-sit") {
                    var wall = Path(); wall.move(to: pt(78, 20)); wall.addLine(to: pt(78, 140))
                    c.stroke(wall, with: .color(equipMetal), lineWidth: 3.2)
                }
                ankle = pt(118, 134); foot = pt(131, 137)
                hip = pt(114 - 22 * d, 78 + 26 * d)
                knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
                let torsoTilt: CGFloat = id.contains("wall-sit") ? -90 : (-88 + 20 * d)
                shoulder = pointFrom(hip, angleDeg: torsoTilt, length: torsoL)
                head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
                if hasBarbell {
                    drawMotionGuide(from: pt(shoulder.x - 3, 40), to: pt(shoulder.x - 3, 72))
                    hand = pt(shoulder.x - 3, shoulder.y - 2)
                    elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
                    heldProp = .barbell(hand, 12)
                } else if hasDumbbell || hasKettlebell {
                    hand = pt(shoulder.x + 14, shoulder.y + 8)
                    elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
                    heldProp = hasKettlebell ? .kettlebell(hand) : .dumbbell(hand)
                } else {
                    hand = pt(shoulder.x + 26 * d + 8, shoulder.y + 18 - 18 * d)
                    elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
                }

            case .lunge:
                autoMirrorFarLimbs = false
                let d = t
                ankle = pt(140, 134); foot = pt(153, 137)
                hip = pt(112, 78 + 24 * d)
                knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
                let bAnkle = pt(80, 132)
                backAnkle = bAnkle
                backKnee = solveIK2Bone(root: hip, target: bAnkle, len1: thighL, len2: shinL, bendSign: -1)
                shoulder = pointFrom(hip, angleDeg: -86 + 6 * d, length: torsoL)
                head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
                if hasBarbell {
                    hand = pt(shoulder.x - 2, shoulder.y - 2)
                    elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
                    heldProp = .barbell(hand, 11)
                } else {
                    hand = pt(shoulder.x + 2, shoulder.y + upperArmL + forearmL - 4)
                    elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
                    if hasDumbbell {
                        heldProp = .dumbbell(hand)
                        farHeldProp = .dumbbell(offset(hand, 6, -2))
                    }
                }

            case .hinge:
                if id.contains("bridge") || id.contains("thrust") {
                    facingRight = false
                    if hasBench { drawFlatBench(x1: 52, x2: 92, y: 102) } else { drawMat() }
                    ankle = pt(162, 134); foot = pt(174, 137)
                    shoulder = pt(82, hasBench ? 99 : 130)
                    hip = pt(118, (hasBench ? 120 : 132) - 24 * t)
                    knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
                    head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13.5)
                    hand = pt(hip.x, hip.y - 3)
                    elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: -1)
                    if hasBarbell { heldProp = .barbell(hand, 11) }
                } else {
                    let d = t
                    ankle = pt(114, 134); foot = pt(127, 137)
                    hip = pt(110 - 16 * d, 78 + 5 * d)
                    knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
                    shoulder = pointFrom(hip, angleDeg: -86 + 64 * d, length: torsoL)
                    head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
                    hand = pt(shoulder.x + 2, min(128, shoulder.y + upperArmL + forearmL - 3))
                    elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
                    if hasBarbell {
                        drawMotionGuide(from: pt(116, 82), to: pt(116, 124))
                        heldProp = .barbell(hand, 12)
                    } else if hasKettlebell {
                        heldProp = .kettlebell(hand)
                    } else if hasDumbbell {
                        heldProp = .dumbbell(hand)
                    }
                }

            case .push:
                if isIncline && (hasBench || hasBarbell || hasDumbbell) {
                    drawInclineBench(seatX: 114, y: 106)
                    hip = pt(118, 102)
                    shoulder = pointFrom(hip, angleDeg: -135, length: torsoL)
                    head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13.5)
                    ankle = pt(150, 134); foot = pt(162, 137)
                    knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
                    drawMotionGuide(from: pt(shoulder.x + 12, shoulder.y - 10), to: pt(shoulder.x + 14, shoulder.y - 36))
                    hand = pt(shoulder.x + 10 + 4 * t, shoulder.y - 10 - 26 * t)
                    elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
                    heldProp = hasBarbell ? .barbell(hand, 11) : .dumbbell(hand)
                } else if hasBench || id.contains("floor-press") {
                    facingRight = false
                    let benchY: CGFloat = hasBench ? 106 : 132
                    if hasBench { drawFlatBench(x1: 62, x2: 154, y: benchY, withRack: hasBarbell) } else { drawMat() }
                    shoulder = pt(94, benchY - 4)
                    hip = pt(94 + torsoL, benchY - 3)
                    head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13.5)
                    ankle = pt(164, 134); foot = pt(175, 137)
                    knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
                    drawMotionGuide(from: pt(96, benchY - 16), to: pt(96, benchY - 42))
                    hand = pt(96, benchY - 16 - 26 * t)
                    elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: -1)
                    heldProp = hasBarbell ? .barbell(hand, 12) : .dumbbell(hand)
                } else {
                    drawMat()
                    let bodyAngleDeg: CGFloat = -24 + 17 * t
                    ankle = pt(58, 134); foot = pt(54, 137)
                    knee = pointFrom(ankle, angleDeg: bodyAngleDeg, length: shinL)
                    hip = pointFrom(knee, angleDeg: bodyAngleDeg, length: thighL)
                    shoulder = pointFrom(hip, angleDeg: bodyAngleDeg, length: torsoL)
                    head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
                    hand = pt(152, 135)
                    elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
                }

            case .pull:
                if hasPullup || id.contains("pullup") || id.contains("chinup") {
                    var bar = Path(); bar.move(to: pt(64, 18)); bar.addLine(to: pt(168, 18))
                    c.stroke(bar, with: .color(equipMetal), style: StrokeStyle(lineWidth: 3.8, lineCap: .round))
                    hand = pt(116, 20)
                    let shoulderY: CGFloat = 58 - 24 * t
                    shoulder = pt(116, shoulderY)
                    hip = pt(116, shoulderY + torsoL)
                    head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13.5)
                    knee = pt(118, hip.y + thighL * 0.85)
                    ankle = pt(112, min(135, knee.y + shinL * 0.72)); foot = pt(ankle.x + 8, ankle.y + 2)
                    elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: -1)
                } else {
                    ankle = pt(102, 134); foot = pt(115, 137)
                    hip = pt(96, 80)
                    knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
                    shoulder = pointFrom(hip, angleDeg: -34, length: torsoL)
                    head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
                    drawMotionGuide(from: pt(shoulder.x + 4, shoulder.y + 34), to: pt(shoulder.x - 10, shoulder.y + 12))
                    hand = pt(shoulder.x + 6 - 18 * t, shoulder.y + 34 - 22 * t)
                    elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
                    if hasBarbell { heldProp = .barbell(hand, 11) }
                    else if hasDumbbell { heldProp = .dumbbell(hand) }
                }

            case .overhead:
                ankle = pt(114, 134); foot = pt(127, 137)
                hip = pt(114, 76)
                knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
                shoulder = pointFrom(hip, angleDeg: -90, length: torsoL)
                head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
                drawMotionGuide(from: pt(shoulder.x + 4, shoulder.y - 6), to: pt(shoulder.x + 2, shoulder.y - 35))
                hand = pt(shoulder.x + 6 - 4 * t, shoulder.y - 6 - 29 * t)
                elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: -1)
                if hasBarbell { heldProp = .barbell(hand, 10) }
                else if hasDumbbell { heldProp = .dumbbell(hand) }

            case .isolation:
                ankle = pt(114, 134); foot = pt(127, 137)
                hip = pt(114, 76)
                knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
                shoulder = pointFrom(hip, angleDeg: -90, length: torsoL)
                head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
                if id.contains("lateral") || exName.contains("lateral") || exName.contains("front raise") {
                    hand = pointFrom(shoulder, angleDeg: 78 - 76 * t, length: upperArmL + forearmL - 4)
                    elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
                } else if id.contains("tricep") || id.contains("pressdown") || exName.contains("pushdown") {
                    elbow = pt(shoulder.x + 4, shoulder.y + upperArmL)
                    hand = pointFrom(elbow, angleDeg: -50 + 135 * t, length: forearmL)
                } else {
                    elbow = pt(shoulder.x + 2, shoulder.y + upperArmL)
                    hand = pointFrom(elbow, angleDeg: 82 - 140 * t, length: forearmL)
                }
                heldProp = hasBarbell ? .barbell(hand, 8.5) : .dumbbell(hand)

            case .core:
                if id.contains("hanging") {
                    var bar = Path(); bar.move(to: pt(64, 18)); bar.addLine(to: pt(168, 18))
                    c.stroke(bar, with: .color(equipMetal), style: StrokeStyle(lineWidth: 3.8, lineCap: .round))
                    hand = pt(110, 20); elbow = pt(110, 20 + forearmL); shoulder = pt(110, 20 + forearmL + upperArmL)
                    hip = pt(110, shoulder.y + torsoL)
                    head = spineHead(hip: hip, shoulder: shoulder, neckLen: 13.5)
                    knee = pointFrom(hip, angleDeg: 85 - 78 * t, length: thighL)
                    ankle = pointFrom(knee, angleDeg: 90 - 45 * t, length: shinL)
                    foot = pt(ankle.x + 8, ankle.y + 2)
                } else {
                    drawMat()
                    let bodyAngle: CGFloat = -13 - 2 * t
                    ankle = pt(56, 134); foot = pt(52, 137)
                    knee = pointFrom(ankle, angleDeg: bodyAngle, length: shinL)
                    hip = pointFrom(knee, angleDeg: bodyAngle, length: thighL)
                    shoulder = pointFrom(hip, angleDeg: bodyAngle, length: torsoL)
                    head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
                    elbow = pt(shoulder.x - 2, 133)
                    hand = pt(elbow.x + forearmL - 2, 135)
                }

            case .walk, .run, .cycle, .sport:
                autoMirrorFarLimbs = false
                let stride = sin(cycle * .pi * 2)
                hip = pt(116, 78 - abs(stride) * 3.5)
                shoulder = pointFrom(hip, angleDeg: -82, length: torsoL)
                head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
                ankle = pt(116 + 24 * stride, 133 - max(0, -stride) * 9)
                foot = pt(ankle.x + 10, ankle.y + 3)
                knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
                let bAnk = pt(116 - 24 * stride, 133 - max(0, stride) * 9)
                backAnkle = bAnk
                backKnee = solveIK2Bone(root: hip, target: bAnk, len1: thighL, len2: shinL, bendSign: -1)
                hand = pt(shoulder.x + 10 - 16 * stride, shoulder.y + 24 - stride * 8)
                elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)

            case .mobility:
                ankle = pt(116, 134); foot = pt(129, 137)
                hip = pt(114, 76)
                knee = solveIK2Bone(root: hip, target: ankle, len1: thighL, len2: shinL, bendSign: -1)
                shoulder = pointFrom(hip, angleDeg: -90 + 18 * t, length: torsoL)
                head = spineHead(hip: hip, shoulder: shoulder, neckLen: 14)
                hand = pointFrom(shoulder, angleDeg: -35 - 40 * t, length: upperArmL + forearmL - 3)
                elbow = solveIK2Bone(root: shoulder, target: hand, len1: upperArmL, len2: forearmL, bendSign: 1)
            }
        }

        // Auto-populate depth-offset far-side arm & leg for bilateral movements so the athlete looks 3D!
        if autoMirrorFarLimbs {
            let dx: CGFloat = facingRight ? 5.5 : -5.5
            let dy: CGFloat = -2.2
            if backKnee == nil && backAnkle == nil {
                backKnee = offset(knee, dx, dy)
                backAnkle = offset(ankle, dx, dy)
            }
            if backElbow == nil && backHand == nil {
                backElbow = offset(elbow, dx, dy)
                backHand = offset(hand, dx, dy)
            }
        }

        // 1. Far-side limbs (subtle 3D depth separation behind torso)
        if let be = backElbow, let bh = backHand {
            let farSleeve = lerp(shoulder, be, 0.42)
            drawLimb(from: shoulder, to: farSleeve, startW: 9.0, endW: 7.4, fill: farShirtFill)
            drawLimb(from: farSleeve, to: be, startW: 7.2, endW: 6.2, fill: farSkinFill)
            drawLimb(from: be, to: bh, startW: 6.0, endW: 4.5, fill: farSkinFill)
            if case .dumbbell(let p) = farHeldProp { drawDumbbell(at: p) }
        }
        if let bk = backKnee, let ba = backAnkle {
            let farMidThigh = lerp(hip, bk, 0.58)
            drawLimb(from: hip, to: farMidThigh, startW: 13.0, endW: 10.2, fill: shortsFill.opacity(0.8))
            drawLimb(from: farMidThigh, to: bk, startW: 9.6, endW: 8.0, fill: farSkinFill)
            drawLimb(from: bk, to: ba, startW: 8.0, endW: 5.4, fill: farSkinFill)
            drawSneaker(ankle: ba, toe: pt(ba.x + (facingRight ? 9 : -9), ba.y + 2.5), fill: shoeFill.opacity(0.68), isFar: true)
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

        // 6. Held Equipment drawn cleanly over grip
        switch heldProp {
        case .barbell(let p, let r): drawBarbell(at: p, plateRadius: r)
        case .dumbbell(let p): drawDumbbell(at: p)
        case .kettlebell(let p): drawKettlebell(at: p)
        case nil: break
        }
    }
}
