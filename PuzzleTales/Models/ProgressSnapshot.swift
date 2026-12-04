import Foundation

/// The last finished run of a level. Lets a completed puzzle reopen as the
/// finished picture with its original results instead of a fresh shuffle.
struct LevelResult: Codable, Equatable {
    var stars: Int
    var moves: Int
    var seconds: Int
    var bestCombo: Int
}

struct ProgressSnapshot: Codable, Equatable {
    var starsByLevelID: [String: Int]
    /// Highest combo streak reached per level, used for the "new record" line.
    var bestComboByLevelID: [String: Int]
    /// Most recent completed run per level; absent for levels finished by older builds.
    var lastResultByLevelID: [String: LevelResult]

    init(
        starsByLevelID: [String: Int],
        bestComboByLevelID: [String: Int] = [:],
        lastResultByLevelID: [String: LevelResult] = [:]
    ) {
        self.starsByLevelID = starsByLevelID
        self.bestComboByLevelID = bestComboByLevelID
        self.lastResultByLevelID = lastResultByLevelID
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        starsByLevelID = try container.decodeIfPresent([String: Int].self, forKey: .starsByLevelID) ?? [:]
        // Older saves have no combo records or finished-run details.
        bestComboByLevelID = try container.decodeIfPresent([String: Int].self, forKey: .bestComboByLevelID) ?? [:]
        lastResultByLevelID = try container.decodeIfPresent([String: LevelResult].self, forKey: .lastResultByLevelID) ?? [:]
    }

    static let empty = ProgressSnapshot(starsByLevelID: [:])
}
