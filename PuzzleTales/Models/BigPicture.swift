import Foundation

/// One large picture split into a 3x3 grid of puzzle cells. Kept in its own
/// catalog file (`bigpictures.json`) so a decode failure here can never take
/// the story library down with it.
struct BigPictureCatalog: Codable {
    let pictures: [BigPicture]
}

struct BigPicture: Identifiable, Codable, Equatable, Hashable {
    struct Cell: Codable, Equatable, Hashable {
        let index: Int
        let image: String
        let caption: String

        enum CodingKeys: String, CodingKey {
            case index, image, captions
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            index = try container.decode(Int.self, forKey: .index)
            image = try container.decode(String.self, forKey: .image)
            caption = try container.decode(LocalizedText.self, forKey: .captions).resolved()
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(index, forKey: .index)
            try container.encode(image, forKey: .image)
            try container.encode(caption, forKey: .captions)
        }
    }

    let id: String
    let title: String
    let subtitle: String
    let fullImage: String
    let cells: [Cell]

    static let columns = 3
    static let rows = 3
    static var cellCount: Int { columns * rows }
    /// The centre cell is the visual heart of the picture; it unlocks last.
    static let centerIndex = 4

    enum CodingKeys: String, CodingKey {
        case id, titles, subtitles, fullImage, cells
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        title = try container.decode(LocalizedText.self, forKey: .titles).resolved()
        subtitle = try container.decode(LocalizedText.self, forKey: .subtitles).resolved()
        fullImage = try container.decode(String.self, forKey: .fullImage)
        cells = try container.decode([Cell].self, forKey: .cells)
            .sorted { $0.index < $1.index }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .titles)
        try container.encode(subtitle, forKey: .subtitles)
        try container.encode(fullImage, forKey: .fullImage)
        try container.encode(cells, forKey: .cells)
    }

    func cell(at index: Int) -> Cell? {
        cells.first { $0.index == index }
    }

    func levelID(forCell index: Int) -> String {
        "bigpicture-\(id)-p\(String(format: "%02d", index + 1))"
    }

    /// The puzzle engine speaks `Story`/`PuzzleLevel`; a big picture is
    /// presented as a synthetic nine-page story so the board, completion
    /// animation, resume saves and star records are reused unchanged.
    /// Its level IDs are namespaced, so story progress is never touched.
    var asStory: Story {
        Story(
            id: "bigpicture-\(id)",
            title: title,
            subtitle: subtitle,
            coverImage: fullImage,
            pages: cells.map { cell in
                PuzzleLevel(
                    id: levelID(forCell: cell.index),
                    imageName: cell.image,
                    maxColumns: 6,
                    maxRows: 9,
                    caption: cell.caption,
                    hotspot: nil
                )
            }
        )
    }
}

enum BigPictureRepository {
    /// Returns an empty list on any failure: the big-picture section simply
    /// disappears instead of breaking the library.
    static func load(bundle: Bundle = .main) -> [BigPicture] {
        guard
            let url = bundle.url(forResource: "bigpictures", withExtension: "json", subdirectory: "GameContent"),
            let data = try? Data(contentsOf: url),
            let catalog = try? JSONDecoder().decode(BigPictureCatalog.self, from: data)
        else { return [] }
        return catalog.pictures.filter { $0.cells.count == BigPicture.cellCount }
    }
}
