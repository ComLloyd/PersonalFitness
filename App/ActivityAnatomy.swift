import SwiftUI

enum ActivityAnatomy {
    static let names = [
        "chest": "Pectorals",
        "frontDelts": "Anterior deltoids",
        "sideDelts": "Lateral deltoids",
        "rearDelts": "Posterior deltoids",
        "biceps": "Biceps",
        "triceps": "Triceps",
        "forearms": "Forearms",
        "abdominals": "Rectus abdominis",
        "obliques": "Obliques",
        "quadriceps": "Quadriceps",
        "hipFlexors": "Hip flexors",
        "adductors": "Hip adductors",
        "abductors": "Hip abductors",
        "tibialis": "Tibialis anterior",
        "calves": "Calves",
        "hamstrings": "Hamstrings",
        "glutes": "Gluteals",
        "lats": "Latissimus dorsi",
        "traps": "Trapezius",
        "rhomboids": "Rhomboids",
        "spinalErectors": "Spinal erectors"
    ]

    struct Patch {
        let key: String
        let path: Path
    }

    // Athletic human anatomy vector geometry in a 240 × 500 viewport (center x = 120).
    static let viewWidth: CGFloat = 240
    static let viewHeight: CGFloat = 500

    static func smooth(_ xy: [CGFloat]) -> Path {
        let p = stride(from: 0, to: xy.count - 1, by: 2).map { CGPoint(x: xy[$0], y: xy[$0 + 1]) }
        var path = Path()
        guard let a = p.first, let b = p.last else { return path }
        path.move(to: CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2))
        for i in p.indices {
            let next = p[(i + 1) % p.count]
            path.addQuadCurve(to: CGPoint(x: (p[i].x + next.x) / 2, y: (p[i].y + next.y) / 2), control: p[i])
        }
        path.closeSubpath()
        return path
    }

    static let mirror = CGAffineTransform(translationX: viewWidth, y: 0).scaledBy(x: -1, y: 1)

    static func bilateral(_ xy: [CGFloat]) -> Path {
        var p = smooth(xy)
        p.addPath(smooth(xy).applying(mirror))
        return p
    }

    static var shell: Path {
        var p = Path()
        // Sculpted head & jawline
        p.addPath(smooth([
            120, 12, 134, 15, 141, 26, 140, 40, 134, 52, 126, 58, 120, 60,
            114, 58, 106, 52, 100, 40, 99, 26, 106, 15
        ]))
        // Neck, shoulders, athletic torso, tapered waist, pelvis
        p.addPath(smooth([
            108, 55, 132, 55,
            134, 70, 156, 78, 174, 86, 179, 104,
            173, 128, 161, 156, 154, 182, 161, 212,
            165, 236, 154, 254, 120, 260,
            86, 254, 75, 236, 79, 212, 86, 182,
            79, 156, 67, 128, 61, 104, 66, 86, 84, 78, 106, 70
        ]))
        // Sculpted bilateral arms & hands
        p.addPath(bilateral([
            74, 86, 58, 92, 50, 110, 46, 136, 40, 164, 34, 192,
            27, 220, 21, 240, 18, 256, 23, 266, 30, 264, 34, 248,
            39, 252, 42, 244, 44, 226, 51, 200, 60, 172, 68, 142, 76, 114
        ]))
        // Sculpted bilateral legs & feet
        p.addPath(bilateral([
            78, 226, 114, 246, 118, 266, 114, 304, 107, 336, 106, 356,
            110, 384, 105, 418, 98, 452, 103, 472, 105, 484, 84, 488,
            72, 482, 78, 464, 82, 434, 76, 396, 75, 360, 78, 336,
            70, 298, 68, 260
        ]))
        return p
    }

    static var anatomicalLines: Path {
        var p = Path()
        // Subtle centerline & clavicle cue lines
        p.move(to: CGPoint(x: 120, y: 74))
        p.addLine(to: CGPoint(x: 120, y: 222))
        return p
    }

    static func patches(rear: Bool) -> [Patch] {
        var result: [Patch] = []
        if rear {
            let rows: [(String, [CGFloat])] = [
                // Diamond trapezius (upper + mid + lower)
                ("traps", [119, 64, 105, 70, 82, 82, 96, 94, 109, 118, 116, 144, 119, 152]),
                // Posterior deltoid
                ("rearDelts", [80, 82, 64, 88, 56, 102, 56, 118, 69, 112, 84, 96]),
                // Infraspinatus / rhomboids scapular pocket
                ("rhomboids", [108, 96, 90, 92, 82, 106, 89, 124, 108, 134, 113, 114]),
                // Sweeping V-taper lats
                ("lats", [83, 110, 70, 124, 74, 152, 86, 178, 104, 192, 112, 158, 100, 136]),
                // Lumbar erector spinae columns
                ("spinalErectors", [118, 154, 106, 162, 104, 192, 102, 214, 115, 218, 119, 196]),
                // Triceps horseshoe
                ("triceps", [68, 114, 57, 122, 49, 146, 46, 168, 56, 172, 68, 152, 74, 124]),
                // Posterior forearm extensors
                ("forearms", [46, 172, 40, 188, 32, 216, 28, 236, 36, 238, 48, 212, 56, 178]),
                // Upper lateral gluteus medius (abductors)
                ("abductors", [92, 206, 78, 214, 72, 236, 78, 244, 88, 224, 102, 214]),
                // Sculpted gluteus maximus
                ("glutes", [118, 216, 98, 218, 82, 232, 78, 254, 88, 272, 112, 270, 118, 256]),
                // Hamstrings posterior thigh bellies
                ("hamstrings", [80, 276, 96, 278, 113, 276, 110, 310, 102, 344, 91, 346, 81, 318]),
                // Sculpted twin-head gastrocnemius calves
                ("calves", [92, 356, 103, 358, 108, 382, 104, 412, 95, 434, 87, 430, 80, 402, 82, 374])
            ]
            result = rows.map { Patch(key: $0.0, path: bilateral($0.1)) }
        } else {
            let rows: [(String, [CGFloat])] = [
                // Upper trapezius collar
                ("traps", [112, 65, 102, 71, 86, 79, 98, 84, 113, 82]),
                // Fan-shaped pectoralis major
                ("chest", [117, 86, 98, 84, 80, 92, 76, 110, 84, 125, 104, 130, 117, 122]),
                // Anterior deltoid
                ("frontDelts", [84, 84, 70, 88, 63, 100, 65, 116, 76, 108, 83, 94]),
                // Lateral deltoid cap
                ("sideDelts", [65, 90, 56, 100, 52, 116, 52, 130, 60, 124, 64, 106]),
                // Biceps spindle
                ("biceps", [68, 118, 59, 126, 52, 150, 49, 168, 58, 172, 69, 154, 75, 128]),
                // Forearm brachioradialis + flexors
                ("forearms", [48, 172, 41, 188, 33, 214, 28, 236, 35, 238, 49, 212, 57, 178]),
                // External obliques & serratus flank
                ("obliques", [82, 132, 95, 138, 100, 162, 102, 190, 96, 206, 86, 192, 84, 164]),
                // Hip flexors / TFL wedge (cleanly above quads)
                ("hipFlexors", [89, 204, 102, 211, 110, 226, 104, 234, 91, 224, 83, 214]),
                // Hip abductors outer crest (cleanly lateral to hip flexors & quads)
                ("abductors", [81, 218, 74, 232, 72, 250, 77, 256, 82, 236, 85, 225]),
                // Quadriceps (cleanly below hip flexors, medial to abductors, lateral to adductors)
                ("quadriceps", [86, 236, 99, 245, 104, 274, 100, 314, 94, 340, 86, 344, 77, 322, 74, 286, 78, 256]),
                // Hip adductors medial thigh (cleanly medial to quads)
                ("adductors", [110, 240, 117, 260, 113, 298, 106, 324, 103, 304, 106, 268]),
                // Tibialis anterior lateral shin
                ("tibialis", [86, 356, 96, 358, 98, 392, 93, 428, 89, 450, 83, 448, 82, 416, 80, 382])
            ]
            result = rows.map { Patch(key: $0.0, path: bilateral($0.1)) }
            // Clean segmented rectus abdominis (4 paired tiers)
            let abTiers: [(CGFloat, CGFloat)] = [(132, 14), (149, 14), (166, 15), (184, 20)]
            for (y, h) in abTiers {
                let inset: CGFloat = y > 180 ? 4 : 0
                result.append(Patch(
                    key: "abdominals",
                    path: bilateral([117, y, 103 + inset, y + 1.5, 101 + inset, y + h * 0.5, 104 + inset, y + h, 117, y + h - 1])
                ))
            }
        }
        return result
    }
}
