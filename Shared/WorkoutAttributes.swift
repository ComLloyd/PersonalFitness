import ActivityKit
import Foundation
struct WorkoutAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var completed: Int
        var planned: Int
        var paused: Bool
        var restUntil: Date?
    }
    var workoutID: UUID
    var title: String
}
