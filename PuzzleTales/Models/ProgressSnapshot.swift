import Foundation

/// The last finished run of a level. Lets a completed puzzle reopen as the
/// finished picture with its original results instead of a fresh shuffle.
struct LevelResult: Codable, Equatable {
    var stars: Int
    var moves: Int
    var seconds: Int
    var bestCombo: Int
}

/// A puzzle that was left unfinished. Stored per level so every story page can
/// be resumed independently, including after the app is terminated.
struct ActivePuzzle: Codable, Equatable {
    var columns: Int
    var rows: Int
    /// `slots[position] = pieceID`
    var slots: [Int]
    var moves: Int
    var seconds: Int
    var combo: Int
    var bestCombo: Int

    /// Rejects corrupt or incompatible saves instead of rendering a broken board.
    var isPlayable: Bool {
        let count = columns * rows
        guard columns > 0, rows > 0, slots.count == count else { return false }
        guard moves >= 0, seconds >= 0, combo >= 0, bestCombo >= 0 else { return false }
        guard Set(slots).count == count, slots.allSatisfy({ $0 >= 0 && $0 < count }) else { return false }
        return !PuzzleEngine.isSolved(slots)
    }
}

struct ProgressSnapshot: Codable, Equatable {
    var starsByLevelID: [String: Int]
    /// Highest combo streak reached per level, used for the "new record" line.
    var bestComboByLevelID: [String: Int]
    /// Most recent completed run per level; absent for levels finished by older builds.
    var lastResultByLevelID: [String: LevelResult]
    /// Unfinished boards, keyed by level ID. Cleared when a level is solved.
    var activePuzzleByLevelID: [String: ActivePuzzle]

    init(
        starsByLevelID: [String: Int],
        bestComboByLevelID: [String: Int] = [:],
        lastResultByLevelID: [String: LevelResult] = [:],
        activePuzzleByLevelID: [String: ActivePuzzle] = [:]
    ) {
        self.starsByLevelID = starsByLevelID
        self.bestComboByLevelID = bestComboByLevelID
        self.lastResultByLevelID = lastResultByLevelID
        self.activePuzzleByLevelID = activePuzzleByLevelID
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        starsByLevelID = try container.decodeIfPresent([String: Int].self, forKey: .starsByLevelID) ?? [:]
        // Older saves have no combo records, finished-run details or active boards.
        bestComboByLevelID = try container.decodeIfPresent([String: Int].self, forKey: .bestComboByLevelID) ?? [:]
        lastResultByLevelID = try container.decodeIfPresent([String: LevelResult].self, forKey: .lastResultByLevelID) ?? [:]
        activePuzzleByLevelID = try container.decodeIfPresent([String: ActivePuzzle].self, forKey: .activePuzzleByLevelID) ?? [:]
    }

    static let empty = ProgressSnapshot(starsByLevelID: [:])
}
