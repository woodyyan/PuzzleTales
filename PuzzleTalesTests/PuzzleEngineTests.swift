import Foundation
import Testing
@testable import PuzzleTales

/// Rules ported from the web PuzzleCore; cases mirror its behaviour.
struct PuzzleEngineTests {
    private let grid3 = GridSize(columns: 3, rows: 3)

    @Test func twelvePageDifficultyCurveFitsAnIPhoneSizedBoard() {
        let board = CGSize(width: 360, height: 540)
        let grids = (0..<12).compactMap { PuzzleEngine.storyGrid(levelIndex: $0, boardSize: board) }
        #expect(grids.map(\.pieceCount) == [42, 42, 49, 49, 49, 49, 56, 56, 63, 63, 70, 70])
        #expect(grids.first == GridSize(columns: 6, rows: 7))
        #expect(grids.last == GridSize(columns: 7, rows: 10))
    }

    @Test func constrainedBoardsFallBackWithoutReversingTheCurve() {
        let cases: [(CGSize, Int)] = [
            (CGSize(width: 336, height: 520), 70),
            (CGSize(width: 336, height: 519), 63),
            (CGSize(width: 336, height: 467), 56),
            (CGSize(width: 336, height: 415), 49),
            (CGSize(width: 335, height: 520), 42),
            (CGSize(width: 280, height: 300), 25)
        ]
        for (board, expectedCap) in cases {
            let counts = (0..<12).compactMap { PuzzleEngine.storyGrid(levelIndex: $0, boardSize: board)?.pieceCount }
            #expect(counts.count == 12)
            #expect(counts == counts.sorted())
            #expect(counts.last == expectedCap)
        }
    }

    @Test func adjacentSwapSolvesASeventyPieceBoard() {
        let grid = GridSize(columns: 7, rows: 10)
        var slots = Array(0..<grid.pieceCount)
        slots.swapAt(0, 1)
        let groups = PuzzleEngine.computeGroups(slots, grid: grid)
        let group = groups.groups[groups.groupID[0]]
        let moved = PuzzleEngine.translateGroup(slots, grid: grid, group: group, columnOffset: 1, rowOffset: 0)
        #expect(moved.map { PuzzleEngine.isSolved($0.slots) } == true)
    }

    @Test func shuffledSlotsIsAPermutationAndNeverSolved() {
        for _ in 0..<200 {
            let slots = PuzzleEngine.shuffledSlots(count: 9)
            #expect(slots.sorted() == Array(0..<9))
            #expect(!PuzzleEngine.isSolved(slots))
        }
    }

    @Test func joinedRespectsDirectionAndRowWrap() {
        // Cells 0 and 1 hold pieces 2 and 3: piece 2 is the right edge of row 0,
        // piece 3 starts row 1, so they must NOT join horizontally.
        let wrap = [2, 3, 0, 1, 4, 5, 6, 7, 8]
        #expect(!PuzzleEngine.joined(wrap, columns: 3, 0, 1))

        // Pieces 4,5 side by side anywhere on the board are joined (relative correctness).
        let relative = [4, 5, 0, 1, 2, 3, 6, 7, 8]
        #expect(PuzzleEngine.joined(relative, columns: 3, 0, 1))
        #expect(PuzzleEngine.joined(relative, columns: 3, 1, 0))

        // Vertical: piece 1 above piece 4.
        let vertical = [1, 0, 2, 4, 3, 5, 6, 7, 8]
        #expect(PuzzleEngine.joined(vertical, columns: 3, 0, 3))
        #expect(!PuzzleEngine.joined(vertical, columns: 3, 3, 6))
    }

    @Test func solvedBoardIsOneGroup() {
        let solved = Array(0..<9)
        let result = PuzzleEngine.computeGroups(solved, grid: grid3)
        #expect(result.groups.count == 1)
        #expect(Set(result.groupID) == [0])
        #expect(PuzzleEngine.countJoined(solved, grid: grid3) == 12)
    }

