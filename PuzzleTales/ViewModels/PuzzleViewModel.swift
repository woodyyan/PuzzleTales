import Foundation
import SwiftUI
import UIKit
import Combine

@MainActor
final class PuzzleViewModel: ObservableObject {
    let story: Story
    let level: PuzzleLevel

    @Published private(set) var image: UIImage?
    @Published private(set) var boardSize: CGSize = .zero
    @Published private(set) var grid = GridSize(columns: PuzzleEngine.minimumGridSize, rows: PuzzleEngine.minimumGridSize)
    /// `slots[position] = pieceID`. Every cell always holds one piece.
    @Published private(set) var slots: [Int] = []
    /// `groupID[position]`: pieces sharing an id are merged into one block.
    @Published private(set) var groupID: [Int] = []
    @Published private(set) var draggingPositions: Set<Int> = []
    @Published private(set) var dragTranslation: CGSize = .zero
    @Published private(set) var hintedPositions: Set<Int> = []
    @Published private(set) var elapsedSeconds = 0
    @Published private(set) var moveCount = 0
    /// Consecutive moves that produced a new merge; resets on any other drop.
    @Published private(set) var combo = 0
    /// Highest combo reached in this attempt.
    @Published private(set) var bestCombo = 0
    /// Set when this attempt beat the stored combo record for the level.
    @Published private(set) var isNewComboRecord = false
    /// Bumped on every merge so the board can play a pop/burst at that spot.
    @Published private(set) var mergeEvent = MergeEvent()
    @Published var isPreviewPresented = false
    /// Puzzle solved; the board stays visible as the finished picture.
    @Published private(set) var isCompleted = false
    /// True when this screen was opened on an already-completed level: the
    /// finished picture is shown with no celebration, and only an explicit
    /// replay starts a new shuffle.
    @Published private(set) var isReviewingCompletion = false
    /// Action bar visible under the settled, frozen picture. Toggled by tapping
    /// the picture and hidden automatically after a few idle seconds.
    @Published var isCompletionChromeVisible = false
    /// Run details (stars, time, moves, combo) drawer, opened from the caption.
    @Published var isCompletionDetailsPresented = false
    /// Bumped only when a puzzle is solved by the player, so the reveal plays
    /// once per completion and never on rotation or while reviewing.
    @Published private(set) var completionAnimationToken = 0

    private var groups: [[Int]] = []
    /// The unfinished board loaded at init, or written by `saveProgress()`.
    private var activePuzzle: ActivePuzzle?

    var pieceSize: CGSize {
        PuzzleEngine.pieceSize(boardSize: boardSize, grid: grid)
    }

    var pieceCount: Int {
        slots.count
    }

    /// Pieces sitting in their final cell.
    var placedCount: Int {
        slots.enumerated().filter { $0.offset == $0.element }.count
    }

    /// `piecePositions[pieceID] = position`.
    var piecePositions: [Int] {
        PuzzleEngine.positions(for: slots)
    }

    var formattedTime: String {
        let minutes = elapsedSeconds / 60
        let seconds = elapsedSeconds % 60
        return String(format: "%d:%02d", minutes, seconds)
    }

    var completionStars: Int {
        PuzzleEngine.stars(moves: moveCount, pieceCount: pieceCount)
    }

    /// In review mode the saved best rating is shown, not a recomputed one.
    var displayStars: Int {
        isReviewingCompletion ? progressStore.stars(for: level.id) : completionStars
    }

    /// Levels completed by older builds have no stored time / move counts.
    var showsRunStats: Bool {
        !isReviewingCompletion || progressStore.lastResult(for: level.id) != nil
    }

    /// Motion effects are suppressed by the in-app switch or the system setting.
    var reduceMotionEnabled: Bool {
        reduceMotion() || UIAccessibility.isReduceMotionEnabled
    }

    var storedBestCombo: Int {
        progressStore.bestCombo(for: level.id)
    }

    /// How many pieces are still unmerged (used to calm the effects at the end).
    var remainingGroups: Int {
        groups.count
    }

    struct MergeEvent: Equatable {
        var token = 0
        /// Board-space centre of the newly joined block, for the particle burst.
        var point: CGPoint = .zero
        /// Board cells the moved block now occupies, for the pop animation.
        var positions: Set<Int> = []
        /// Combo reached by this merge.
        var combo = 0
    }

