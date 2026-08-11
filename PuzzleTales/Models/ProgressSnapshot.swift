import Foundation

struct ProgressSnapshot: Codable, Equatable {
    var starsByLevelID: [String: Int]

    static let empty = ProgressSnapshot(starsByLevelID: [:])
}
