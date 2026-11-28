import ActivityKit
import Foundation

struct WorkoutActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let language: String
        let moveName: String
        let nextName: String
        let currentSet: Int
        let setCount: Int
        let completed: Int
        let total: Int
        let restEnd: Date?
        let superset: Bool
    }
    let sessionID: UUID
}