    private let imageStore: StoryImageStore
    private let progressStore: ProgressStore
    /// Captured at init so a replay in this screen never re-enters review mode.
    private let opensCompletedPuzzle: Bool
    private let hapticsService: HapticsService
    private let soundService: SoundService
    private let hapticsEnabled: () -> Bool
    private let soundEnabled: () -> Bool
    private let reduceMotion: () -> Bool
    private var timer: Timer?
    private var hintTask: Task<Void, Never>?

    convenience init(
        story: Story,
        level: PuzzleLevel,
        imageStore: StoryImageStore,
        progressStore: ProgressStore,
        hapticsEnabled: @escaping () -> Bool = { true },
        soundEnabled: @escaping () -> Bool = { true },
        reduceMotion: @escaping () -> Bool = { false }
    ) {
        self.init(
            story: story,
            level: level,
            imageStore: imageStore,
            progressStore: progressStore,
            hapticsService: HapticsService(),
            soundService: SoundService.shared,
            hapticsEnabled: hapticsEnabled,
            soundEnabled: soundEnabled,
            reduceMotion: reduceMotion
        )
    }

    init(
        story: Story,
        level: PuzzleLevel,
        imageStore: StoryImageStore,
        progressStore: ProgressStore,
        hapticsService: HapticsService,
        soundService: SoundService = .shared,
        hapticsEnabled: @escaping () -> Bool = { true },
        soundEnabled: @escaping () -> Bool = { true },
        reduceMotion: @escaping () -> Bool = { false }
    ) {
        self.story = story
        self.level = level
        self.imageStore = imageStore
        self.progressStore = progressStore
        self.opensCompletedPuzzle = progressStore.isCompleted(level.id)
        self.activePuzzle = progressStore.activePuzzle(for: level.id)
        self.hapticsService = hapticsService
        self.soundService = soundService
        self.hapticsEnabled = hapticsEnabled
        self.soundEnabled = soundEnabled
        self.reduceMotion = reduceMotion
        self.image = imageStore.image(named: level.imageName)
    }

    // Runs on the main actor, so the timer and hint task can be cleaned up safely.
    isolated deinit {
        timer?.invalidate()
        hintTask?.cancel()
        // Last-chance save if the view is torn down without a disappear event.
        saveProgress()
    }

    func configureBoard(availableSize: CGSize) {
        let aspect = image.map { $0.size } ?? PuzzleLevel.defaultImageAspect
        let fittedSize = PuzzleEngine.fittedBoardSize(availableSize: availableSize, imageAspect: aspect)
        guard fittedSize.width > 0, fittedSize.height > 0 else { return }

        if fittedSize != boardSize {
            boardSize = fittedSize
            if slots.isEmpty {
                // An unfinished board wins over the completed-picture review: the
                // player may be replaying a solved level and left mid-shuffle.
                if let saved = activePuzzle, saved.isPlayable {
                    restore(saved)
                } else {
                    // A corrupt or stale save must never leave a stuck board.
                    activePuzzle = nil
                    progressStore.clearActivePuzzle(for: level.id)
                    if opensCompletedPuzzle {
                        presentCompletedPuzzle(reviewing: true)
                    } else {
                        startNewPuzzle()
                    }
                }
            } else if isCompleted {
                // Rotation must not reshuffle a finished picture.
                showSolvedPicture()
            } else {
                resizeKeepingProgress()
            }
        }
    }

    /// Explicit "Replay" / "Shuffle": starts over and immediately saves the new board.
    func restart() {
        isReviewingCompletion = false
        startNewPuzzle()
    }

    /// Writes the current board to disk. Called after every move, periodically
    /// while the clock runs, and whenever the puzzle screen goes away.
    func saveProgress() {
        guard !isCompleted, !slots.isEmpty, !PuzzleEngine.isSolved(slots) else { return }
        let state = ActivePuzzle(
            columns: grid.columns,
            rows: grid.rows,
            slots: slots,
            moves: moveCount,
            seconds: elapsedSeconds,
            combo: combo,
            bestCombo: bestCombo
        )
        activePuzzle = state
        progressStore.saveActivePuzzle(state, for: level.id)
    }

    // MARK: - Dragging (whole group moves together)

    func dragChanged(position: Int, translation: CGSize) {
        guard !isCompleted, slots.indices.contains(position) else { return }

        if draggingPositions.isEmpty {
            guard groupID.indices.contains(position), groups.indices.contains(groupID[position]) else { return }
            draggingPositions = Set(groups[groupID[position]])
            playSound { $0.playPickup() }
            hapticsService.playPickup(enabled: hapticsEnabled())
        }
        dragTranslation = translation
    }

