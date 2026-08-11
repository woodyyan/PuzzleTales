import CoreGraphics
import Foundation

struct GridSize: Equatable, Hashable {
    let columns: Int
    let rows: Int

    var pieceCount: Int {
        columns * rows
    }
}

enum PuzzleEngine {
    static let minimumGridSize = 3
    static let defaultMinimumPieceSize = CGSize(width: 54, height: 58)

    static func adaptiveGrid(
        maxColumns: Int,
        maxRows: Int,
        boardSize: CGSize,
        minimumPieceSize: CGSize = PuzzleEngine.defaultMinimumPieceSize
    ) -> GridSize {
        guard
            boardSize.width > 0,
            boardSize.height > 0,
            minimumPieceSize.width > 0,
            minimumPieceSize.height > 0
        else {
            return GridSize(columns: minimumGridSize, rows: minimumGridSize)
        }

        let widthFit = max(minimumGridSize, Int(boardSize.width / minimumPieceSize.width))
        let heightFit = max(minimumGridSize, Int(boardSize.height / minimumPieceSize.height))
        let columns = max(minimumGridSize, min(max(1, maxColumns), widthFit))
        let rows = max(minimumGridSize, min(max(1, maxRows), heightFit))
        return GridSize(columns: columns, rows: rows)
    }

    static func fittedBoardSize(
        availableSize: CGSize,
        imageAspect: CGSize = PuzzleLevel.defaultImageAspect
    ) -> CGSize {
        guard
            availableSize.width > 0,
            availableSize.height > 0,
            imageAspect.width > 0,
            imageAspect.height > 0
        else {
            return .zero
        }

        let aspectRatio = imageAspect.width / imageAspect.height
        let widthFromHeight = availableSize.height * aspectRatio

        if widthFromHeight <= availableSize.width {
            return CGSize(width: widthFromHeight, height: availableSize.height)
        }

        return CGSize(width: availableSize.width, height: availableSize.width / aspectRatio)
    }

    static func pieceSize(boardSize: CGSize, grid: GridSize) -> CGSize {
        guard grid.columns > 0, grid.rows > 0 else { return .zero }
        return CGSize(
            width: boardSize.width / CGFloat(grid.columns),
            height: boardSize.height / CGFloat(grid.rows)
        )
    }

    static func snapTolerance(boardSize: CGSize, grid: GridSize) -> CGFloat {
        let size = pieceSize(boardSize: boardSize, grid: grid)
        guard size.width > 0, size.height > 0 else { return 0 }
        return min(size.width, size.height) * 0.48
    }

    static func shouldSnap(
        from position: CGPoint,
        to target: CGPoint,
        boardSize: CGSize,
        grid: GridSize
    ) -> Bool {
        let tolerance = snapTolerance(boardSize: boardSize, grid: grid)
        guard tolerance > 0 else { return false }
        return hypot(position.x - target.x, position.y - target.y) <= tolerance
    }

    static func clampedCenter(
        _ center: CGPoint,
        boardSize: CGSize,
        pieceSize: CGSize
    ) -> CGPoint {
        guard boardSize.width > 0, boardSize.height > 0 else { return center }
        let halfWidth = pieceSize.width / 2
        let halfHeight = pieceSize.height / 2
        return CGPoint(
            x: min(max(center.x, halfWidth), boardSize.width - halfWidth),
            y: min(max(center.y, halfHeight), boardSize.height - halfHeight)
        )
    }
}
