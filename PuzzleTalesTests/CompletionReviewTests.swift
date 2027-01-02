import Foundation
import Testing
import UIKit
@testable import PuzzleTales

@MainActor
struct CompletionReviewTests {
    private let level = PuzzleLevel(
        id: "review-level",
        imageName: "missing-image.webp",
        maxColumns: 4,
        maxRows: 5,
        caption: "A finished page",
        hotspot: nil
    )

    private func makeStore(completed: Bool = false) -> ProgressStore {
        let store = ProgressStore(
            defaults: UserDefaults(suiteName: UUID().uuidString)!,
            storageKey: "review-progress"
        )
        if completed {
            store.recordResult(levelID: level.id, stars: 3, moves: 12, seconds: 42, bestCombo: 4)
        }
        return store
    }

    private func makeViewModel(store: ProgressStore) -> PuzzleViewModel {
        let story = Story(
            id: "review-story",
            title: "Review story",
            subtitle: "Subtitle",
            coverImage: "missing-cover.webp",
            pages: [level]
        )
        return PuzzleViewModel(
            story: story,
            level: level,
            imageStore: StoryImageStore(repository: StoryRepository()),
            progressStore: store,
            hapticsEnabled: { false },
            soundEnabled: { false },
            reduceMotion: { true }
        )
    }

    @Test func lastRunIsPersistedAndBestStarsAreKept() {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let key = "last-run"
        let store = ProgressStore(defaults: defaults, storageKey: key)

        store.recordResult(levelID: "a", stars: 3, moves: 12, seconds: 42, bestCombo: 4)
        #expect(store.lastResult(for: "a") == LevelResult(stars: 3, moves: 12, seconds: 42, bestCombo: 4))

        store.recordResult(levelID: "a", stars: 1, moves: 50, seconds: 99, bestCombo: 2)
        #expect(store.stars(for: "a") == 3)
        #expect(store.lastResult(for: "a") == LevelResult(stars: 1, moves: 50, seconds: 99, bestCombo: 2))
        #expect(ProgressStore(defaults: defaults, storageKey: key).lastResult(for: "a")?.seconds == 99)
    }

    @Test func olderSavesWithoutRunDetailsStillLoad() {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        defaults.set(Data(#"{"starsByLevelID":{"mail-01":3}}"#.utf8), forKey: "old")
        let store = ProgressStore(defaults: defaults, storageKey: "old")

        #expect(store.isCompleted("mail-01"))
        #expect(store.lastResult(for: "mail-01") == nil)
    }

    @Test func completedLevelOpensAsFinishedPicture() {
        let viewModel = makeViewModel(store: makeStore(completed: true))
        viewModel.configureBoard(availableSize: CGSize(width: 400, height: 600))

        #expect(viewModel.isCompleted)
        #expect(viewModel.isReviewingCompletion)
        #expect(!viewModel.isCompletionDetailsPresented)
        #expect(PuzzleEngine.isSolved(viewModel.slots))
        #expect(viewModel.displayStars == 3)
        #expect(viewModel.moveCount == 12)
        #expect(viewModel.formattedTime == "0:42")
        #expect(viewModel.showsRunStats)
    }

    @Test func completionRevealStartsOnlyOnceAndSettlesPermanently() {
        var phase = CompletionRevealPhase.pending
        let started = phase.begin()
        #expect(started)
        #expect(phase == .revealing)
        let duplicateStart = phase.begin()
        #expect(!duplicateStart)

        // Normal end, cancellation, timeout and a tap all use the same
        // terminal state. Late animation work cannot re-hide the controls.
        phase.settle()
        #expect(phase == .settled)
        let restarted = phase.begin()
        #expect(!restarted)
        phase.settle()
        #expect(phase == .settled)
    }

    @Test func completionReviewCanSettleWithoutStartingAnimation() {
        var phase = CompletionRevealPhase.pending
        phase.settle()
        #expect(phase == .settled)
        let restarted = phase.begin()
        #expect(!restarted)
    }

    @Test func onlyExplicitReplayReshufflesFinishedPuzzle() {
        let viewModel = makeViewModel(store: makeStore(completed: true))
        viewModel.configureBoard(availableSize: CGSize(width: 400, height: 600))

        // Re-entering / resizing must never start a new game.
        viewModel.configureBoard(availableSize: CGSize(width: 600, height: 400))
        #expect(viewModel.isCompleted)
        #expect(PuzzleEngine.isSolved(viewModel.slots))

        viewModel.restart()
        #expect(!viewModel.isCompleted)
        #expect(!viewModel.isReviewingCompletion)
        #expect(!PuzzleEngine.isSolved(viewModel.slots))
    }

    @Test func unfinishedLevelStillStartsShuffled() {
        let viewModel = makeViewModel(store: makeStore())
        viewModel.configureBoard(availableSize: CGSize(width: 400, height: 600))

        #expect(!viewModel.isCompleted)
        #expect(!viewModel.isReviewingCompletion)
        #expect(!viewModel.slots.isEmpty)
        #expect(!PuzzleEngine.isSolved(viewModel.slots))
    }

    @Test func completedLevelWithoutRunDetailsHidesRunStats() {
        let store = makeStore()
        store.recordCompletion(levelID: level.id, stars: 2)
        let viewModel = makeViewModel(store: store)
        viewModel.configureBoard(availableSize: CGSize(width: 400, height: 600))

        #expect(viewModel.isReviewingCompletion)
        #expect(!viewModel.showsRunStats)
        #expect(viewModel.displayStars == 2)
    }
}
