import Combine
import Foundation

struct StoryReadingProgress {
    let pages: [PuzzleLevel]
    let nextPuzzleIndex: Int?

    var isComplete: Bool { !pages.isEmpty && nextPuzzleIndex == nil }
}

final class ProgressStore: ObservableObject {
    @Published private(set) var snapshot: ProgressSnapshot

    private let defaults: UserDefaults?
    private let storageKey: String
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    /// Pass nil for a session that must not read or write saved progress.
    init(
        defaults: UserDefaults? = .standard,
        storageKey: String = "puzzle-tales.progress.v1"
    ) {
        self.defaults = defaults
        self.storageKey = storageKey

        guard
            let data = defaults?.data(forKey: storageKey),
            let snapshot = try? decoder.decode(ProgressSnapshot.self, from: data)
        else {
            self.snapshot = .empty
            return
        }

        self.snapshot = snapshot
    }

    func stars(for levelID: String) -> Int {
        snapshot.starsByLevelID[levelID] ?? 0
    }

    func isCompleted(_ levelID: String) -> Bool {
        stars(for: levelID) > 0
    }

    func isUnlocked(levelIndex: Int, in story: Story) -> Bool {
        guard story.pages.indices.contains(levelIndex) else { return false }
        guard levelIndex > 0 else { return true }
        return isCompleted(story.pages[levelIndex - 1].id)
    }

    func completedCount(in story: Story) -> Int {
        story.pages.filter { isCompleted($0.id) }.count
    }

    func readingProgress(in story: Story) -> StoryReadingProgress {
        var pages: [PuzzleLevel] = []
        var nextPuzzleIndex: Int?
        for (index, page) in story.pages.enumerated() {
            if isCompleted(page.id) {
                pages.append(page)
            } else if nextPuzzleIndex == nil {
                nextPuzzleIndex = index
            }
        }
        return StoryReadingProgress(pages: pages, nextPuzzleIndex: nextPuzzleIndex)
    }

    func bestCombo(for levelID: String) -> Int {
        snapshot.bestComboByLevelID[levelID] ?? 0
    }

    /// Results of the most recent completed run, used when reopening a finished puzzle.
    func lastResult(for levelID: String) -> LevelResult? {
        snapshot.lastResultByLevelID[levelID]
    }

    // MARK: - Unfinished boards

    func activePuzzle(for levelID: String) -> ActivePuzzle? {
        snapshot.activePuzzleByLevelID[levelID]
    }

    /// Called after every move, on a timer, and whenever the puzzle screen goes away.
    func saveActivePuzzle(_ puzzle: ActivePuzzle, for levelID: String) {
        guard !levelID.isEmpty else { return }
        snapshot.activePuzzleByLevelID[levelID] = puzzle
        persist()
    }

    /// A finished level has no run to resume; its picture is shown instead.
    func clearActivePuzzle(for levelID: String) {
        guard snapshot.activePuzzleByLevelID.removeValue(forKey: levelID) != nil else { return }
        persist()
    }

    /// Stores the finished run. The best star rating still only ever improves.
    func recordResult(levelID: String, stars: Int, moves: Int, seconds: Int, bestCombo: Int) {
        guard !levelID.isEmpty else { return }
        let normalizedStars = min(max(stars, 1), 3)

        snapshot.lastResultByLevelID[levelID] = LevelResult(
            stars: normalizedStars,
            moves: moves,
            seconds: seconds,
            bestCombo: bestCombo
        )
        // Finishing a level retires its unfinished board.
        snapshot.activePuzzleByLevelID.removeValue(forKey: levelID)
        if normalizedStars > self.stars(for: levelID) {
            snapshot.starsByLevelID[levelID] = normalizedStars
        }
        persist()
    }

    /// Stores the result and reports whether it is a new combo record.
    @discardableResult
    func recordBestCombo(levelID: String, combo: Int) -> Bool {
        guard !levelID.isEmpty, combo > 0 else { return false }
        guard combo > self.bestCombo(for: levelID) else { return false }
        snapshot.bestComboByLevelID[levelID] = combo
        persist()
        return true
    }

    func recordCompletion(levelID: String, stars: Int) {
        guard !levelID.isEmpty else { return }
        let normalizedStars = min(max(stars, 1), 3)
        let currentStars = self.stars(for: levelID)
        guard normalizedStars > currentStars else { return }

        snapshot.starsByLevelID[levelID] = normalizedStars
        snapshot.activePuzzleByLevelID.removeValue(forKey: levelID)
        persist()
    }

    func resetAll() {
        snapshot = .empty
        defaults?.removeObject(forKey: storageKey)
    }

    private func persist() {
        guard let defaults, let data = try? encoder.encode(snapshot) else { return }
        defaults.set(data, forKey: storageKey)
    }
}