    @Test func singleSwapWithNeighbour() {
        // Drag the piece at cell 0 one column right: it swaps with cell 1.
        let slots = [8, 6, 1, 3, 4, 5, 2, 7, 0]
        let groups = PuzzleEngine.computeGroups(slots, grid: grid3)
        let group = groups.groups[groups.groupID[0]]
        #expect(group == [0])

        let result = PuzzleEngine.translateGroup(slots, grid: grid3, group: group, columnOffset: 1, rowOffset: 0)
        #expect(result?.slots == [6, 8, 1, 3, 4, 5, 2, 7, 0])
    }

    @Test func groupMovesTogetherAndDisplacedPiecesFillVacatedCells() {
        // Cells 0,1 hold pieces 4,5 (a merged pair). Move it down one row.
        let slots = [4, 5, 0, 1, 2, 3, 6, 7, 8]
        let groups = PuzzleEngine.computeGroups(slots, grid: grid3)
        let group = groups.groups[groups.groupID[0]]
        #expect(Set(group) == [0, 1])

        let result = PuzzleEngine.translateGroup(slots, grid: grid3, group: group, columnOffset: 0, rowOffset: 1)
        let moved = try! #require(result)
        #expect(moved.slots[3] == 4)
        #expect(moved.slots[4] == 5)
        // Pieces 1 and 2 that were at cells 3,4 now occupy cells 0,1.
        #expect(Set([moved.slots[0], moved.slots[1]]) == [1, 2])
        #expect(moved.slots.sorted() == Array(0..<9))
    }

    @Test func moveOffBoardOrZeroIsRejected() {
        let slots = [4, 5, 0, 1, 2, 3, 6, 7, 8]
        #expect(PuzzleEngine.translateGroup(slots, grid: grid3, group: [0, 1], columnOffset: 2, rowOffset: 0) == nil)
        #expect(PuzzleEngine.translateGroup(slots, grid: grid3, group: [0], columnOffset: 0, rowOffset: 0) == nil)
        #expect(PuzzleEngine.translateGroup(slots, grid: grid3, group: [0], columnOffset: 0, rowOffset: -1) == nil)
    }

    @Test func mergeIsReportedWhenCorrectNeighboursMeet() {
        // Piece 1 sits in cell 8; moving it to cell 1 swaps with piece 8 and joins pieces 0,1,2.
        let slots = [0, 8, 2, 3, 4, 5, 6, 7, 1]
        let groups = PuzzleEngine.computeGroups(slots, grid: grid3)
        #expect(groups.groups[groups.groupID[8]] == [8])

        let result = PuzzleEngine.translateGroup(slots, grid: grid3, group: [8], columnOffset: -1, rowOffset: -2)
        let moved = try! #require(result)
        #expect(moved.slots == Array(0..<9))
        #expect(moved.merged)
    }

    @Test func breakingAMergedBlockIsNotAMerge() {
        // Solved except cells 0/1 swapped; dragging cell 4 out of the big block breaks joins.
        let slots = [1, 0, 2, 3, 4, 5, 6, 7, 8]
        let result = PuzzleEngine.translateGroup(slots, grid: grid3, group: [4], columnOffset: 0, rowOffset: 1)
        #expect(result?.merged == false)
    }

    @Test func finalMoveSolvesBoard() {
        let slots = [1, 0, 2, 3, 4, 5, 6, 7, 8]
        let result = PuzzleEngine.translateGroup(slots, grid: grid3, group: [0], columnOffset: 1, rowOffset: 0)
        #expect(result.map { PuzzleEngine.isSolved($0.slots) } == true)
    }

    @Test func hintPointsAtFirstWrongCellAndItsPiece() {
        #expect(PuzzleEngine.hintPositions([0, 2, 1]) == [1, 2])
        #expect(PuzzleEngine.hintPositions([0, 1, 2]).isEmpty)
    }

    @Test func starsMatchWebThresholds() {
        #expect(PuzzleEngine.stars(moves: 13, pieceCount: 9) == 3)
        #expect(PuzzleEngine.stars(moves: 14, pieceCount: 9) == 2)
        #expect(PuzzleEngine.stars(moves: 22, pieceCount: 9) == 2)
        #expect(PuzzleEngine.stars(moves: 23, pieceCount: 9) == 1)
    }
}