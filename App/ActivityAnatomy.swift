import SwiftUI

enum ActivityAnatomy {
    static let names = ["chest":"Pectorals", "frontDelts":"Anterior deltoids", "sideDelts":"Lateral deltoids", "rearDelts":"Posterior deltoids", "biceps":"Biceps", "triceps":"Triceps", "forearms":"Forearms", "abdominals":"Rectus abdominis", "obliques":"Obliques", "quadriceps":"Quadriceps", "hipFlexors":"Hip flexors", "adductors":"Hip adductors", "abductors":"Hip abductors", "tibialis":"Tibialis anterior", "calves":"Calves", "hamstrings":"Hamstrings", "glutes":"Gluteals", "lats":"Latissimus dorsi", "traps":"Trapezius", "rhomboids":"Rhomboids", "spinalErectors":"Spinal erectors"]
    struct Patch {
        let key: String
        let path: Path
    }
    // Original bilateral contour geometry, in a 200 × 430 viewport.
    static func smooth(_ xy: [CGFloat]) -> Path {
        let p = stride(from: 0, to: xy.count - 1, by: 2).map { CGPoint(x: xy[$0], y: xy[$0+1]) }
        var path = Path()
        guard let a = p.first, let b = p.last else { return path }
        path.move(to: CGPoint(x: (a.x+b.x)/2, y: (a.y+b.y)/2))
        for i in p.indices {
            let next = p[(i+1) % p.count]
            path.addQuadCurve(to: CGPoint(x: (p[i].x+next.x)/2, y: (p[i].y+next.y)/2), control: p[i])
        }
        path.closeSubpath()
        return path
    }
    static let mirror = CGAffineTransform(translationX: 200, y: 0).scaledBy(x: -1, y: 1)
    static func bilateral(_ xy: [CGFloat]) -> Path {
        var p = smooth(xy)
        p.addPath(smooth(xy).applying(mirror))
        return p
    }
    static var shell: Path {
        var p = Path(ellipseIn: CGRect(x: 83, y: 7, width: 34, height: 45))
        p.addPath(smooth([89,42, 111,42, 112,56, 135,65, 146,77, 143,101, 129,130, 124,153, 135,190, 129,212, 112,224, 100,229, 85,224, 69,210, 66,193, 76,153, 70,130, 57,98, 55,79, 64,67, 88,57]))
        p.addPath(bilateral([64,69, 52,73, 47,90, 43,109, 37,125, 34,146, 25,165, 20,190, 16,201, 12,214, 12,230, 16,233, 22,226, 26,214, 30,209, 28,219, 32,217, 37,204, 35,194, 45,176, 51,153, 61,132, 68,105, 72,83]))
        p.addPath(bilateral([71,185, 95,192, 100,214, 97,235, 91,271, 88,290, 90,312, 87,339, 80,370, 78,397, 85,406, 86,415, 68,418, 57,412, 66,394, 66,365, 61,335, 63,313, 66,291, 59,266, 56,235, 59,206]))
        return p
    }
    static func patches(rear: Bool) -> [Patch] {
        var rows: [(String, [CGFloat])]
        if rear {
            rows = [
                ("traps",[98,49, 88,57, 67,69, 81,79, 96,98, 99,107]),
                ("rearDelts",[69,68, 55,75, 49,89, 47,103, 58,98, 75,83]),
                ("rhomboids",[96,100, 81,79, 72,88, 79,100, 95,114]),
                ("lats",[72,90, 63,103, 71,126, 78,145, 91,155, 95,121, 87,110]),
                ("spinalErectors",[97,111, 91,131, 89,156, 82,174, 94,180, 99,163]),
                ("triceps",[58,99, 50,105, 39,130, 36,145, 43,148, 56,132, 65,103]),
                ("forearms",[38,148, 34,156, 26,172, 21,192, 26,197, 40,176, 48,151]),
                ("glutes",[92,170, 76,172, 63,190, 61,207, 71,218, 92,216, 99,206, 98,186]),
                ("abductors",[71,169, 63,180, 58,202, 62,207, 70,187, 79,173]),
                ("hamstrings",[62,213, 72,220, 94,217, 93,238, 88,263, 80,283, 72,276, 62,251]),
                ("calves",[73,292, 80,287, 86,303, 86,324, 76,350, 70,357, 65,333, 64,314])
            ]
        } else {
            rows = [
                ("chest",[97,70, 82,67, 69,73, 63,90, 70,101, 85,106, 97,100]),
                ("frontDelts",[71,69, 59,72, 53,84, 54,99, 63,89, 68,77]),
                ("sideDelts",[55,74, 49,81, 46,96, 44,108, 51,103, 54,90]),
                ("biceps",[58,96, 52,104, 44,123, 40,141, 45,145, 56,132, 65,108]),
                ("forearms",[39,144, 35,151, 28,165, 21,189, 24,197, 38,179, 48,152]),
                ("obliques",[69,105, 80,110, 84,127, 88,151, 83,163, 74,153, 75,138]),
                ("hipFlexors",[73,160, 82,165, 94,185, 91,202, 83,190, 68,177]),
                ("abductors",[68,174, 62,187, 58,205, 63,216, 72,194, 76,183]),
                ("quadriceps",[71,185, 82,195, 90,216, 84,247, 78,270, 72,279, 66,268, 60,239, 60,213]),
                ("adductors",[93,193, 99,212, 94,244, 84,269, 83,255, 90,225]),
                ("tibialis",[70,290, 78,291, 79,314, 75,343, 72,374, 68,382, 68,353, 64,319])
            ]
            for row in 0..<4 {
                let y = CGFloat(104 + row * 13)
                rows.append(("abdominals", [97,y, 86,y+1, 84,y+6, 87,y+12, 98,y+11]))
            }
        }
        return rows.map { Patch(key: $0.0, path: bilateral($0.1)) }
    }
}
