import SwiftUI

struct PuzzleBoardView: View {
    @ObservedObject var viewModel: PuzzleViewModel

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(uiColor: .systemBackground))
                .overlay {
                    PuzzleGridOverlay(grid: viewModel.grid, boardSize: viewModel.boardSize)
                }

            if let highlightedPieceID = viewModel.highlightedPieceID,
               let piece = viewModel.pieces.first(where: { $0.id == highlightedPieceID }) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Color.accentColor, lineWidth: 3)
                    .frame(width: viewModel.pieceSize.width, height: viewModel.pieceSize.height)
                    .position(piece.targetCenter)
                    .transition(.opacity)
            }

            ForEach(viewModel.pieces) { piece in
                PuzzlePieceView(
                    image: viewModel.image,
                    piece: piece,
                    boardSize: viewModel.boardSize,
                    pieceSize: viewModel.pieceSize
                )
                .position(piece.center)
                .zIndex(piece.isPlaced ? 1 : 2)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            viewModel.dragChanged(pieceID: piece.id, translation: value.translation)
                        }
                        .onEnded { _ in
                            viewModel.dragEnded(pieceID: piece.id)
                        }
                )
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.primary.opacity(0.12), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.12), radius: 16, x: 0, y: 8)
        .animation(.default, value: viewModel.highlightedPieceID)
    }
}

private struct PuzzleGridOverlay: View {
    let grid: GridSize
    let boardSize: CGSize

    var body: some View {
        Canvas { context, size in
            guard grid.columns > 0, grid.rows > 0 else { return }
            let pieceWidth = size.width / CGFloat(grid.columns)
            let pieceHeight = size.height / CGFloat(grid.rows)
            var path = Path()

            for column in 1..<grid.columns {
                let x = CGFloat(column) * pieceWidth
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x, y: size.height))
            }

            for row in 1..<grid.rows {
                let y = CGFloat(row) * pieceHeight
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: size.width, y: y))
            }

            context.stroke(
                path,
                with: .color(.primary.opacity(0.08)),
                lineWidth: 1
            )
        }
        .frame(width: boardSize.width, height: boardSize.height)
        .allowsHitTesting(false)
    }
}

private struct PuzzlePieceView: View {
    let image: UIImage?
    let piece: PuzzlePiece
    let boardSize: CGSize
    let pieceSize: CGSize

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: boardSize.width, height: boardSize.height)
                    .offset(
                        x: -CGFloat(piece.column) * pieceSize.width,
                        y: -CGFloat(piece.row) * pieceSize.height
                    )
            } else {
                Color.secondary.opacity(0.2)
            }
        }
        .frame(width: pieceSize.width, height: pieceSize.height)
        .background(Color(uiColor: .tertiarySystemFill))
        .clipShape(Rectangle())
        .overlay {
            Rectangle()
                .stroke(Color.white.opacity(piece.isPlaced ? 0.35 : 0.85), lineWidth: 1)
        }
        .shadow(
            color: .black.opacity(piece.isPlaced ? 0 : 0.18),
            radius: piece.isPlaced ? 0 : 5,
            x: 0,
            y: piece.isPlaced ? 0 : 3
        )
        .contentShape(Rectangle())
        .accessibilityLabel("Puzzle piece row \(piece.row + 1), column \(piece.column + 1)")
    }
}
