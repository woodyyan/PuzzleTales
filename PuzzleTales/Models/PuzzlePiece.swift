import CoreGraphics
import Foundation

struct PuzzlePiece: Identifiable, Equatable {
    let id: Int
    let row: Int
    let column: Int
    let targetCenter: CGPoint
    var center: CGPoint
    var isPlaced: Bool
}
