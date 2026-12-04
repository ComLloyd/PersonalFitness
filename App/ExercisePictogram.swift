import SwiftUI
import FitnessCore

/// Crisp, recognizable mint human-movement pictograms for Workout Detail & Recap timelines.
struct ExercisePictogram: View {
    let exercise: TrainingExercise?
    var size: CGFloat = 34

    private enum Pose {
        case hinge, pushUp, proneRaise, wallSit, sidePlank, plank, calfRaise,
             squat, lunge, pull, press, curl, cardio, stretch
    }

    private var pose: Pose {
        guard let exercise else { return .squat }
        let id = exercise.id.lowercased()
        let name = exercise.name.lowercased()
        if name.contains("wall sit") { return .wallSit }
        if name.contains("side plank") { return .sidePlank }
        if name.contains("plank") || name.contains("dead bug") || name.contains("hollow") || name.contains("bird dog") { return .plank }
        if name.contains("calf") || name.contains("heel raise") { return .calfRaise }
        if name.contains("prone") || name.contains("superman") || name.contains("w raise") || name.contains("y raise") || name.contains("swimmer") { return .proneRaise }
        if name.contains("push") || name.contains("dip") || name.contains("chest press") || name.contains("bench") { return .pushUp }
        if name.contains("hinge") || name.contains("deadlift") || name.contains("rdl") || name.contains("bridge") || name.contains("swing") || name.contains("good morning") { return .hinge }
        if name.contains("lunge") || name.contains("split squat") || name.contains("step-up") || name.contains("step up") { return .lunge }
        if name.contains("squat") || name.contains("goblet") || name.contains("thruster") { return .squat }
        if name.contains("row") || name.contains("pull") || name.contains("chin") || name.contains("face pull") { return .pull }
        if name.contains("press") || name.contains("raise") || name.contains("pike") { return .press }
        if name.contains("curl") || name.contains("extension") || name.contains("tricep") { return .curl }
        if exercise.movement.isEndurance || name.contains("run") || name.contains("jump") || name.contains("burpee") || name.contains("climber") || name.contains("march") || name.contains("jack") || id.contains("run") { return .cardio }
        if exercise.movement == .mobility || name.contains("stretch") || name.contains("mobility") || name.contains("opener") || name.contains("rotation") || name.contains("cat") { return .stretch }
        switch exercise.movement {
        case .hinge: return .hinge
        case .squat: return .squat
        case .lunge: return .lunge
        case .push: return .pushUp
        case .pull: return .pull
        case .overhead: return .press
        case .isolation: return .curl
        case .core: return .plank
        case .walk, .run, .cycle, .sport: return .cardio
        case .mobility: return .stretch
        }
    }

    var body: some View {
        Canvas { ctx, sz in
            let w = sz.width
            let h = sz.height
            let stroke = StrokeStyle(lineWidth: max(2.2, w * 0.085), lineCap: .round, lineJoin: .round)
            let thin = StrokeStyle(lineWidth: max(1.0, w * 0.032), lineCap: .round)
            let mint = Theme.mint
            let subtle = Theme.mint.opacity(0.45)

            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * w, y: y * h) }
            func head(_ x: CGFloat, _ y: CGFloat, r: CGFloat = 0.09) {
                let rad = r * w
                ctx.fill(Path(ellipseIn: CGRect(x: x * w - rad, y: y * h - rad, width: rad * 2, height: rad * 2)), with: .color(mint))
            }
            func seg(_ pts: [CGPoint]) {
                var path = Path()
                guard let first = pts.first else { return }
                path.move(to: first)
                for pt in pts.dropFirst() { path.addLine(to: pt) }
                ctx.stroke(path, with: .color(mint), style: stroke)
            }
            func floor(_ y: CGFloat = 0.90) {
                var path = Path()
                path.move(to: p(0.14, y))
                path.addLine(to: p(0.86, y))
                ctx.stroke(path, with: .color(subtle), style: thin)
            }

