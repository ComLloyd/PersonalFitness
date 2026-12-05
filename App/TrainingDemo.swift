import SwiftUI
import FitnessCore

/// Sleek athletic biomechanical visualizer with tapered anatomical segments, active target-muscle mint glow,
/// rendered equipment (barbell, dumbbells, bench, pull-up bar, cable), smooth eased tempo kinematics,
/// and an optional 1-tap form video link.
struct TrainingDemo: View {
    static let supported: Set<String> = Set(TrainingLibrary.exercises.map(\.id))

    let exerciseID: String
    let movement: TrainingMovement
    var showControls: Bool = true
    var forcedPaused: Bool = false
    var canvasHeight: CGFloat? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL
    @State private var playing = true
    @State private var freeze: Date?
    @ScaledMetric private var defaultHeight = 196.0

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

    private var exercise: TrainingExercise? { TrainingLibrary.byID[exerciseID] }

    var body: some View {
        let isPaused = reduceMotion || !playing || forcedPaused
        let targetNames = (exercise?.primaryMuscles.sorted() ?? []).prefix(2).map { TrainingFormat.muscle($0) }.joined(separator: " · ")

        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topLeading) {
                TimelineView(.animation(minimumInterval: 1 / 45.0, paused: isPaused)) { time in
                    Canvas { canvas, size in
                        let vw: CGFloat = 220
                        let vh: CGFloat = 152
                        let scale = min(size.width / vw, size.height / vh)
                        canvas.translateBy(x: (size.width - vw * scale) / 2, y: (size.height - vh * scale) / 2)
                        canvas.scaleBy(x: scale, y: scale)

                        let seconds = (freeze ?? time.date).timeIntervalSinceReferenceDate
                        // Smooth athletic tempo: 1.5s eccentric -> brief pause -> 1.1s concentric
                        let raw = reduceMotion ? 0.85 : (1 - cos(seconds * .pi / 1.4)) / 2
                        let phase = CGFloat(raw)
                        let cycle = CGFloat(reduceMotion ? 0.5 : (seconds * 1.25).truncatingRemainder(dividingBy: 1.0))
                        drawAthlete(in: &canvas, t: phase, cycle: cycle)
                    }
                }
                .frame(height: canvasHeight ?? defaultHeight)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(
                            RadialGradient(
                                colors: [Theme.mint.opacity(0.11), Color(red: 0.03, green: 0.045, blue: 0.042)],
                                center: .center,
                                startRadius: 10,
                                endRadius: 185
                            )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.07), lineWidth: 1)
                        )
                )
                .accessibilityHidden(true)

                if !targetNames.isEmpty {
                    Text(targetNames.uppercased())
                        .font(.system(size: 9.5, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(Theme.mint)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.black.opacity(0.55)))
                        .padding(10)
                }
            }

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
                        Button {
                            openURL(url)
                        } label: {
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

    // MARK: - Sculpted Athletic Silhouette Renderer

    private enum HighlightZone { case legs, chest, back, shoulders, arms, core }

    private func activeZone() -> HighlightZone {
        switch movement {
        case .squat, .lunge, .hinge, .walk, .run, .cycle: return .legs
        case .push: return .chest
        case .pull: return .back
        case .overhead: return .shoulders
        case .isolation:
            let id = exerciseID.lowercased()
            if id.contains("leg") || id.contains("calf") { return .legs }
            if id.contains("fly") && !id.contains("rear") { return .chest }
            if id.contains("lateral") || id.contains("rear") || id.contains("shrug") { return .shoulders }
            return .arms
        case .core: return .core
        case .mobility, .sport: return .core
        }
    }

    private func drawAthlete(in c: inout GraphicsContext, t: CGFloat, cycle: CGFloat) {
        let zone = activeZone()
        let bodyFill = Color(red: 0.24, green: 0.29, blue: 0.28)
        let backFill = Color(red: 0.14, green: 0.18, blue: 0.17)
        let rimColor = Color.white.opacity(0.28)
        let glowIntensity = 0.45 + 0.50 * Double(t)
        let muscleGlow = Theme.mint.opacity(glowIntensity)

        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

        /// Draws a tapered anatomical limb capsule between two points with realistic muscular taper.
        func drawLimb(from a: CGPoint, to b: CGPoint, startW: CGFloat, endW: CGFloat, fill: Color, rim: Bool = true) {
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
            path.addArc(center: b, radius: eR, startAngle: Angle(radians: atan2(ny, nx)), endAngle: Angle(radians: atan2(-ny, -nx)), clockwise: false)
            path.addLine(to: CGPoint(x: a.x - nx * sR, y: a.y - ny * sR))
            path.addArc(center: a, radius: sR, startAngle: Angle(radians: atan2(-ny, -nx)), endAngle: Angle(radians: atan2(ny, nx)), clockwise: false)
            path.closeSubpath()

            c.fill(path, with: .color(fill))
            if rim {
                c.stroke(path, with: .color(rimColor), lineWidth: 0.7)
            }
        }

        func drawHead(_ center: CGPoint) {
            let r: CGFloat = 8.2
            let headRect = CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)
            c.fill(Path(ellipseIn: headRect), with: .color(Color(red: 0.30, green: 0.36, blue: 0.34)))
            c.stroke(Path(ellipseIn: headRect), with: .color(Color.white.opacity(0.35)), lineWidth: 0.9)
        }

        func drawFloor(y: CGFloat = 132) {
            let shadow = Path(ellipseIn: CGRect(x: 42, y: y - 3, width: 136, height: 7))
            c.fill(shadow, with: .color(Color.black.opacity(0.45)))
            var line = Path()
            line.move(to: pt(20, y))
            line.addLine(to: pt(200, y))
            c.stroke(line, with: .color(Color.white.opacity(0.14)), lineWidth: 1.2)
        }

        func drawDumbbell(at p: CGPoint) {
            let plate1 = Path(roundedRect: CGRect(x: p.x - 7, y: p.y - 4.5, width: 4.5, height: 9), cornerRadius: 1.5)
            let plate2 = Path(roundedRect: CGRect(x: p.x + 2.5, y: p.y - 4.5, width: 4.5, height: 9), cornerRadius: 1.5)
            let handle = Path(roundedRect: CGRect(x: p.x - 3, y: p.y - 1.5, width: 6, height: 3), cornerRadius: 1)
            c.fill(handle, with: .color(Color.white.opacity(0.65)))
            c.fill(plate1, with: .color(Theme.mint))
            c.fill(plate2, with: .color(Theme.mint))
        }

        func drawBarbell(at p: CGPoint) {
            let outer = Path(ellipseIn: CGRect(x: p.x - 10, y: p.y - 10, width: 20, height: 20))
            let inner = Path(ellipseIn: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8))
            c.fill(outer, with: .color(Theme.mint.opacity(0.28)))
            c.stroke(outer, with: .color(Theme.mint), lineWidth: 2.2)
            c.fill(inner, with: .color(Color.white.opacity(0.85)))
        }

        func drawBench(x1: CGFloat, x2: CGFloat, y: CGFloat) {
            let pad = Path(roundedRect: CGRect(x: x1, y: y, width: x2 - x1, height: 6), cornerRadius: 3)
            c.fill(pad, with: .color(Color.white.opacity(0.22)))
            var legs = Path()
            legs.move(to: pt(x1 + 8, y + 6)); legs.addLine(to: pt(x1 + 8, 132))
            legs.move(to: pt(x2 - 8, y + 6)); legs.addLine(to: pt(x2 - 8, 132))
            c.stroke(legs, with: .color(Color.white.opacity(0.18)), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
        }

        drawFloor()

        let id = exerciseID.lowercased()
        let hasBarbell = exercise?.equipment.contains(.barbell) == true
        let hasDumbbell = exercise?.equipment.contains(.dumbbells) == true || exercise?.equipment.contains(.kettlebell) == true
        let hasBench = exercise?.equipment.contains(.bench) == true
        let hasPullup = exercise?.equipment.contains(.pullupBar) == true

        // Compute kinematic pose points
        let foot, ankle, knee, hip, shoulder, elbow, hand, head: CGPoint
        var backKnee: CGPoint? = nil
        var backAnkle: CGPoint? = nil

        switch movement {
        case .squat:
            let d = id.contains("wall-sit") ? 0.90 + 0.04 * t : t
            if id.contains("wall-sit") {
                var wall = Path(); wall.move(to: pt(72, 20)); wall.addLine(to: pt(72, 132))
                c.stroke(wall, with: .color(Color.white.opacity(0.25)), lineWidth: 3)
            }
            ankle = pt(112, 126); foot = pt(126, 129)
            knee = pt(115 + 18 * d, 95 + 7 * d)
            hip = pt(108 - 22 * d, 68 + 26 * d)
            shoulder = pt(110 - (id.contains("wall-sit") ? 26 * d : 6 * d), 34 + 26 * d)
            head = pt(shoulder.x + 2, shoulder.y - 14)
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
            ankle = pt(134, 126); foot = pt(148, 129)
            knee = pt(135 + 8 * d, 95 + 6 * d)
            hip = pt(110, 68 + 24 * d)
            shoulder = pt(112, 34 + 24 * d)
            head = pt(shoulder.x + 2, shoulder.y - 14)
            backKnee = pt(92, 98 + 22 * d)
            backAnkle = pt(74, 124)
            elbow = pt(shoulder.x + 2, shoulder.y + 20)
            hand = pt(shoulder.x + 4, shoulder.y + 38)
            if hasDumbbell { drawDumbbell(at: hand) }

        case .hinge:
            if id.contains("bridge") || id.contains("thrust") {
                if hasBench { drawBench(x1: 52, x2: 92, y: 98) }
                ankle = pt(154, 126); foot = pt(168, 129)
                knee = pt(146, 94)
                shoulder = pt(78, hasBench ? 96 : 122)
                head = pt(62, shoulder.y - 4)
                hip = pt(114, (hasBench ? 116 : 124) - 24 * t)
                elbow = pt(96, shoulder.y + 6)
                hand = pt(114, hip.y - 4)
                if hasBarbell { drawBarbell(at: hand) }
            } else {
                let d = t
                ankle = pt(106, 126); foot = pt(120, 129)
                knee = pt(109 + 4 * d, 96)
                hip = pt(104 - 16 * d, 68 + 4 * d)
                shoulder = pt(108 + 24 * d, 34 + 26 * d)
                head = pt(shoulder.x + 12 * d + 2, shoulder.y - 13 + 7 * d)
                elbow = pt(shoulder.x + 2, shoulder.y + 18)
                hand = pt(shoulder.x + 4, shoulder.y + 38)
                if hasBarbell { drawBarbell(at: hand) }
                else if hasDumbbell { drawDumbbell(at: hand) }
            }

        case .push:
            if hasBench || id.contains("floor-press") {
                let benchY: CGFloat = hasBench ? 102 : 124
                if hasBench { drawBench(x1: 60, x2: 148, y: benchY) }
                shoulder = pt(92, benchY - 4)
                head = pt(74, benchY - 6)
                hip = pt(136, benchY - 2)
                knee = pt(158, benchY + 6)
                ankle = pt(160, 126); foot = pt(172, 129)
                elbow = pt(92, benchY - 12 - 14 * t)
                hand = pt(92, benchY - 24 - 30 * t)
                if hasBarbell { drawBarbell(at: hand) }
                else { drawDumbbell(at: hand) }
            } else {
                // Athletic floor push-up
                let drop = 20 * t
                foot = pt(56, 128); ankle = pt(60, 124)
                knee = pt(86, 114 + drop * 0.45)
                hip = pt(112, 102 + drop * 0.72)
                shoulder = pt(144, 86 + drop)
                head = pt(160, 80 + drop)
                hand = pt(146, 128)
                elbow = pt(136 - 8 * t, 108 + drop * 0.6)
            }

        case .pull:
            if hasPullup || id.contains("pullup") || id.contains("chinup") {
                var bar = Path(); bar.move(to: pt(62, 18)); bar.addLine(to: pt(158, 18))
                c.stroke(bar, with: .color(Color.white.opacity(0.35)), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                let lift = 28 * t
                hand = pt(110, 20)
                shoulder = pt(110, 56 - lift)
                head = pt(110, 42 - lift)
                elbow = pt(124 + 6 * t, 38 - lift * 0.4)
                hip = pt(110, 90 - lift)
                knee = pt(114, 112 - lift * 0.7)
                ankle = pt(106, 126 - lift * 0.5); foot = pt(114, 128 - lift * 0.5)
            } else {
                // Athletic bent-over / cable row
                ankle = pt(94, 126); foot = pt(108, 129)
                knee = pt(98, 96)
                hip = pt(88, 68)
                shoulder = pt(120, 48)
                head = pt(134, 40)
                hand = pt(130 - 16 * t, 88 - 22 * t)
                elbow = pt(122 - 22 * t, 68 - 18 * t)
                if hasBarbell { drawBarbell(at: hand) }
                else if hasDumbbell { drawDumbbell(at: hand) }
            }

        case .overhead:
            ankle = pt(108, 126); foot = pt(122, 129)
            knee = pt(110, 96)
            hip = pt(108, 68)
            shoulder = pt(108, 36)
            head = pt(108, 22)
            elbow = pt(116, 42 - 18 * t)
            hand = pt(112, 28 - 22 * t)
            if hasBarbell { drawBarbell(at: hand) }
            else if hasDumbbell { drawDumbbell(at: hand) }

        case .isolation:
            ankle = pt(108, 126); foot = pt(122, 129)
            knee = pt(110, 96)
            hip = pt(108, 68)
            shoulder = pt(108, 36)
            head = pt(108, 22)
            if id.contains("lateral") || id.contains("fly") {
                elbow = pt(108 + 20 * t, 54 - 16 * t)
                hand = pt(110 + 38 * t, 70 - 34 * t)
            } else if id.contains("tricep") || id.contains("pressdown") || id.contains("skull") {
                elbow = pt(112, 52)
                hand = pt(122 + 8 * t, 42 + 26 * t)
            } else {
                // Curl
                elbow = pt(110, 56)
                hand = pt(116 + 10 * sin(t * .pi), 74 - 34 * t)
            }
            drawDumbbell(at: hand)

        case .core:
            if id.contains("hanging") {
                var bar = Path(); bar.move(to: pt(62, 18)); bar.addLine(to: pt(158, 18))
                c.stroke(bar, with: .color(Color.white.opacity(0.35)), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                hand = pt(104, 20); elbow = pt(104, 38); shoulder = pt(104, 54); head = pt(104, 42)
                hip = pt(104, 86)
                knee = pt(106 + 28 * t, 108 - 22 * t)
                ankle = pt(106 + 44 * t, 126 - 36 * t); foot = pt(ankle.x + 8, ankle.y)
            } else {
                // Crisp athletic plank / hollow hold
                let pulse = 3 * t
                foot = pt(54, 128); ankle = pt(58, 124)
                knee = pt(86, 116 - pulse)
                hip = pt(112, 106 - pulse)
                shoulder = pt(146, 98 - pulse)
                head = pt(162, 94 - pulse)
                elbow = pt(144, 124)
                hand = pt(160, 126)
            }

        case .walk, .run, .cycle, .sport:
            let stride = sin(cycle * .pi * 2)
            hip = pt(110, 68 - abs(stride) * 4)
            shoulder = pt(114, 36 - abs(stride) * 4)
            head = pt(118, 22 - abs(stride) * 4)
            knee = pt(110 + 18 * stride, 96 - max(0, stride) * 8)
            ankle = pt(108 + 26 * stride, 124 - max(0, -stride) * 10)
            foot = pt(ankle.x + 10, ankle.y + 3)
            backKnee = pt(110 - 18 * stride, 96 - max(0, -stride) * 8)
            backAnkle = pt(108 - 26 * stride, 124 - max(0, stride) * 10)
            elbow = pt(112 - 14 * stride, 54)
            hand = pt(124 - 16 * stride, 62 - stride * 8)

        case .mobility:
            let reach = t
            ankle = pt(110, 126); foot = pt(124, 129)
            knee = pt(112, 96)
            hip = pt(108, 68)
            shoulder = pt(108 + 8 * reach, 36 + 6 * reach)
            head = pt(shoulder.x + 3, shoulder.y - 14)
            elbow = pt(shoulder.x + 14, shoulder.y - 10 * reach)
            hand = pt(shoulder.x + 26, shoulder.y - 26 * reach)
        }

        // Draw back leg (depth-shaded) if split stance or stride
        if let bk = backKnee, let ba = backAnkle {
            drawLimb(from: hip, to: bk, startW: 12, endW: 9, fill: backFill, rim: false)
            drawLimb(from: bk, to: ba, startW: 8.5, endW: 6, fill: backFill, rim: false)
        }

        // Front leg (highlighted in mint when target zone is .legs)
        let legColor = (zone == .legs) ? muscleGlow : bodyFill
        drawLimb(from: hip, to: knee, startW: 13.5, endW: 9.5, fill: legColor)
        drawLimb(from: knee, to: ankle, startW: 9, endW: 6.2, fill: zone == .legs ? bodyFill.opacity(0.9) : bodyFill)
        drawLimb(from: ankle, to: foot, startW: 6, endW: 4.5, fill: bodyFill, rim: false)

        // Athletic Torso (tapered chest-to-waist with target muscle glow)
        let torsoColor: Color = (zone == .chest || zone == .back || zone == .core) ? muscleGlow : bodyFill
        drawLimb(from: shoulder, to: hip, startW: 17, endW: 12.5, fill: torsoColor)

        // Head
        drawHead(head)

        // Front arm (highlighted in mint when target zone is .arms or .shoulders)
        let upperArmColor: Color = (zone == .arms || zone == .shoulders) ? muscleGlow : bodyFill
        let forearmColor: Color = (zone == .arms) ? muscleGlow : bodyFill
        drawLimb(from: shoulder, to: elbow, startW: 9.2, endW: 7.2, fill: upperArmColor)
        drawLimb(from: elbow, to: hand, startW: 6.8, endW: 5.2, fill: forearmColor)
    }
}
