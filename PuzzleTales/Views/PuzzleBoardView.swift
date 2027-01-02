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
                        isHinted: viewModel.hintedPositions.contains(position),
                        mergeToken: viewModel.mergeEvent.positions.contains(position)
                            ? viewModel.mergeEvent.token
                            : -position - 1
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
        .overlay(alignment: .topLeading) {
            MergeEffectsLayer(
                event: viewModel.mergeEvent,
                pieceSize: viewModel.pieceSize,
                groupCount: viewModel.remainingGroups,
                isEnabled: !viewModel.reduceMotionEnabled
            )
            .allowsHitTesting(false)
        }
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

/// Particle burst plus a "×N" badge at the point of a merge.
private struct MergeEffectsLayer: View {
    let event: PuzzleViewModel.MergeEvent
    let pieceSize: CGSize
    let groupCount: Int
    let isEnabled: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear

            MergeBurst(seed: event.token, point: event.point, pieceSize: pieceSize, groupCount: groupCount)
                .id(event.token)

            if event.combo >= 2 {
                ComboBadge(combo: event.combo)
                    .position(event.point)
                    .id(event.token)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .opacity(isEnabled && event.token > 0 ? 1 : 0)
    }
}

private struct MergeBurst: View {
    let seed: Int
    let point: CGPoint
    let pieceSize: CGSize
    let groupCount: Int

    @State private var isFlying = false

    private var particleCount: Int {
        // Calm the show down as the puzzle nears completion.
        groupCount <= 2 ? 6 : 10
    }

    private static let colors: [Color] = [
        Color(red: 240 / 255, green: 178 / 255, blue: 74 / 255),
        Color(red: 231 / 255, green: 106 / 255, blue: 58 / 255),
        Color(red: 63 / 255, green: 174 / 255, blue: 138 / 255),
        .white
    ]

    var body: some View {
        let radius = min(pieceSize.width, pieceSize.height) * 0.55

        ZStack {
            ForEach(0..<particleCount, id: \.self) { index in
                let angle = Self.angle(seed: seed, index: index)
                let distance = radius * Self.distanceFactor(seed: seed, index: index)
                Circle()
                    .fill(Self.colors[index % Self.colors.count])
                    .frame(width: 7, height: 7)
                    .offset(
                        x: isFlying ? cos(angle) * distance : 0,
                        y: isFlying ? sin(angle) * distance - 12 : 0
                    )
                    .opacity(isFlying ? 0 : 1)
                    .scaleEffect(isFlying ? 0.3 : 1)
            }
        }
        .position(point)
        .onAppear {
            withAnimation(.easeOut(duration: 0.55)) { isFlying = true }
        }
    }

    /// Deterministic angles so redraws do not reshuffle the burst.
    private static func angle(seed: Int, index: Int) -> Double {
        let hashed = abs((seed &* 31 &+ index &* 47) % 360)
        return Double(hashed) * .pi / 180
    }

    private static func distanceFactor(seed: Int, index: Int) -> Double {
        0.55 + Double(abs((seed &* 17 &+ index &* 29) % 60)) / 100
    }
}

private struct ComboBadge: View {
    let combo: Int

    @State private var isVisible = false

    var body: some View {
        Text(verbatim: "×\(combo)")
            .font(.system(size: 20, weight: .heavy, design: .rounded))
            .foregroundStyle(Color.accentColor)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(.thinMaterial, in: Capsule())
            .shadow(color: .black.opacity(0.16), radius: 6, x: 0, y: 3)
            .scaleEffect(isVisible ? 1 : 0.4)
            .opacity(isVisible ? 1 : 0)
            .offset(y: isVisible ? -26 : 0)
            .onAppear {
                withAnimation(.spring(response: 0.32, dampingFraction: 0.62)) { isVisible = true }
                withAnimation(.easeIn(duration: 0.24).delay(0.5)) { isVisible = false }
            }
            .accessibilityLabel("\(combo) in a row")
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
    /// Changes on every merge this piece is part of; drives the pop animation.
    let mergeToken: Int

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
        .keyframeAnimator(initialValue: 1.0, trigger: mergeToken) { view, scale in
            view.scaleEffect(scale)
        } keyframes: { _ in
            KeyframeTrack {
                CubicKeyframe(1.06, duration: 0.09)
                SpringKeyframe(1.0, duration: 0.34, spring: .bouncy)
            }
        }
        .shadow(
            color: .black.opacity(isDragging ? 0.32 : 0),
            radius: isDragging ? 13 : 0,
            x: 0,
            y: isDragging ? 10 : 0
        )
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Puzzle piece row \(row + 1), column \(column + 1)")
        .accessibilityIdentifier("puzzle.piece.\(pieceID)")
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