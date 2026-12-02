import SwiftUI

/// Grid board: every cell holds a piece. Correctly joined neighbours render
/// seamlessly as one block; dragging moves the whole block and swaps the
/// pieces it lands on into the cells it leaves (same rules as the web version).
struct PuzzleBoardView: View {
    @ObservedObject var viewModel: PuzzleViewModel

    static let seamColor = Color(red: 230 / 255, green: 224 / 255, blue: 214 / 255)
    static let seamWidth: CGFloat = 2
    private static let coordinateSpace = "puzzle-board"

    var body: some View {
        let grid = viewModel.grid
        let pieceSize = viewModel.pieceSize
        let positions = viewModel.piecePositions
        let groupID = viewModel.groupID

        ZStack(alignment: .topLeading) {
            Self.seamColor

            if positions.count == grid.pieceCount, groupID.count == grid.pieceCount {
                ForEach(0..<positions.count, id: \.self) { pieceID in
                    let position = positions[pieceID]
                    let isDragging = viewModel.draggingPositions.contains(position)

                    PuzzlePieceView(
                        image: viewModel.image,
                        pieceID: pieceID,
                        columns: grid.columns,
                        boardSize: viewModel.boardSize,
                        pieceSize: pieceSize,
                        seams: seams(at: position, grid: grid, groupID: groupID),
                        isDragging: isDragging,
                        isHinted: viewModel.hintedPositions.contains(position)
                    )
                    .position(center(of: position, grid: grid, pieceSize: pieceSize, isDragging: isDragging))
                    .zIndex(isDragging ? 10 : 0)
                    .gesture(
                        DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.coordinateSpace))
                            .onChanged { value in
                                viewModel.dragChanged(position: position, translation: value.translation)
                            }
                            .onEnded { value in
                                viewModel.dragEnded(position: position, translation: value.translation)
                            }
                    )
                }
            }
        }
        .frame(width: viewModel.boardSize.width, height: viewModel.boardSize.height)
        .coordinateSpace(name: Self.coordinateSpace)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 16, x: 0, y: 8)
        .animation(.easeInOut(duration: 0.2), value: viewModel.hintedPositions)
    }

    private func center(of position: Int, grid: GridSize, pieceSize: CGSize, isDragging: Bool) -> CGPoint {
        let row = position / max(grid.columns, 1)
        let column = position % max(grid.columns, 1)
        var point = CGPoint(
            x: (CGFloat(column) + 0.5) * pieceSize.width,
            y: (CGFloat(row) + 0.5) * pieceSize.height
        )
        if isDragging {
            point.x += viewModel.dragTranslation.width
            point.y += viewModel.dragTranslation.height
        }
        return point
    }

    /// A seam is drawn on an edge facing the board border or a different group.
    private func seams(at position: Int, grid: GridSize, groupID: [Int]) -> PieceSeams {
        let columns = grid.columns, rows = grid.rows
        let row = position / columns, column = position % columns
        let id = groupID[position]

        func differs(_ neighbourRow: Int, _ neighbourColumn: Int) -> Bool {
            guard neighbourRow >= 0, neighbourRow < rows, neighbourColumn >= 0, neighbourColumn < columns else {
                return true
            }
            return groupID[neighbourRow * columns + neighbourColumn] != id
        }

        return PieceSeams(
            top: differs(row - 1, column),
            bottom: differs(row + 1, column),
            leading: differs(row, column - 1),
            trailing: differs(row, column + 1)
        )
    }
}

struct PieceSeams: Equatable {
    var top: Bool
    var bottom: Bool
    var leading: Bool
    var trailing: Bool
}

private struct PuzzlePieceView: View {
    let image: UIImage?
    let pieceID: Int
    let columns: Int
    let boardSize: CGSize
    let pieceSize: CGSize
    let seams: PieceSeams
    let isDragging: Bool
    let isHinted: Bool

    var body: some View {
        let row = pieceID / max(columns, 1)
        let column = pieceID % max(columns, 1)

        ZStack(alignment: .topLeading) {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .frame(width: boardSize.width, height: boardSize.height)
                    .offset(
                        x: -CGFloat(column) * pieceSize.width,
                        y: -CGFloat(row) * pieceSize.height
                    )
            } else {
                Color.secondary.opacity(0.2)
            }
        }
        .frame(width: pieceSize.width, height: pieceSize.height, alignment: .topLeading)
        .clipped()
        .overlay { seamOverlay }
        .overlay {
            if isHinted {
                Rectangle()
                    .strokeBorder(Color.accentColor, lineWidth: 3)
            }
        }
        .scaleEffect(isDragging ? 1.03 : 1)
        .shadow(
            color: .black.opacity(isDragging ? 0.32 : 0),
            radius: isDragging ? 13 : 0,
            x: 0,
            y: isDragging ? 10 : 0
        )
        .contentShape(Rectangle())
        .accessibilityLabel("Puzzle piece row \(row + 1), column \(column + 1)")
    }

    private var seamOverlay: some View {
        let width = PuzzleBoardView.seamWidth
        let color = PuzzleBoardView.seamColor
        return ZStack {
            if seams.top {
                color.frame(height: width).frame(maxHeight: .infinity, alignment: .top)
            }
            if seams.bottom {
                color.frame(height: width).frame(maxHeight: .infinity, alignment: .bottom)
            }
            if seams.leading {
                color.frame(width: width).frame(maxWidth: .infinity, alignment: .leading)
            }
            if seams.trailing {
                color.frame(width: width).frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .allowsHitTesting(false)
    }
}
