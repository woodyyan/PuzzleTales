import Foundation
import Testing
import UIKit
@testable import PuzzleTales

@MainActor
struct PuzzleProgressTests {
    private let level = PuzzleLevel(
        id: "progress-level",
        imageName: "missing-image.webp",
        maxColumns: 4,
        maxRows: 5,
        caption: "An unfinished page",
        hotspot: nil
    )
    private let boardSize = CGSize(width: 400, height: 600)

    private func makeStore(
        defaults: UserDefaults = UserDefaults(suiteName: UUID().uuidString)!,
        key: String = "active-puzzle"
    ) -> ProgressStore {
        ProgressStore(defaults: defaults, storageKey: key)
    }

    private func makeViewModel(
        _ store: ProgressStore, level: PuzzleLevel? = nil, story existingStory: Story? = nil
    ) -> PuzzleViewModel {
        let page = level ?? self.level
        let story = existingStory ?? Story(
            id: "progress-story",
            title: "Progress story",
            subtitle: "Subtitle",
            coverImage: "missing-cover.webp",
            pages: [page]
        )
        return PuzzleViewModel(
            story: story,
            level: page,
            imageStore: StoryImageStore(repository: StoryRepository()),
            progressStore: store,
            hapticsEnabled: { false },
            soundEnabled: { false },
            reduceMotion: { true }
        )
    }

    /// A valid, unfinished 4x5 board.
    private func board(
        slots: [Int]? = nil,
        columns: Int = 4,
        rows: Int = 5,
        moves: Int = 7,
        seconds: Int = 33
    ) -> ActivePuzzle {
        var permutation = Array(0..<columns * rows)
        permutation.swapAt(0, 1)
        return ActivePuzzle(
            columns: columns,
            rows: rows,
            slots: slots ?? permutation,
            moves: moves,
            seconds: seconds,
            combo: 2,
            bestCombo: 4
        )
    }

    // MARK: - Validation

    @Test func playableStatesAcceptOnlyUnsolvedPermutations() {
        #expect(board().isPlayable)
        #expect(!board(slots: Array(0..<20)).isPlayable)          // already solved
        #expect(!board(slots: Array(repeating: 3, count: 20)).isPlayable) // duplicates
        #expect(!board(slots: [1, 0]).isPlayable)                  // wrong size
        #expect(!board(slots: []).isPlayable)
        #expect(!board(moves: -1).isPlayable)
    }

    // MARK: - Restore

    @Test func unfinishedBoardRestoresSlotsTimeMovesAndGrid() {
        let saved = board()
        let store = makeStore()
        store.saveActivePuzzle(saved, for: level.id)

        let viewModel = makeViewModel(store)
        viewModel.configureBoard(availableSize: boardSize)

        #expect(viewModel.slots == saved.slots)
        #expect(viewModel.grid == GridSize(columns: 4, rows: 5))
        #expect(viewModel.moveCount == 7)
        #expect(viewModel.formattedTime == "0:33")
        #expect(viewModel.bestCombo == 4)
        #expect(!viewModel.isCompleted)
        #expect(!viewModel.isReviewingCompletion)
        #expect(viewModel.showsRunStats)
    }

    @Test func boardSurvivesAWholeNewStoreInstance() {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let key = "restart-progress"
        let saved = board()
        makeStore(defaults: defaults, key: key).saveActivePuzzle(saved, for: level.id)

        // A fresh store reads UserDefaults again, as after an app relaunch.
        let store = makeStore(defaults: defaults, key: key)
        let viewModel = makeViewModel(store)
        viewModel.configureBoard(availableSize: boardSize)

        #expect(viewModel.slots == saved.slots)
        #expect(viewModel.moveCount == saved.moves)
    }

    @Test func activeBoardWinsOverCompletedPictureReview() {
        let store = makeStore()
        store.recordResult(levelID: level.id, stars: 3, moves: 12, seconds: 42, bestCombo: 4)
        let saved = board()
        store.saveActivePuzzle(saved, for: level.id)

        let viewModel = makeViewModel(store)
        viewModel.configureBoard(availableSize: boardSize)

        #expect(!viewModel.isCompleted)
        #expect(!viewModel.isReviewingCompletion)
        #expect(viewModel.slots == saved.slots)
    }

    @Test func completedPictureReviewStillWorksWithoutActiveBoard() {
        let store = makeStore()
        store.recordResult(levelID: level.id, stars: 3, moves: 12, seconds: 42, bestCombo: 4)

        let viewModel = makeViewModel(store)
        viewModel.configureBoard(availableSize: boardSize)

        #expect(viewModel.isCompleted)
        #expect(viewModel.isReviewingCompletion)
        #expect(PuzzleEngine.isSolved(viewModel.slots))
    }