    func dragEnded(position: Int, translation: CGSize) {
        if isCompleted {
            // The finished picture is for admiring: taps and drags do nothing,
            // the action bar stays put.
            return
        }
        guard !draggingPositions.isEmpty, groupID.indices.contains(position) else {
            resetDrag(animated: false)
            return
        }

        let group = groups[groupID[position]]
        let moved = abs(translation.width) > PuzzleEngine.dragThreshold
            || abs(translation.height) > PuzzleEngine.dragThreshold
        let size = pieceSize

        guard moved, size.width > 0, size.height > 0 else {
            playSound { $0.playDrop() }
            resetDrag(animated: true)
            return
        }

        let columnOffset = Int((translation.width / size.width).rounded())
        let rowOffset = Int((translation.height / size.height).rounded())

        guard let result = PuzzleEngine.translateGroup(
            slots,
            grid: grid,
            group: group,
            columnOffset: columnOffset,
            rowOffset: rowOffset
        ) else {
            // Zero move or off the board: spring back with a soft thud.
            playSound { $0.playBounce() }
            hapticsService.playBounce(enabled: hapticsEnabled())
            resetDrag(animated: true)
            return
        }

        withAnimation(.spring(response: 0.26, dampingFraction: 0.82)) {
            apply(slots: result.slots)
            draggingPositions = []
            dragTranslation = .zero
        }
        moveCount += 1
        hintedPositions = []

        if result.merged {
            combo += 1
            bestCombo = max(bestCombo, combo)
            playSound { $0.playMerge(combo: self.combo) }
            hapticsService.playMerge(combo: combo, enabled: hapticsEnabled())

            if !reduceMotion() {
                let landed = landedPositions(for: group, columnOffset: columnOffset, rowOffset: rowOffset)
                mergeEvent = MergeEvent(
                    token: mergeEvent.token + 1,
                    point: center(of: landed),
                    positions: Set(landed),
                    combo: combo
                )
            }
        } else {
            combo = 0
            if result.brokeApart {
                playSound { $0.playBreak() }
            } else {
                playSound { $0.playDrop() }
            }
        }

        if PuzzleEngine.isSolved(slots) {
            completePuzzle()
        } else {
            saveProgress()
        }
    }

    /// Board cells the moved block occupies after the move.
    private func landedPositions(for group: [Int], columnOffset: Int, rowOffset: Int) -> [Int] {
        let columns = max(grid.columns, 1)
        return group.compactMap { position in
            let row = position / columns + rowOffset
            let column = position % columns + columnOffset
            guard row >= 0, row < grid.rows, column >= 0, column < columns else { return nil }
            return row * columns + column
        }
    }

    /// Centre of a set of cells in board coordinates, where particles appear.
    private func center(of positions: [Int]) -> CGPoint {
        guard !positions.isEmpty else { return .zero }
        let size = pieceSize
        let columns = max(grid.columns, 1)
        var total = CGPoint.zero
        for position in positions {
            total.x += (CGFloat(position % columns) + 0.5) * size.width
            total.y += (CGFloat(position / columns) + 0.5) * size.height
        }
        return CGPoint(x: total.x / CGFloat(positions.count), y: total.y / CGFloat(positions.count))
    }

    private func playSound(_ effect: (SoundService) -> Void) {
        guard soundEnabled() else { return }
        effect(soundService)
    }

    // MARK: - Completion chrome

    /// Called once the reveal has settled (or immediately when reviewing an
    /// already-finished picture). The action bar then stays visible.
    func revealCompletionChrome() {
        guard isCompleted else { return }
        isCompletionChromeVisible = true
    }

    func openCompletionDetails() {
        guard isCompleted else { return }
        isCompletionDetailsPresented = true
    }

    func closeCompletionDetails() {
        isCompletionDetailsPresented = false
    }

    private func resetCompletionChrome() {
        isCompletionChromeVisible = false
        isCompletionDetailsPresented = false
    }

    // MARK: - Hint

