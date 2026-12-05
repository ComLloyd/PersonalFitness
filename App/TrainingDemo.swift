import SwiftUI
import FitnessCore

/// Frameless, detailed anatomical exercise visualizer with real muscle-group overlays
/// (pecs, delts, biceps/triceps, abs, lats, quads, hamstrings, glutes, calves) that articulate
/// with the athlete and illuminate active primary muscles in mint during contraction.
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
    @ScaledMetric private var defaultHeight = 210.0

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
                // Subtle ambient glow behind the athlete (no box or border when frameless)
                RadialGradient(
                    colors: [Theme.mint.opacity(frameless ? 0.13 : 0.10), Color.clear],
                    center: .center,
                    startRadius: 8,
                    endRadius: frameless ? 175 : 155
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
                        let phase = CGFloat(reduceMotion ? 0.85 : (1 - cos(seconds * .pi / 1.4)) / 2)
                        let cycle = CGFloat(reduceMotion ? 0.5 : (seconds * 1.25).truncatingRemainder(dividingBy: 1.0))
                        drawAnatomicalAthlete(in: &canvas, t: phase, cycle: cycle, primaryMuscles: primary)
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

    // MARK: - Detailed Anatomical Muscle Renderer

    private func drawAnatomicalAthlete(in c: inout GraphicsContext, t: CGFloat, cycle: CGFloat, primaryMuscles: Set<String>) {
        let baseBody = Color(red: 0.13, green: 0.165, blue: 0.158)
        let backBody = Color(red: 0.085, green: 0.11, blue: 0.105)
        let muscleIdle = Color(red: 0.22, green: 0.27, blue: 0.26)
        let rim = Color.white.opacity(0.24)
        let activePulse = 0.52 + 0.46 * Double(t)
        let mintActive = Theme.mint.opacity(activePulse)
        let mintRim = Theme.mint.opacity(0.85)

        func isTargeted(_ keys: [String]) -> Bool {
            keys.contains { primaryMuscles.contains($0) }
        }
        func muscleColor(_ keys: [String]) -> Color {
            isTargeted(keys) ? mintActive : muscleIdle
        }
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        func lerp(_ a: CGPoint, _ b: CGPoint, _ f: CGFloat) -> CGPoint {
            CGPoint(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f)
        }

        /// Smoothly rounded tapered anatomical limb segment (clockwise: true ensures outward convex caps).
        func drawSegment(from a: CGPoint, to b: CGPoint, startW: CGFloat, endW: CGFloat, fill: Color, strokeRim: Bool = true) {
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
            path.addArc(center: b, radius: eR, startAngle: Angle(radians: atan2(ny, nx)), endAngle: Angle(radians: atan2(-ny, -nx)), clockwise: true)
            path.addLine(to: CGPoint(x: a.x - nx * sR, y: a.y - ny * sR))
            path.addArc(center: a, radius: sR, startAngle: Angle(radians: atan2(-ny, -nx)), endAngle: Angle(radians: atan2(ny, nx)), clockwise: true)
            path.closeSubpath()

            c.fill(path, with: .color(fill))
            if strokeRim {
                c.stroke(path, with: .color(rim), lineWidth: 0.75)
            }
        }

        /// Draws a sculpted elliptical muscle belly oriented cleanly along a bone segment (a -> b).
        func drawMuscleBelly(
            along a: CGPoint,
            to b: CGPoint,
            position: CGFloat,
            lateralOffset: CGFloat,
            length: CGFloat,
            thickness: CGFloat,
            keys: [String]
        ) {
            let dx = b.x - a.x
            let dy = b.y - a.y
            let angle = atan2(dy, dx)
            let len = max(0.001, hypot(dx, dy))
            let nx = -dy / len
            let ny = dx / len
            let mid = lerp(a, b, position)
            let center = CGPoint(x: mid.x + nx * lateralOffset, y: mid.y + ny * lateralOffset)

            let active = isTargeted(keys)
            let fill = muscleColor(keys)

            c.drawLayer { layer in
                layer.translateBy(x: center.x, y: center.y)
                layer.rotate(by: Angle(radians: Double(angle)))
                let rect = CGRect(x: -length / 2, y: -thickness / 2, width: length, height: thickness)
                let belly = Path(ellipseIn: rect)
                layer.fill(belly, with: .color(fill))
                layer.stroke(belly, with: .color(active ? mintRim : Color.white.opacity(0.14)), lineWidth: active ? 0.9 : 0.45)
            }
        }

        func drawHeadAndNeck(shoulder: CGPoint, head: CGPoint) {
            // Neck
            drawSegment(from: shoulder, to: lerp(shoulder, head, 0.55), startW: 6.2, endW: 5.2, fill: baseBody, strokeRim: false)
            // Head silhouette
            let rx: CGFloat = 7.4
            let ry: CGFloat = 8.4
            let rect = CGRect(x: head.x - rx, y: head.y - ry, width: rx * 2, height: ry * 2)
            c.fill(Path(ellipseIn: rect), with: .color(Color(red: 0.19, green: 0.235, blue: 0.225)))
            c.stroke(Path(ellipseIn: rect), with: .color(Color.white.opacity(0.32)), lineWidth: 0.85)
        }

        func drawFloor(y: CGFloat = 134) {
            let shadow = Path(ellipseIn: CGRect(x: 48, y: y - 2.5, width: 124, height: 5.5))
            c.fill(shadow, with: .color(Color.black.opacity(0.5)))
            var line = Path()
            line.move(to: pt(26, y))
            line.addLine(to: pt(194, y))
            c.stroke(line, with: .color(Color.white.opacity(0.10)), lineWidth: 1.0)
        }

        func drawDumbbell(at p: CGPoint) {
            let p1 = Path(roundedRect: CGRect(x: p.x - 7.5, y: p.y - 4.8, width: 4.5, height: 9.6), cornerRadius: 1.5)
            let p2 = Path(roundedRect: CGRect(x: p.x + 3.0, y: p.y - 4.8, width: 4.5, height: 9.6), cornerRadius: 1.5)
            let handle = Path(roundedRect: CGRect(x: p.x - 3.2, y: p.y - 1.5, width: 6.4, height: 3), cornerRadius: 1)
            c.fill(handle, with: .color(Color.white.opacity(0.65)))
            c.fill(p1, with: .color(Theme.mint))
            c.fill(p2, with: .color(Theme.mint))
        }

        func drawBarbell(at p: CGPoint) {
            let outer = Path(ellipseIn: CGRect(x: p.x - 10.5, y: p.y - 10.5, width: 21, height: 21))
            let inner = Path(ellipseIn: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8))
            c.fill(outer, with: .color(Theme.mint.opacity(0.24)))
            c.stroke(outer, with: .color(Theme.mint), lineWidth: 2.0)
            c.fill(inner, with: .color(Color.white.opacity(0.85)))
        }

        func drawBench(x1: CGFloat, x2: CGFloat, y: CGFloat) {
            let pad = Path(roundedRect: CGRect(x: x1, y: y, width: x2 - x1, height: 5.5), cornerRadius: 2.5)
            c.fill(pad, with: .color(Color.white.opacity(0.20)))
            var legs = Path()
            legs.move(to: pt(x1 + 8, y + 5.5)); legs.addLine(to: pt(x1 + 8, 134))
            legs.move(to: pt(x2 - 8, y + 5.5)); legs.addLine(to: pt(x2 - 8, 134))
            c.stroke(legs, with: .color(Color.white.opacity(0.16)), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
        }

        drawFloor()

        let id = exerciseID.lowercased()
        let hasBarbell = exercise?.equipment.contains(.barbell) == true
        let hasDumbbell = exercise?.equipment.contains(.dumbbells) == true || exercise?.equipment.contains(.kettlebell) == true
        let hasBench = exercise?.equipment.contains(.bench) == true
        let hasPullup = exercise?.equipment.contains(.pullupBar) == true

        let foot, ankle, knee, hip, shoulder, elbow, hand, head: CGPoint
        var backKnee: CGPoint? = nil
        var backAnkle: CGPoint? = nil

        switch movement {
        case .squat:
            let d = id.contains("wall-sit") ? 0.90 + 0.04 * t : t
            if id.contains("wall-sit") {
                var wall = Path(); wall.move(to: pt(72, 20)); wall.addLine(to: pt(72, 134))
                c.stroke(wall, with: .color(Color.white.opacity(0.24)), lineWidth: 2.8)
            }
            ankle = pt(112, 128); foot = pt(126, 131)
            knee = pt(115 + 18 * d, 96 + 7 * d)
            hip = pt(108 - 22 * d, 68 + 26 * d)
            shoulder = pt(110 - (id.contains("wall-sit") ? 26 * d : 6 * d), 34 + 26 * d)
            head = pt(shoulder.x + 2, shoulder.y - 15)
            if hasBarbell {
                elbow = pt(shoulder.x - 4, shoulder.y + 16)
                hand = pt(shoulder.x - 2, shoulder.y - 2)
                drawBarbell(at: pt(shoulder.x - 2, shoulder.y - 2))
            } else if hasDumbbell {
                elbow = pt(shoulder.x + 9, shoulder.y + 16)
                hand = pt(shoulder.x + 17, shoulder.y + 6)
                drawDumbbell(at: hand)
            } else {
                elbow = pt(shoulder.x + 14 * d + 6, shoulder.y + 14 - 8 * d)
                hand = pt(shoulder.x + 28 * d + 10, shoulder.y + 12 - 14 * d)
            }

        case .lunge:
            let d = t
            ankle = pt(134, 128); foot = pt(148, 131)
            knee = pt(135 + 8 * d, 96 + 6 * d)
            hip = pt(110, 68 + 24 * d)
            shoulder = pt(112, 34 + 24 * d)
            head = pt(shoulder.x + 2, shoulder.y - 15)
            backKnee = pt(92, 99 + 22 * d)
            backAnkle = pt(74, 126)
            elbow = pt(shoulder.x + 2, shoulder.y + 20)
            hand = pt(shoulder.x + 4, shoulder.y + 38)
            if hasDumbbell { drawDumbbell(at: hand) }

        case .hinge:
            if id.contains("bridge") || id.contains("thrust") {
                if hasBench { drawBench(x1: 52, x2: 92, y: 98) }
                ankle = pt(154, 128); foot = pt(168, 131)
                knee = pt(146, 94)
                shoulder = pt(78, hasBench ? 96 : 124)
                head = pt(62, shoulder.y - 4)
                hip = pt(114, (hasBench ? 116 : 126) - 24 * t)
                elbow = pt(96, shoulder.y + 6)
                hand = pt(114, hip.y - 4)
                if hasBarbell { drawBarbell(at: hand) }
            } else {
                let d = t
                ankle = pt(106, 128); foot = pt(120, 131)
                knee = pt(109 + 4 * d, 97)
                hip = pt(104 - 16 * d, 68 + 4 * d)
                shoulder = pt(108 + 24 * d, 34 + 26 * d)
                head = pt(shoulder.x + 12 * d + 2, shoulder.y - 14 + 7 * d)
                elbow = pt(shoulder.x + 2, shoulder.y + 18)
                hand = pt(shoulder.x + 4, shoulder.y + 38)
                if hasBarbell { drawBarbell(at: hand) }
                else if hasDumbbell { drawDumbbell(at: hand) }
            }

        case .push:
            if hasBench || id.contains("floor-press") {
                let benchY: CGFloat = hasBench ? 102 : 126
                if hasBench { drawBench(x1: 60, x2: 148, y: benchY) }
                shoulder = pt(92, benchY - 4)
                head = pt(74, benchY - 6)
                hip = pt(136, benchY - 2)
                knee = pt(158, benchY + 6)
                ankle = pt(160, 128); foot = pt(172, 131)
                elbow = pt(92, benchY - 12 - 14 * t)
                hand = pt(92, benchY - 24 - 30 * t)
                if hasBarbell { drawBarbell(at: hand) }
                else { drawDumbbell(at: hand) }
            } else {
                let drop = 20 * t
                foot = pt(56, 130); ankle = pt(60, 126)
                knee = pt(86, 115 + drop * 0.45)
                hip = pt(112, 102 + drop * 0.72)
                shoulder = pt(144, 86 + drop)
                head = pt(161, 80 + drop)
                hand = pt(146, 130)
                elbow = pt(136 - 8 * t, 108 + drop * 0.6)
            }

        case .pull:
            if hasPullup || id.contains("pullup") || id.contains("chinup") {
                var bar = Path(); bar.move(to: pt(62, 18)); bar.addLine(to: pt(158, 18))
                c.stroke(bar, with: .color(Color.white.opacity(0.32)), style: StrokeStyle(lineWidth: 3.4, lineCap: .round))
                let lift = 28 * t
                hand = pt(110, 20)
                shoulder = pt(110, 56 - lift)
                head = pt(110, 41 - lift)
                elbow = pt(124 + 6 * t, 38 - lift * 0.4)
                hip = pt(110, 90 - lift)
                knee = pt(114, 113 - lift * 0.7)
                ankle = pt(106, 128 - lift * 0.5); foot = pt(114, 130 - lift * 0.5)
            } else {
                ankle = pt(94, 128); foot = pt(108, 131)
                knee = pt(98, 97)
                hip = pt(88, 68)
                shoulder = pt(120, 48)
                head = pt(135, 39)
                hand = pt(130 - 16 * t, 88 - 22 * t)
                elbow = pt(122 - 22 * t, 68 - 18 * t)
                if hasBarbell { drawBarbell(at: hand) }
                else if hasDumbbell { drawDumbbell(at: hand) }
            }

        case .overhead:
            ankle = pt(108, 128); foot = pt(122, 131)
            knee = pt(110, 97)
            hip = pt(108, 68)
            shoulder = pt(108, 36)
            head = pt(108, 21)
            elbow = pt(116, 42 - 18 * t)
            hand = pt(112, 28 - 22 * t)
            if hasBarbell { drawBarbell(at: hand) }
            else if hasDumbbell { drawDumbbell(at: hand) }

        case .isolation:
            ankle = pt(108, 128); foot = pt(122, 131)
            knee = pt(110, 97)
            hip = pt(108, 68)
            shoulder = pt(108, 36)
            head = pt(108, 21)
            if id.contains("lateral") || id.contains("fly") {
                elbow = pt(108 + 20 * t, 54 - 16 * t)
                hand = pt(110 + 38 * t, 70 - 34 * t)
            } else if id.contains("tricep") || id.contains("pressdown") || id.contains("skull") {
                elbow = pt(112, 52)
                hand = pt(122 + 8 * t, 42 + 26 * t)
            } else {
                elbow = pt(110, 56)
                hand = pt(116 + 10 * sin(t * .pi), 74 - 34 * t)
            }
            drawDumbbell(at: hand)

        case .core:
            if id.contains("hanging") {
                var bar = Path(); bar.move(to: pt(62, 18)); bar.addLine(to: pt(158, 18))
                c.stroke(bar, with: .color(Color.white.opacity(0.32)), style: StrokeStyle(lineWidth: 3.4, lineCap: .round))
                hand = pt(104, 20); elbow = pt(104, 38); shoulder = pt(104, 54); head = pt(104, 41)
                hip = pt(104, 86)
                knee = pt(106 + 28 * t, 108 - 22 * t)
                ankle = pt(106 + 44 * t, 127 - 36 * t); foot = pt(ankle.x + 8, ankle.y)
            } else {
                let pulse = 3 * t
                foot = pt(54, 130); ankle = pt(58, 126)
                knee = pt(86, 117 - pulse)
                hip = pt(112, 106 - pulse)
                shoulder = pt(146, 98 - pulse)
                head = pt(163, 94 - pulse)
                elbow = pt(144, 126)
                hand = pt(160, 128)
            }

        case .walk, .run, .cycle, .sport:
            let stride = sin(cycle * .pi * 2)
            hip = pt(110, 68 - abs(stride) * 4)
            shoulder = pt(114, 36 - abs(stride) * 4)
            head = pt(118, 21 - abs(stride) * 4)
            knee = pt(110 + 18 * stride, 97 - max(0, stride) * 8)
            ankle = pt(108 + 26 * stride, 126 - max(0, -stride) * 10)
            foot = pt(ankle.x + 10, ankle.y + 3)
            backKnee = pt(110 - 18 * stride, 97 - max(0, -stride) * 8)
            backAnkle = pt(108 - 26 * stride, 126 - max(0, stride) * 10)
            elbow = pt(112 - 14 * stride, 54)
            hand = pt(124 - 16 * stride, 62 - stride * 8)

        case .mobility:
            let reach = t
            ankle = pt(110, 128); foot = pt(124, 131)
            knee = pt(112, 97)
            hip = pt(108, 68)
            shoulder = pt(108 + 8 * reach, 36 + 6 * reach)
            head = pt(shoulder.x + 3, shoulder.y - 15)
            elbow = pt(shoulder.x + 14, shoulder.y - 10 * reach)
            hand = pt(shoulder.x + 26, shoulder.y - 26 * reach)
        }

        // 1. Back leg (depth shaded)
        if let bk = backKnee, let ba = backAnkle {
            drawSegment(from: hip, to: bk, startW: 12.5, endW: 9.2, fill: backBody, strokeRim: false)
            drawSegment(from: bk, to: ba, startW: 8.8, endW: 6.2, fill: backBody, strokeRim: false)
        }

        // 2. Front leg structural silhouette + anatomical muscle bellies (Glutes, Quads, Hamstrings, Calves)
        drawSegment(from: hip, to: knee, startW: 14.5, endW: 10.0, fill: baseBody)
        drawSegment(from: knee, to: ankle, startW: 9.6, endW: 6.2, fill: baseBody)
        drawSegment(from: ankle, to: foot, startW: 6.2, endW: 4.5, fill: baseBody, strokeRim: false)

        drawMuscleBelly(along: hip, to: knee, position: 0.16, lateralOffset: -3.2, length: 11, thickness: 7.5, keys: ["glutes"])
        drawMuscleBelly(along: hip, to: knee, position: 0.50, lateralOffset: 2.6, length: 18, thickness: 6.5, keys: ["quadriceps"])
        drawMuscleBelly(along: hip, to: knee, position: 0.52, lateralOffset: -2.8, length: 16, thickness: 5.5, keys: ["hamstrings"])
        drawMuscleBelly(along: knee, to: ankle, position: 0.36, lateralOffset: -2.2, length: 13, thickness: 5.2, keys: ["calves"])

        // 3. Structural Torso + anatomical muscle overlays (Pecs, Lats/UpperBack, Abs/Obliques)
        drawSegment(from: shoulder, to: hip, startW: 18.0, endW: 13.0, fill: baseBody)
        drawMuscleBelly(along: shoulder, to: hip, position: 0.24, lateralOffset: 3.6, length: 13, thickness: 7.2, keys: ["chest"])
        drawMuscleBelly(along: shoulder, to: hip, position: 0.30, lateralOffset: -3.8, length: 16, thickness: 6.8, keys: ["lats", "upperBack", "spinalErectors", "traps"])
        drawMuscleBelly(along: shoulder, to: hip, position: 0.66, lateralOffset: 2.8, length: 14, thickness: 5.8, keys: ["abdominals", "obliques", "hipFlexors"])

        // 4. Head & Neck
        drawHeadAndNeck(shoulder: shoulder, head: head)

        // 5. Front Arm + anatomical muscle overlays (Deltoid cap, Biceps, Triceps, Forearms)
        drawSegment(from: shoulder, to: elbow, startW: 9.8, endW: 7.4, fill: baseBody)
        drawSegment(from: elbow, to: hand, startW: 7.0, endW: 5.2, fill: baseBody)

        drawMuscleBelly(along: shoulder, to: elbow, position: 0.12, lateralOffset: 0, length: 9.5, thickness: 8.5, keys: ["frontDelts", "sideDelts", "rearDelts"])
        drawMuscleBelly(along: shoulder, to: elbow, position: 0.52, lateralOffset: 2.0, length: 11, thickness: 4.5, keys: ["biceps"])
        drawMuscleBelly(along: shoulder, to: elbow, position: 0.52, lateralOffset: -2.0, length: 11, thickness: 4.6, keys: ["triceps"])
        drawMuscleBelly(along: elbow, to: hand, position: 0.35, lateralOffset: 0.8, length: 9.5, thickness: 4.0, keys: ["forearms"])
    }
}
