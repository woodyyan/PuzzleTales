import Foundation

struct StoryCatalog: Codable, Equatable {
    let stories: [Story]
}

struct Story: Identifiable, Codable, Equatable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    let coverImage: String
    let pages: [PuzzleLevel]

    var completedLevelCount: Int {
        pages.count
    }
}

struct PuzzleLevel: Identifiable, Codable, Equatable, Hashable {
    let id: String
    let imageName: String
    let maxColumns: Int
    let maxRows: Int
    let caption: String

    static let defaultImageAspect = CGSize(width: 805, height: 1200)
}
