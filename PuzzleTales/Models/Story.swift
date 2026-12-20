import Foundation

struct StoryCatalog: Codable, Equatable {
    let stories: [Story]
}

/// Story text fields are resolved to the app's current language when the
/// catalog is decoded. iOS relaunches the app when its language changes.
struct Story: Identifiable, Codable, Equatable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    let coverImage: String
    let pages: [PuzzleLevel]

    var completedLevelCount: Int {
        pages.count
    }

    enum CodingKeys: String, CodingKey {
        case id, title, subtitle, coverImage, pages
    }
}

extension Story {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        title = try container.decode(LocalizedText.self, forKey: .title).resolved()
        subtitle = try container.decode(LocalizedText.self, forKey: .subtitle).resolved()
        coverImage = try container.decode(String.self, forKey: .coverImage)
        pages = try container.decode([PuzzleLevel].self, forKey: .pages)
    }
}

/// Optional story-progression hotspot on a page's artwork. Coordinates are
/// normalized (0...1) against the image so they survive any display size.
/// Pages without a hotspot keep the classic Next-button flow; targetPage -1
/// marks the finale trigger (no next puzzle).
struct PageHotspot: Codable, Equatable, Hashable {
    let x: Double
    let y: Double
    let radius: Double
    let targetPage: Int
    let hint: String?

    enum CodingKeys: String, CodingKey {
        case x, y, radius, targetPage, hint
    }
}

extension PageHotspot {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        x = try container.decode(Double.self, forKey: .x)
        y = try container.decode(Double.self, forKey: .y)
        radius = try container.decode(Double.self, forKey: .radius)
        targetPage = try container.decode(Int.self, forKey: .targetPage)
        hint = try container.decodeIfPresent(LocalizedText.self, forKey: .hint)?.resolved()
    }
}

struct PuzzleLevel: Identifiable, Codable, Equatable, Hashable {
    let id: String
    let imageName: String
    let maxColumns: Int
    let maxRows: Int
    let caption: String
    let hotspot: PageHotspot?

    static let defaultImageAspect = CGSize(width: 805, height: 1200)

    enum CodingKeys: String, CodingKey {
        case id, imageName, maxColumns, maxRows, caption, hotspot
    }
}

extension PuzzleLevel {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        imageName = try container.decode(String.self, forKey: .imageName)
        maxColumns = try container.decode(Int.self, forKey: .maxColumns)
        maxRows = try container.decode(Int.self, forKey: .maxRows)
        caption = try container.decode(LocalizedText.self, forKey: .caption).resolved()
        hotspot = try container.decodeIfPresent(PageHotspot.self, forKey: .hotspot)
    }
}
