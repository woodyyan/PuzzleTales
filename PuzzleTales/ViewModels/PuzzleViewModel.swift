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
    @Published var isPreviewPresented = false
    /// Puzzle solved; the board stays visible as the finished picture.
    @Published private(set) var isCompleted = false
    /// Completion panel expanded (true) or collapsed to a floating bar (false).
    @Published var isCompletionPresented = false

    private var groups: [[Int]] = []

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

    private let imageStore: StoryImageStore
    private let progressStore: ProgressStore
    private let hapticsService: HapticsService
    private let hapticsEnabled: () -> Bool
    private var timer: Timer?
    private var hintTask: Task<Void, Never>?

    convenience init(
        story: Story,
        level: PuzzleLevel,
        imageStore: StoryImageStore,
        progressStore: ProgressStore,
        hapticsEnabled: @escaping () -> Bool = { true }
    ) {
        self.init(
            story: story,
            level: level,
            imageStore: imageStore,
            progressStore: progressStore,
            hapticsService: HapticsService(),
            hapticsEnabled: hapticsEnabled
        )
    }

    init(
        story: Story,
        level: PuzzleLevel,
        imageStore: StoryImageStore,
        progressStore: ProgressStore,
        hapticsService: HapticsService,
        hapticsEnabled: @escaping () -> Bool = { true }
    ) {
        self.story = story
        self.level = level
        self.imageStore = imageStore
        self.progressStore = progressStore
        self.hapticsService = hapticsService
        self.hapticsEnabled = hapticsEnabled
        self.image = imageStore.image(named: level.imageName)
    }

    deinit {
        timer?.invalidate()
        hintTask?.cancel()
    }

    func configureBoard(availableSize: CGSize) {
        let aspect = image.map { $0.size } ?? PuzzleLevel.defaultImageAspect
        let fittedSize = PuzzleEngine.fittedBoardSize(availableSize: availableSize, imageAspect: aspect)
        guard fittedSize.width > 0, fittedSize.height > 0 else { return }

        if fittedSize != boardSize {
            boardSize = fittedSize
            if slots.isEmpty || isCompleted {
                startNewPuzzle()
            } else {
                resizeKeepingProgress()
            }
        }
    }

    func restart() {
        startNewPuzzle()
    }

    // MARK: - Dragging (whole group moves together)

    func dragChanged(position: Int, translation: CGSize) {
        guard !isCompleted, slots.indices.contains(position) else { return }

        if draggingPositions.isEmpty {
            guard groupID.indices.contains(position), groups.indices.contains(groupID[position]) else { return }
            draggingPositions = Set(groups[groupID[position]])
        }
        dragTranslation = translation
    }

    func dragEnded(position: Int, translation: CGSize) {
        if isCompleted {
            // Tapping the finished picture brings the story panel back.
            showCompletionPanel()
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
            // Zero move or off the board: spring back.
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
            hapticsService.playSnap(enabled: hapticsEnabled())
        }

        if PuzzleEngine.isSolved(slots) {
            completePuzzle()
        }
    }

    // MARK: - Completion panel

    func showCompletionPanel() {
        guard isCompleted else { return }
        withAnimation(.spring(response: 0.36, dampingFraction: 0.86)) {
            isCompletionPresented = true
        }
    }

    func hideCompletionPanel() {
        withAnimation(.spring(response: 0.36, dampingFraction: 0.86)) {
            isCompletionPresented = false
        }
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

    private func startNewPuzzle() {
        guard boardSize.width > 0, boardSize.height > 0 else { return }

        grid = PuzzleEngine.adaptiveGrid(
            maxColumns: level.maxColumns,
            maxRows: level.maxRows,
            boardSize: boardSize
        )
        apply(slots: PuzzleEngine.shuffledSlots(count: grid.pieceCount))
        draggingPositions = []
        dragTranslation = .zero
        hintedPositions = []
        moveCount = 0
        elapsedSeconds = 0
        isCompleted = false
        isCompletionPresented = false
        startTimer()
    }

    /// Rotation / split view: keep the current game if the grid is unchanged.
    private func resizeKeepingProgress() {
        let newGrid = PuzzleEngine.adaptiveGrid(
            maxColumns: level.maxColumns,
            maxRows: level.maxRows,
            boardSize: boardSize
        )
        if newGrid != grid {
            startNewPuzzle()
        } else {
            resetDrag(animated: false)
        }
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.elapsedSeconds += 1
            }
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func completePuzzle() {
        isCompleted = true
        stopTimer()
        let stars = completionStars
        progressStore.recordCompletion(levelID: level.id, stars: stars)
        hapticsService.playCompletion(enabled: hapticsEnabled())
        withAnimation(.spring(response: 0.42, dampingFraction: 0.86).delay(0.25)) {
            isCompletionPresented = true
        }
    }
}