    @Test func endgameResumesLegacyBoardButReplayUsesSeventyPieces() throws {
        let story = try #require(StoryRepository().loadStories().first { $0.id == "rooftopgarden" })
        let page = story.pages[10]
        let store = makeStore()
        store.recordResult(levelID: page.id, stars: 3, moves: 50, seconds: 120, bestCombo: 4)
        let legacy = board(columns: 6, rows: 9)
        store.saveActivePuzzle(legacy, for: page.id)

        let viewModel = makeViewModel(store, level: page, story: story)
        viewModel.configureBoard(availableSize: CGSize(width: 360, height: 540))
        #expect(viewModel.pieceCount == 54)
        #expect(viewModel.slots == legacy.slots)
        #expect(viewModel.moveCount == legacy.moves)

        viewModel.restart()
        #expect(viewModel.grid == GridSize(columns: 7, rows: 10))
        #expect(viewModel.pieceCount == 70)
        #expect(store.activePuzzle(for: page.id)?.slots.count == 70)
        #expect(store.lastResult(for: page.id)?.moves == 50)
        #expect(store.stars(for: page.id) == 3)

        let shuffled = viewModel.slots
        viewModel.configureBoard(availableSize: CGSize(width: 280, height: 360))
        #expect(viewModel.slots == shuffled)
        #expect(viewModel.pieceCount == 70)
    }