            switch pose {
            case .hinge:
                floor(0.90)
                head(0.72, 0.24)
                seg([p(0.62, 0.30), p(0.32, 0.44), p(0.46, 0.86)])
                seg([p(0.56, 0.36), p(0.42, 0.62)])
            case .pushUp:
                floor(0.86)
                head(0.80, 0.42)
                seg([p(0.72, 0.48), p(0.44, 0.62), p(0.20, 0.82)])
                seg([p(0.68, 0.50), p(0.74, 0.82)])
            case .proneRaise:
                head(0.50, 0.52)
                var wings = Path()
                wings.move(to: p(0.14, 0.44))
                wings.addQuadCurve(to: p(0.50, 0.66), control: p(0.30, 0.68))
                wings.addQuadCurve(to: p(0.86, 0.44), control: p(0.70, 0.68))
                ctx.stroke(wings, with: .color(mint), style: stroke)
            case .wallSit:
                var wall = Path()
                wall.move(to: p(0.26, 0.14))
                wall.addLine(to: p(0.26, 0.90))
                ctx.stroke(wall, with: .color(subtle), style: thin)
                head(0.42, 0.24)
                seg([p(0.40, 0.36), p(0.40, 0.62), p(0.70, 0.62), p(0.70, 0.88)])
            case .sidePlank:
                floor(0.86)
                head(0.78, 0.36)
                seg([p(0.70, 0.44), p(0.46, 0.62), p(0.18, 0.82)])
                seg([p(0.64, 0.48), p(0.72, 0.82)])
            case .plank:
                floor(0.84)
                head(0.82, 0.50)
                seg([p(0.74, 0.54), p(0.46, 0.58), p(0.18, 0.80)])
                seg([p(0.70, 0.56), p(0.72, 0.80)])
            case .calfRaise:
                floor(0.90)
                head(0.42, 0.18)
                seg([p(0.42, 0.30), p(0.42, 0.58), p(0.44, 0.82)])
                // Upward arrow on right
                var arrow = Path()
                arrow.move(to: p(0.70, 0.80))
                arrow.addLine(to: p(0.70, 0.56))
                arrow.move(to: p(0.62, 0.64))
                arrow.addLine(to: p(0.70, 0.56))
                arrow.addLine(to: p(0.78, 0.64))
                ctx.stroke(arrow, with: .color(mint), style: thin)
            case .squat:
                floor(0.90)
                head(0.56, 0.22)
                seg([p(0.52, 0.32), p(0.36, 0.58), p(0.64, 0.62), p(0.56, 0.86)])
                seg([p(0.50, 0.38), p(0.76, 0.44)])
            case .lunge:
                floor(0.90)
                head(0.50, 0.18)
                seg([p(0.50, 0.30), p(0.48, 0.56)])
                seg([p(0.48, 0.56), p(0.72, 0.62), p(0.72, 0.86)])
                seg([p(0.48, 0.56), p(0.32, 0.74), p(0.18, 0.86)])
            case .pull:
                head(0.50, 0.24)
                var bar = Path()
                bar.move(to: p(0.16, 0.14))
                bar.addLine(to: p(0.84, 0.14))
                ctx.stroke(bar, with: .color(subtle), style: thin)
                seg([p(0.50, 0.36), p(0.50, 0.66), p(0.44, 0.88)])
                seg([p(0.50, 0.66), p(0.58, 0.88)])
                seg([p(0.28, 0.16), p(0.36, 0.38), p(0.50, 0.38), p(0.64, 0.38), p(0.72, 0.16)])
            case .press:
                floor(0.90)
                head(0.50, 0.32)
                seg([p(0.50, 0.42), p(0.50, 0.68), p(0.42, 0.88)])
                seg([p(0.50, 0.68), p(0.58, 0.88)])
                seg([p(0.32, 0.14), p(0.36, 0.42), p(0.50, 0.42), p(0.64, 0.42), p(0.68, 0.14)])
            case .curl:
                floor(0.90)
                head(0.46, 0.18)
                seg([p(0.46, 0.30), p(0.46, 0.62), p(0.42, 0.88)])
                seg([p(0.46, 0.62), p(0.54, 0.88)])
                seg([p(0.48, 0.36), p(0.56, 0.54), p(0.70, 0.40)])
            case .cardio:
                head(0.60, 0.20)
                seg([p(0.54, 0.30), p(0.46, 0.56)])
                seg([p(0.46, 0.56), p(0.70, 0.64), p(0.78, 0.86)])
                seg([p(0.46, 0.56), p(0.28, 0.70), p(0.20, 0.84)])
                seg([p(0.30, 0.42), p(0.52, 0.36), p(0.74, 0.44)])
            case .stretch:
                floor(0.88)
                head(0.38, 0.34)
                var arc = Path()
                arc.move(to: p(0.22, 0.82))
                arc.addQuadCurve(to: p(0.78, 0.82), control: p(0.50, 0.28))
                ctx.stroke(arc, with: .color(mint), style: stroke)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
