import CoreGraphics
import Foundation

struct GridSize: Equatable, Hashable {
    let columns: Int
    let rows: Int

    var pieceCount: Int {
        columns * rows
    }
}

/// Result of moving a connected group of pieces on the board.
struct PuzzleMoveResult: Equatable {
    let slots: [Int]
    /// Correctly joined edges before and after the move.
    let joinedBefore: Int
    let joinedAfter: Int

    var merged: Bool { joinedAfter > joinedBefore }
    /// A move that pulled previously joined pieces apart.
    var brokeApart: Bool { joinedAfter < joinedBefore }
}

/// Grid-based puzzle rules, ported from the web version (PuzzleCore).
///
/// `slots[position] = pieceID`: every board cell always holds exactly one piece.
/// A piece's correct cell is `position == pieceID`.
enum PuzzleEngine {
    static let minimumGridSize = 3
    static let defaultMinimumPieceSize = CGSize(width: 54, height: 58)
    /// Lets a 7 × 10 board fit a portrait iPhone without using undersized cells.
    static let storyMinimumPieceSize = CGSize(width: 48, height: 52)
    /// Drag distance (points) below which a touch counts as a tap, not a move.
    static let dragThreshold: CGFloat = 3

    // MARK: - Board sizing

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

    /// Twelve-page stories share one curve. Retreat through whole tiers so a
    /// constrained board plateaus rather than showing arbitrary piece counts.
    static func storyGrid(levelIndex: Int, boardSize: CGSize) -> GridSize? {
        let targetTier: Int
        switch levelIndex {
        case 0...1: targetTier = 0
        case 2...5: targetTier = 1
        case 6...7: targetTier = 2
        case 8...9: targetTier = 3
        case 10...11: targetTier = 4
        default: return nil
        }

        let tiers = [
            GridSize(columns: 6, rows: 7),
            GridSize(columns: 7, rows: 7),
            GridSize(columns: 7, rows: 8),
            GridSize(columns: 7, rows: 9),
            GridSize(columns: 7, rows: 10)
        ]
        let minimum = storyMinimumPieceSize
        let fittingTier = tiers[...targetTier].last { grid in
            boardSize.width >= CGFloat(grid.columns) * minimum.width
                && boardSize.height >= CGFloat(grid.rows) * minimum.height
        }
        return fittingTier ?? adaptiveGrid(
            maxColumns: tiers[0].columns,
            maxRows: tiers[0].rows,
            boardSize: boardSize,
            minimumPieceSize: minimum
        )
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

    // MARK: - Slots

    static func isSolved(_ slots: [Int]) -> Bool {
        slots.enumerated().allSatisfy { $0.offset == $0.element }
    }

    /// A random arrangement that is never already solved.
    static func shuffledSlots<G: RandomNumberGenerator>(count: Int, using generator: inout G) -> [Int] {
        let solved = Array(0..<max(0, count))
        guard count > 1 else { return solved }
        var slots = solved
        repeat {
            slots.shuffle(using: &generator)
        } while isSolved(slots)
        return slots
    }

    static func shuffledSlots(count: Int) -> [Int] {
        var generator = SystemRandomNumberGenerator()
        return shuffledSlots(count: count, using: &generator)
    }

    /// Inverse of `slots`: `result[pieceID] = position`.
    static func positions(for slots: [Int]) -> [Int] {
        var result = Array(repeating: 0, count: slots.count)
        for (position, pieceID) in slots.enumerated() where pieceID >= 0 && pieceID < slots.count {
            result[pieceID] = position
        }
        return result
    }

    // MARK: - Groups (relative correctness)

    /// Whether two orthogonally adjacent board cells hold pieces that are also
    /// adjacent in the same direction in the original image.
    static func joined(_ slots: [Int], columns: Int, _ a: Int, _ b: Int) -> Bool {
        let rowA = a / columns, columnA = a % columns
        let rowB = b / columns, columnB = b % columns
        let pieceA = slots[a], pieceB = slots[b]

        switch (rowB - rowA, columnB - columnA) {
        case (0, 1):
            return pieceA % columns != columns - 1 && pieceB == pieceA + 1
        case (0, -1):
            return pieceA % columns != 0 && pieceB == pieceA - 1
        case (1, 0):
            return pieceB == pieceA + columns
        case (-1, 0):
            return pieceB == pieceA - columns
        default:
            return false
        }
    }

    /// Connected components of correctly-joined neighbours.
    /// Group member order matches the web DFS so moves are identical.
    static func computeGroups(_ slots: [Int], grid: GridSize) -> (groups: [[Int]], groupID: [Int]) {
        let columns = grid.columns, rows = grid.rows
        let count = columns * rows
        guard slots.count == count else { return ([], []) }

        var groupID = Array(repeating: -1, count: count)
        var groups: [[Int]] = []

        for start in 0..<count where groupID[start] == -1 {
            let id = groups.count
            var component: [Int] = []
            var stack = [start]
            groupID[start] = id

            while let position = stack.popLast() {
                component.append(position)
                let row = position / columns, column = position % columns
                let neighbours = [(row - 1, column), (row + 1, column), (row, column - 1), (row, column + 1)]

                for (neighbourRow, neighbourColumn) in neighbours {
                    guard neighbourRow >= 0, neighbourRow < rows, neighbourColumn >= 0, neighbourColumn < columns else {
                        continue
                    }
                    let neighbour = neighbourRow * columns + neighbourColumn
                    if groupID[neighbour] == -1 && joined(slots, columns: columns, position, neighbour) {
                        groupID[neighbour] = id
                        stack.append(neighbour)
                    }
                }
            }

            groups.append(component)
        }

        return (groups, groupID)
    }

    /// Number of correctly joined adjacent edges on the board.
    static func countJoined(_ slots: [Int], grid: GridSize) -> Int {
        let columns = grid.columns, rows = grid.rows
        guard slots.count == columns * rows else { return 0 }
        var count = 0
        for position in 0..<slots.count {
            let row = position / columns, column = position % columns
            if column < columns - 1 && joined(slots, columns: columns, position, position + 1) { count += 1 }
            if row < rows - 1 && joined(slots, columns: columns, position, position + columns) { count += 1 }
        }
        return count
    }

    // MARK: - Moves

    /// Translate a whole group by (columnOffset, rowOffset) cells. Pieces in the
    /// destination cells are swapped into the cells the group vacates.
    /// Returns `nil` for a zero move or when the group would leave the board.
    static func translateGroup(
        _ slots: [Int],
        grid: GridSize,
        group: [Int],
        columnOffset: Int,
        rowOffset: Int
    ) -> PuzzleMoveResult? {
        guard columnOffset != 0 || rowOffset != 0, !group.isEmpty else { return nil }
        let columns = grid.columns, rows = grid.rows

        var destinations: [Int] = []
        destinations.reserveCapacity(group.count)
        for position in group {
            let row = position / columns + rowOffset
            let column = position % columns + columnOffset
            guard row >= 0, row < rows, column >= 0, column < columns else { return nil }
            destinations.append(row * columns + column)
        }

        let source = Set(group)
        let target = Set(destinations)
        let displaced = destinations.filter { !source.contains($0) }
        let vacated = group.filter { !target.contains($0) }
        guard displaced.count == vacated.count else { return nil }

        var mapping: [Int: Int] = [:]
        for (index, position) in group.enumerated() { mapping[position] = destinations[index] }
        for (index, position) in displaced.enumerated() { mapping[position] = vacated[index] }

        var result = slots
        for (from, to) in mapping { result[to] = slots[from] }

        return PuzzleMoveResult(
            slots: result,
            joinedBefore: countJoined(slots, grid: grid),
            joinedAfter: countJoined(result, grid: grid)
        )
    }

    /// First misplaced cell, and the cell currently holding its correct piece.
    static func hintPositions(_ slots: [Int]) -> [Int] {
        for position in slots.indices where slots[position] != position {
            if let source = slots.firstIndex(of: position) {
                return [position, source]
            }
        }
        return []
    }

    /// Same rating as the web version: moves only.
    static func stars(moves: Int, pieceCount: Int) -> Int {
        let count = Double(max(pieceCount, 1))
        if Double(moves) <= count * 1.5 { return 3 }
        if Double(moves) <= count * 2.5 { return 2 }
        return 1
    }
}