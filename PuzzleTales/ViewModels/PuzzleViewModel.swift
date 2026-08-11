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
    @Published private(set) var pieces: [PuzzlePiece] = []
    @Published private(set) var elapsedSeconds = 0
    @Published private(set) var moveCount = 0
    @Published private(set) var highlightedPieceID: Int?
    @Published var isPreviewPresented = false
    @Published var isCompletionPresented = false

    var pieceSize: CGSize {
        PuzzleEngine.pieceSize(boardSize: boardSize, grid: grid)
    }

    var placedCount: Int {
        pieces.filter(\.isPlaced).count
    }

    var formattedTime: String {
        let minutes = elapsedSeconds / 60
        let seconds = elapsedSeconds % 60
        return String(format: "%d:%02d", minutes, seconds)
    }

    var completionStars: Int {
        let pieceCount = max(pieces.count, 1)
        let excellentMoveLimit = pieceCount * 2
        let excellentTimeLimit = max(120, pieceCount * 8)
        let goodMoveLimit = pieceCount * 3
        let goodTimeLimit = max(240, pieceCount * 12)

        if moveCount <= excellentMoveLimit && elapsedSeconds <= excellentTimeLimit {
            return 3
        }

        if moveCount <= goodMoveLimit && elapsedSeconds <= goodTimeLimit {
            return 2
        }

        return 1
    }

    private let imageStore: StoryImageStore
    private let progressStore: ProgressStore
    private let hapticsService: HapticsService
    private let hapticsEnabled: () -> Bool
    private var dragStartCenters: [Int: CGPoint] = [:]
    private var timer: Timer?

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
    }

    func configureBoard(availableSize: CGSize) {
        let fittedSize = PuzzleEngine.fittedBoardSize(availableSize: availableSize)
        guard fittedSize.width > 0, fittedSize.height > 0 else { return }

        if fittedSize != boardSize {
            boardSize = fittedSize
            startNewPuzzle()
        }
    }

    func restart() {
        startNewPuzzle()
    }

    func dragChanged(pieceID: Int, translation: CGSize) {
        guard
            let index = pieces.firstIndex(where: { $0.id == pieceID }),
            !pieces[index].isPlaced
        else {
            return
        }

        let start = dragStartCenters[pieceID] ?? pieces[index].center
        dragStartCenters[pieceID] = start
        let proposedCenter = CGPoint(x: start.x + translation.width, y: start.y + translation.height)
        pieces[index].center = PuzzleEngine.clampedCenter(
            proposedCenter,
            boardSize: boardSize,
            pieceSize: pieceSize
        )
    }

    func dragEnded(pieceID: Int) {
        guard
            let index = pieces.firstIndex(where: { $0.id == pieceID }),
            !pieces[index].isPlaced
        else {
            dragStartCenters[pieceID] = nil
            return
        }

        moveCount += 1
        let piece = pieces[index]

        if PuzzleEngine.shouldSnap(
            from: piece.center,
            to: piece.targetCenter,
            boardSize: boardSize,
            grid: grid
        ) {
            withAnimation(.spring(response: 0.22, dampingFraction: 0.72)) {
                pieces[index].center = piece.targetCenter
                pieces[index].isPlaced = true
            }
            hapticsService.playSnap(enabled: hapticsEnabled())
            highlightedPieceID = nil
        }

        dragStartCenters[pieceID] = nil

        if pieces.allSatisfy(\.isPlaced) {
            completePuzzle()
        }
    }

    func showHint() {
        guard let piece = pieces.filter({ !$0.isPlaced }).randomElement() else { return }
        highlightedPieceID = piece.id

        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 1_400_000_000)
            guard let self, self.highlightedPieceID == piece.id else { return }
            self.highlightedPieceID = nil
        }
    }

    private func startNewPuzzle() {
        guard boardSize.width > 0, boardSize.height > 0 else { return }

        grid = PuzzleEngine.adaptiveGrid(
            maxColumns: level.maxColumns,
            maxRows: level.maxRows,
            boardSize: boardSize
        )
        pieces = makePieces()
        dragStartCenters = [:]
        highlightedPieceID = nil
        moveCount = 0
        elapsedSeconds = 0
        isCompletionPresented = false
        startTimer()
    }

    private func makePieces() -> [PuzzlePiece] {
        let size = pieceSize
        var generatedPieces: [PuzzlePiece] = []

        for row in 0..<grid.rows {
            for column in 0..<grid.columns {
                let id = row * grid.columns + column
                let targetCenter = CGPoint(
                    x: (CGFloat(column) + 0.5) * size.width,
                    y: (CGFloat(row) + 0.5) * size.height
                )
                let scatteredCenter = scatteredCenter(
                    avoiding: targetCenter,
                    pieceSize: size
                )
                generatedPieces.append(
                    PuzzlePiece(
                        id: id,
                        row: row,
                        column: column,
                        targetCenter: targetCenter,
                        center: scatteredCenter,
                        isPlaced: false
                    )
                )
            }
        }

        return generatedPieces.shuffled()
    }

    private func scatteredCenter(avoiding target: CGPoint, pieceSize: CGSize) -> CGPoint {
        var candidate = target

        for _ in 0..<24 {
            candidate = CGPoint(
                x: CGFloat.random(in: pieceSize.width / 2...max(pieceSize.width / 2, boardSize.width - pieceSize.width / 2)),
                y: CGFloat.random(in: pieceSize.height / 2...max(pieceSize.height / 2, boardSize.height - pieceSize.height / 2))
            )

            if !PuzzleEngine.shouldSnap(
                from: candidate,
                to: target,
                boardSize: boardSize,
                grid: grid
            ) {
                return candidate
            }
        }

        return PuzzleEngine.clampedCenter(
            CGPoint(x: boardSize.width - target.x, y: boardSize.height - target.y),
            boardSize: boardSize,
            pieceSize: pieceSize
        )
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
        stopTimer()
        let stars = completionStars
        progressStore.recordCompletion(levelID: level.id, stars: stars)
        hapticsService.playCompletion(enabled: hapticsEnabled())
        isCompletionPresented = true
    }
}