    func showHint() {
        let positions = PuzzleEngine.hintPositions(slots)
        guard !positions.isEmpty else { return }
        hintedPositions = Set(positions)

        hintTask?.cancel()
        hintTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 1_100_000_000)
            guard !Task.isCancelled else { return }
            self?.hintedPositions = []
        }
    }

    // MARK: - Private

    private func resetDrag(animated: Bool) {
        if animated {
            withAnimation(.spring(response: 0.24, dampingFraction: 0.8)) {
                draggingPositions = []
                dragTranslation = .zero
            }
        } else {
            draggingPositions = []
            dragTranslation = .zero
        }
    }

    private func apply(slots newSlots: [Int]) {
        slots = newSlots
        let result = PuzzleEngine.computeGroups(newSlots, grid: grid)
        groups = result.groups
        groupID = result.groupID
    }

    private func gridForNewBoard() -> GridSize {
        if story.pages.count == 12,
           let levelIndex = story.pages.firstIndex(where: { $0.id == level.id }),
           let grid = PuzzleEngine.storyGrid(levelIndex: levelIndex, boardSize: boardSize) {
            return grid
        }
        return PuzzleEngine.adaptiveGrid(
            maxColumns: level.maxColumns,
            maxRows: level.maxRows,
            boardSize: boardSize
        )
    }

    private func startNewPuzzle() {
        guard boardSize.width > 0, boardSize.height > 0 else { return }

        grid = gridForNewBoard()
        apply(slots: PuzzleEngine.shuffledSlots(count: grid.pieceCount))
        draggingPositions = []
        dragTranslation = .zero
        hintedPositions = []
        moveCount = 0
        elapsedSeconds = 0
        combo = 0
        bestCombo = 0
        isNewComboRecord = false
        mergeEvent = MergeEvent()
        isCompleted = false
        isReviewingCompletion = false
        resetCompletionChrome()
        startTimer()
        // The freshly shuffled board is the new resume point.
        saveProgress()
    }

    /// Reopen an unfinished level exactly where it was left, clock included.
    private func restore(_ saved: ActivePuzzle) {
        grid = GridSize(columns: saved.columns, rows: saved.rows)
        apply(slots: saved.slots)
        draggingPositions = []
        dragTranslation = .zero
        hintedPositions = []
        moveCount = saved.moves
        elapsedSeconds = saved.seconds
        combo = saved.combo
        bestCombo = saved.bestCombo
        isNewComboRecord = false
        mergeEvent = MergeEvent()
        isCompleted = false
        isReviewingCompletion = false
        resetCompletionChrome()
        activePuzzle = saved
        startTimer()
    }

    /// Open a finished level as the assembled picture, with its saved results.
    private func presentCompletedPuzzle(reviewing: Bool) {
        guard boardSize.width > 0, boardSize.height > 0 else { return }
        stopTimer()

        let result = progressStore.lastResult(for: level.id)
        moveCount = result?.moves ?? 0
        elapsedSeconds = result?.seconds ?? 0
        bestCombo = result?.bestCombo ?? progressStore.bestCombo(for: level.id)
        combo = 0
        isNewComboRecord = false
        resetCompletionChrome()
        // Set before the picture is shown so the view sees both flags together
        // and skips the reveal animation for a reopened level.
        isReviewingCompletion = reviewing
        showSolvedPicture()
    }

    /// Lay out every piece for review. Resizing a just-finished run keeps
    /// its original grid so the move-to-piece ratio and star rating stay fixed.
    private func showSolvedPicture() {
        if slots.isEmpty {
            grid = gridForNewBoard()
        }
        apply(slots: Array(0..<grid.pieceCount))
        draggingPositions = []
        dragTranslation = .zero
        hintedPositions = []
        mergeEvent = MergeEvent()
        isCompleted = true
    }

    /// Rotation / split view: the grid stays fixed so no progress is lost.
    /// Only piece sizes change, which are derived from `boardSize`.
    private func resizeKeepingProgress() {
        resetDrag(animated: false)
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.elapsedSeconds += 1
                // Moves and screen dismissal save immediately; this only keeps
                // the elapsed clock reasonably fresh without writing every tick.
                if self.elapsedSeconds % 5 == 0 { self.saveProgress() }
            }
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func completePuzzle() {
        isCompleted = true
        isReviewingCompletion = false
        activePuzzle = nil
        stopTimer()
        let stars = completionStars
        progressStore.recordResult(
            levelID: level.id,
            stars: stars,
            moves: moveCount,
            seconds: elapsedSeconds,
            bestCombo: bestCombo
        )
        isNewComboRecord = progressStore.recordBestCombo(levelID: level.id, combo: bestCombo)
        resetCompletionChrome()
        completionAnimationToken += 1
        playSound { $0.playWin() }
        hapticsService.playCompletion(enabled: hapticsEnabled())
    }
}