    @Test func tenPageStoriesKeepTheLegacyGrid() throws {
        let story = try #require(StoryRepository().loadStories().first { $0.id == "deep" })
        let page = try #require(story.pages.last)
        let viewModel = makeViewModel(makeStore(), level: page, story: story)
        viewModel.configureBoard(availableSize: boardSize)
        #expect(viewModel.grid == PuzzleEngine.adaptiveGrid(
            maxColumns: page.maxColumns, maxRows: page.maxRows, boardSize: viewModel.boardSize
        ))
    }

    @Test func debugProgressDoesNotTouchNormalSaves() {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let regular = ProgressStore(defaults: defaults)
        regular.recordResult(levelID: level.id, stars: 2, moves: 50, seconds: 120, bestCombo: 4)
        let scratch = ProgressStore(defaults: nil)
        #expect(scratch.stars(for: level.id) == 0)
        scratch.recordResult(levelID: level.id, stars: 3, moves: 35, seconds: 100, bestCombo: 6)
        #expect(scratch.stars(for: level.id) == 3)
        #expect(ProgressStore(defaults: defaults).stars(for: level.id) == 2)
    }

    @Test(arguments: [0, 1, 5, 12]) func readerIncludesOnlyCompletedPages(completedCount: Int) throws {
        let story = try #require(StoryRepository().loadStories().first { $0.id == "rooftopgarden" })
        let store = ProgressStore(defaults: nil)
        for page in story.pages.prefix(completedCount).reversed() {
            store.recordCompletion(levelID: page.id, stars: 1)
        }
        if completedCount < story.pages.count {
            let next = story.pages[completedCount]
            #expect(store.isUnlocked(levelIndex: completedCount, in: story))
            store.saveActivePuzzle(board(), for: next.id)
        }

        let reading = store.readingProgress(in: story)
        #expect(reading.pages == Array(story.pages.prefix(completedCount)))
        #expect(reading.nextPuzzleIndex == (completedCount == story.pages.count ? nil : completedCount))
        #expect(reading.isComplete == (completedCount == story.pages.count))
    }

    @Test func readerKeepsCompletedPagesAcrossAReplayOrGap() throws {
        let story = try #require(StoryRepository().loadStories().first { $0.id == "rooftopgarden" })
        let store = ProgressStore(defaults: nil)
        store.recordCompletion(levelID: story.pages[2].id, stars: 1)
        store.recordCompletion(levelID: story.pages[0].id, stars: 1)
        store.saveActivePuzzle(board(), for: story.pages[0].id)

        let reading = store.readingProgress(in: story)
        #expect(reading.pages == [story.pages[0], story.pages[2]])
        #expect(reading.nextPuzzleIndex == 1)
        #expect(!reading.isComplete)
    }

    // MARK: - Saving

    @Test func newShuffleIsImmediatelySavedAsResumePoint() {
        let store = makeStore()
        let viewModel = makeViewModel(store)
        viewModel.configureBoard(availableSize: boardSize)

        let saved = store.activePuzzle(for: level.id)
        #expect(saved?.slots == viewModel.slots)
        #expect(saved?.moves == 0)
        #expect(saved?.isPlayable == true)
    }

    @Test func moveAutomaticallyPersistsTheNewBoard() {
        let store = makeStore()
        let viewModel = makeViewModel(store)
        viewModel.configureBoard(availableSize: boardSize)

        let size = viewModel.pieceSize
        let offsets = [
            CGSize(width: size.width, height: 0),
            CGSize(width: -size.width, height: 0),
            CGSize(width: 0, height: size.height),
            CGSize(width: 0, height: -size.height)
        ]

        // Any legal one-cell move is enough; not every group can move in each direction.
        search: for position in viewModel.slots.indices {
            for offset in offsets {
                viewModel.dragChanged(position: position, translation: .zero)
                viewModel.dragEnded(position: position, translation: offset)
                if viewModel.moveCount > 0 { break search }
            }
        }

        #expect(viewModel.moveCount > 0)
        let saved = store.activePuzzle(for: level.id)
        #expect(saved?.slots == viewModel.slots)
        #expect(saved?.moves == viewModel.moveCount)
    }

    @Test func explicitSaveCapturesElapsedTime() {
        let store = makeStore()
        let viewModel = makeViewModel(store)
        viewModel.configureBoard(availableSize: boardSize)
        viewModel.saveProgress()

        #expect(store.activePuzzle(for: level.id)?.seconds == viewModel.elapsedSeconds)
    }

    @Test func restartOverwritesTheSavedBoard() {
        let store = makeStore()
        let viewModel = makeViewModel(store)
        viewModel.configureBoard(availableSize: boardSize)
        let first = viewModel.slots

        viewModel.restart()
        let second = viewModel.slots

        #expect(second != first)
        #expect(store.activePuzzle(for: level.id)?.slots == second)
        let reopened = makeViewModel(store)
        reopened.configureBoard(availableSize: boardSize)
        #expect(reopened.slots == second)
    }

    @Test func finishingALevelRemovesItsActiveBoard() {
        let store = makeStore()
        store.saveActivePuzzle(board(), for: level.id)
        store.recordResult(levelID: level.id, stars: 2, moves: 30, seconds: 88, bestCombo: 3)

        #expect(store.activePuzzle(for: level.id) == nil)
        let viewModel = makeViewModel(store)
        viewModel.configureBoard(availableSize: boardSize)
        #expect(viewModel.isCompleted)
        #expect(viewModel.isReviewingCompletion)
    }

    // MARK: - Robustness

    @Test func corruptSaveIsDiscardedAndReplaced() {
        let store = makeStore()
        store.saveActivePuzzle(board(slots: Array(repeating: 2, count: 20)), for: level.id)

        let viewModel = makeViewModel(store)
        viewModel.configureBoard(availableSize: boardSize)

        #expect(!viewModel.slots.isEmpty)
        #expect(!PuzzleEngine.isSolved(viewModel.slots))
        #expect(store.activePuzzle(for: level.id)?.slots == viewModel.slots)
    }

    @Test func solvedSaveIsDiscarded() {
        let store = makeStore()
        store.saveActivePuzzle(board(slots: Array(0..<20)), for: level.id)

        let viewModel = makeViewModel(store)
        viewModel.configureBoard(availableSize: boardSize)

        #expect(!viewModel.isCompleted)
        #expect(!PuzzleEngine.isSolved(viewModel.slots))
    }

    @Test func olderSavesWithoutActiveBoardsStillLoad() {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        defaults.set(Data(#"{"starsByLevelID":{"mail-01":3}}"#.utf8), forKey: "old")
        let store = ProgressStore(defaults: defaults, storageKey: "old")

        #expect(store.activePuzzle(for: "mail-01") == nil)
        let viewModel = makeViewModel(store)
        viewModel.configureBoard(availableSize: boardSize)
        #expect(!PuzzleEngine.isSolved(viewModel.slots))
    }

    @Test func eachLevelKeepsItsOwnBoard() {
        let store = makeStore()
        let other = PuzzleLevel(
            id: "progress-level-2",
            imageName: "missing-image.webp",
            maxColumns: 4,
            maxRows: 5,
            caption: "Another page",
            hotspot: nil
        )
        let firstSaved = board()
        var secondSaved = board(columns: 3, rows: 3, moves: 11, seconds: 61)
        secondSaved.slots.swapAt(4, 5)

        store.saveActivePuzzle(firstSaved, for: level.id)
        store.saveActivePuzzle(secondSaved, for: other.id)

        #expect(store.activePuzzle(for: level.id) == firstSaved)
        #expect(store.activePuzzle(for: other.id) == secondSaved)

        let firstViewModel = makeViewModel(store)
        firstViewModel.configureBoard(availableSize: boardSize)
        #expect(firstViewModel.slots == firstSaved.slots)

        let secondViewModel = makeViewModel(store, level: other)
        secondViewModel.configureBoard(availableSize: boardSize)
        #expect(secondViewModel.slots == secondSaved.slots)
        #expect(secondViewModel.grid == GridSize(columns: 3, rows: 3))
    }

    @Test func resizingNeverReshufflesAnUnfinishedBoard() {
        let saved = board()
        let store = makeStore()
        store.saveActivePuzzle(saved, for: level.id)
        let viewModel = makeViewModel(store)
        viewModel.configureBoard(availableSize: boardSize)

        viewModel.configureBoard(availableSize: CGSize(width: 600, height: 400))

        #expect(viewModel.slots == saved.slots)
        #expect(viewModel.grid == GridSize(columns: saved.columns, rows: saved.rows))
        #expect(store.activePuzzle(for: level.id)?.slots == saved.slots)
    }
}
