import Foundation

struct ProgressSnapshot: Codable, Equatable {
    var starsByLevelID: [String: Int]
    /// Highest combo streak reached per level, used for the "new record" line.
    var bestComboByLevelID: [String: Int]

    init(starsByLevelID: [String: Int], bestComboByLevelID: [String: Int] = [:]) {
        self.starsByLevelID = starsByLevelID
        self.bestComboByLevelID = bestComboByLevelID
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        starsByLevelID = try container.decodeIfPresent([String: Int].self, forKey: .starsByLevelID) ?? [:]
        // Older saves have no combo records.
        bestComboByLevelID = try container.decodeIfPresent([String: Int].self, forKey: .bestComboByLevelID) ?? [:]
    }

    static let empty = ProgressSnapshot(starsByLevelID: [:])
}
