import SwiftUI

/// Original side-view diagrams. Each pose is drawn in local coordinates, independent of network access.
struct TrainingDemo: View {
    static let supported: Set<String> = [
        "squat", "chair-squat", "calf", "wall-push", "pushup",
        "hip-hinge", "bridge", "reverse-lunge", "plank"
    ]
    let exerciseID: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var playing = true
    @State private var freeze: Date?
    @ScaledMetric private var height = 156.0

    var body: some View {
        VStack(alignment: .leading) {
            TimelineView(.animation(minimumInterval: 1 / 24.0, paused: reduceMotion || !playing)) { time in
                Canvas { canvas, size in
                    let scale = min(size.width / 160, size.height / 120)
                    canvas.translateBy(x: (size.width - 160 * scale) / 2, y: (size.height - 120 * scale) / 2)
                    canvas.scaleBy(x: scale, y: scale)
                    let seconds = (freeze ?? time.date).timeIntervalSinceReferenceDate
                    let t = CGFloat(reduceMotion ? 1 : (1 - cos(seconds * .pi / 2)) / 2)
                    draw(in: &canvas, phase: t)
                }
            }
            .frame(height: height)
            .accessibilityHidden(true)
            if !reduceMotion {
                Button(playing ? "Pause demonstration" : "Play demonstration",
                       systemImage: playing ? "pause.circle" : "play.circle") {
                    playing.toggle()
                    freeze = playing ? nil : Date()
                }.font(.caption)
            }
        }
    }

    private func draw(in c: inout GraphicsContext, phase t: CGFloat) {
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        func line(_ pts: [CGPoint], _ color: Color, width: CGFloat) {
            var path = Path()
            guard let first = pts.first else { return }
            path.move(to: first)
            for p in pts.dropFirst() { path.addLine(to: p) }
            c.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        }
        line([point(8, 108), point(152, 108)], .secondary.opacity(0.4), width: 1.5)
        let foot, ankle, knee, hip, shoulder, elbow, hand, head: CGPoint
        switch exerciseID {
        case "bridge":
            foot = point(132, 105); ankle = point(122, 102); knee = point(109 + 2*t, 77 - 8*t)
            hip = point(76 + 2*t, 100 - 20*t); shoulder = point(45, 101); head = point(29, 98)
            elbow = point(57, 104); hand = point(75, 104)
        case "wall-push":
            line([point(123, 10), point(123, 108)], .secondary.opacity(0.45), width: 2)
            foot = point(62, 105); ankle = point(52, 102); knee = point(60 + 3*t, 84 + 2*t)
            hip = point(71 + 6*t, 63 + 3*t); shoulder = point(83 + 14*t, 37 + 6*t)
            head = point(88 + 14*t, 24 + 6*t); elbow = point(102 - t, 38 + 16*t); hand = point(121, 39)
        case "calf":
            foot = point(91, 105); ankle = point(78, 100 - 7*t); knee = point(78, 77 - 7*t)
            hip = point(76, 55 - 7*t); shoulder = point(78, 30 - 7*t); head = point(79, 17 - 7*t)
            elbow = point(80, 45 - 7*t); hand = point(82, 58 - 7*t)
        case "hip-hinge":
            foot = point(97, 105); ankle = point(82, 102); knee = point(83 + 3*t, 80 + t)
            hip = point(81 - 18*t, 57 + 8*t); shoulder = point(82 + 5*t, 30 + 20*t)
            head = point(84 + 11*t, 16 + 27*t); elbow = point(84 + 5*t, 46 + 18*t); hand = point(84 + 5*t, 59 + 18*t)
        case "pushup":
            foot = point(28, 105); ankle = point(32, 100); knee = point(55, 92 + 4*t)
            hip = point(77, 81 + 10*t); shoulder = point(106, 68 + 18*t)
            head = point(120, 62 + 18*t); elbow = point(100 - 4*t, 86 + 6*t); hand = point(108, 105)
        case "plank":
            let breath = 1.5 * t
            foot = point(28, 105); ankle = point(32, 100); knee = point(56, 94 + breath)
            hip = point(79, 88 + breath); shoulder = point(108, 86 + breath)
            head = point(122, 83 + breath); elbow = point(106, 104); hand = point(122, 105)
        case "reverse-lunge":
            let rearFoot = point(50 - 6*t, 105), rearKnee = point(62 - 4*t, 84 + 16*t)
            foot = point(106, 105); ankle = point(95, 102); knee = point(98 + 4*t, 80 + 4*t)
            hip = point(80 - 2*t, 56 + 20*t); shoulder = point(82 - 2*t, 29 + 20*t)
            head = point(83 - 2*t, 15 + 20*t); elbow = point(85, 45 + 20*t); hand = point(88, 59 + 20*t)
            line([rearFoot, rearKnee, hip], .accentColor.opacity(0.6), width: 4.5)
        case "chair-squat":
            line([point(48, 82), point(72, 82)], .secondary.opacity(0.5), width: 2.5)
            line([point(50, 82), point(50, 108)], .secondary.opacity(0.45), width: 2)
            line([point(70, 82), point(70, 108)], .secondary.opacity(0.45), width: 2)
            foot = point(98, 105); ankle = point(84, 102); knee = point(85 + 10*t, 80 + 4*t)
            hip = point(82 - 18*t, 56 + 23*t); shoulder = point(84 - 8*t, 30 + 23*t)
            head = point(86 - 6*t, 16 + 23*t); elbow = point(88 + 6*t, 45 + 14*t); hand = point(94 + 14*t, 56 - 2*t)
        default:
            foot = point(95, 105); ankle = point(80, 102); knee = point(81 + 13*t, 79 + 6*t)
            hip = point(80 - 14*t, 55 + 21*t); shoulder = point(82 - 4*t, 29 + 24*t)
            head = point(84 - 2*t, 15 + 26*t); elbow = point(88 + 7*t, 44 + 11*t); hand = point(91 + 16*t, 55 - 6*t)
        }
        line([foot, ankle, knee, hip], .accentColor, width: 5.5)
        line([hip, shoulder], .primary, width: 7)
        line([shoulder, elbow, hand], .accentColor, width: 4)
        c.fill(Path(ellipseIn: CGRect(x: head.x-6, y: head.y-6, width: 12, height: 12)), with: .color(.primary))
    }
}
