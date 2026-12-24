import Combine
import Foundation

struct StoryReadingProgress {
    let pages: [PuzzleLevel]
    let nextPuzzleIndex: Int?

    var isComplete: Bool { !pages.isEmpty && nextPuzzleIndex == nil }
}

final class ProgressStore: ObservableObject {
    /// UI-visible progress only. Publishing invalidates every observing view.
    @Published private(set) var snapshot: ProgressSnapshot

    /// Resume boards are persistence-only. Board saves run inside SwiftUI view
    /// updates (onAppear / onChange / onDisappear / deinit), so they must never publish.
    private var activePuzzles: [String: ActivePuzzle]

    /// Big-picture cells finished, keyed by picture ID. Stored under its own
    /// defaults key so story progress format is untouched.
    @Published private(set) var bigPictureCells: [String: Set<Int>] = [:]

    private let defaults: UserDefaults?
    private let storageKey: String
    private let bigPictureStorageKey = "puzzle-tales.bigpicture.v1"
    private let encoder = JSONEncoder()

    /// Pass nil for a session that must not read or write saved progress.
    init(
        defaults: UserDefaults? = .standard,
        storageKey: String = "puzzle-tales.progress.v1"
    ) {
        self.defaults = defaults
        self.storageKey = storageKey

        // Local decoder: a closure capturing self here runs before init completes.
        let decoder = JSONDecoder()
        let loaded = defaults?.data(forKey: storageKey)
            .flatMap { try? decoder.decode(ProgressSnapshot.self, from: $0) }
        self.activePuzzles = loaded?.activePuzzleByLevelID ?? [:]
        self.snapshot = loaded.map {
            ProgressSnapshot(
                starsByLevelID: $0.starsByLevelID,
                bestComboByLevelID: $0.bestComboByLevelID,
                lastResultByLevelID: $0.lastResultByLevelID
            )
        } ?? .empty
        if let data = defaults?.data(forKey: bigPictureStorageKey),
           let decoded = try? decoder.decode([String: [Int]].self, from: data) {
            self.bigPictureCells = decoded.mapValues { Set($0) }
        }
    }

    // MARK: - Big pictures

    func completedCells(for picture: BigPicture) -> Set<Int> {
        // Union with star records so a cell finished through the puzzle
        // engine always counts, even if this store was not yet synced.
        var cells = bigPictureCells[picture.id] ?? []
        for cell in picture.cells where isCompleted(picture.levelID(forCell: cell.index)) {
            cells.insert(cell.index)
        }
        return cells
    }

    func markCellCompleted(_ index: Int, for picture: BigPicture) {
        var cells = bigPictureCells[picture.id] ?? []
        guard cells.insert(index).inserted else { return }
        bigPictureCells[picture.id] = cells
        persistBigPictureCells()
    }

    private func persistBigPictureCells() {
        guard let defaults else { return }
        let plain = bigPictureCells.mapValues { Array($0).sorted() }
        guard let data = try? encoder.encode(plain) else { return }
        defaults.set(data, forKey: bigPictureStorageKey)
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
        activePuzzles[levelID]
    }

    /// Called after every move, on a timer, and whenever the puzzle screen goes away.
    func saveActivePuzzle(_ puzzle: ActivePuzzle, for levelID: String) {
        guard !levelID.isEmpty else { return }
        activePuzzles[levelID] = puzzle
        persist()
    }

    /// A finished level has no run to resume; its picture is shown instead.
    func clearActivePuzzle(for levelID: String) {
        guard activePuzzles.removeValue(forKey: levelID) != nil else { return }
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
        activePuzzles.removeValue(forKey: levelID)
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
        activePuzzles.removeValue(forKey: levelID)
        persist()
    }

    func resetAll() {
        snapshot = .empty
        activePuzzles = [:]
        bigPictureCells = [:]
        defaults?.removeObject(forKey: storageKey)
        defaults?.removeObject(forKey: bigPictureStorageKey)
    }

    private func persist() {
        guard let defaults else { return }
        // Disk format is unchanged: merge the unpublished resume boards on write.
        var disk = snapshot
        disk.activePuzzleByLevelID = activePuzzles
        guard let data = try? encoder.encode(disk) else { return }
        defaults.set(data, forKey: storageKey)
    }
}