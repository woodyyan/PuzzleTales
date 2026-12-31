import SwiftUI

/// How the story library orders its cards. Persisted in `SettingsStore`.
enum LibrarySortMode: String, CaseIterable, Identifiable {
    case `default`
    case catalog
    case title

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .default: return "Default · Three Sections"
        case .catalog: return "Catalog Order"
        case .title: return "By Title"
        }
    }
}

/// How many card columns the library uses. Persisted in `SettingsStore`.
enum LibraryViewMode: String, CaseIterable, Identifiable {
    case automatic
    case single
    case double

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .automatic: return "Automatic"
        case .single: return "Single Column"
        case .double: return "Two Columns"
        }
    }
}

enum StorySectionKind: String, CaseIterable {
    case ongoing
    case notStarted
    case completed
    case catalog
    case title

    var title: LocalizedStringKey {
        switch self {
        case .ongoing: return "Continue Exploring"
        case .notStarted: return "Not Started"
        case .completed: return "Collected"
        case .catalog: return "All Stories · Catalog Order"
        case .title: return "All Stories · By Title"
        }
    }
}

/// A stable, session-scoped snapshot of one section of the library.
/// Big pictures sort by the same rules as stories — only the gameplay
/// differs — so a section carries both kinds of card.
struct StorySection: Identifiable, Equatable {
    let kind: StorySectionKind
    let storyIDs: [String]
    let bigPictureIDs: [String]

    init(kind: StorySectionKind, storyIDs: [String], bigPictureIDs: [String] = []) {
        self.kind = kind
        self.storyIDs = storyIDs
        self.bigPictureIDs = bigPictureIDs
    }

    var id: StorySectionKind { kind }

    /// Cards shown in the section header count.
    var cardCount: Int { storyIDs.count + bigPictureIDs.count }
}

/// Pure, testable layout rules shared by the library view and the prototype.
struct LibraryLayout: Equatable {
    let columnCount: Int
    let spacing: CGFloat
    let rowSpacing: CGFloat
    let columnWidth: CGFloat
    let coverHeight: CGFloat
    let horizontalPadding: CGFloat
    let isCompact: Bool
    let isNarrow: Bool
    let allowsSingleColumn: Bool
    let isFoldSafe: Bool

    static let minimumColumnWidth: CGFloat = 280
    static let wideThreshold: CGFloat = 800
    static let compactHeight: CGFloat = 720

    static func make(availableWidth: CGFloat, height: CGFloat, viewMode: LibraryViewMode) -> LibraryLayout {
        let wide = availableWidth >= wideThreshold
        // An unfolded foldable has its hinge on the centre line. Even-column
        // layouts put that line in the gutter instead of through a cover image.
        let foldSafe = wide && height < compactHeight
        let padding: CGFloat = availableWidth >= 1000 ? 32 : wide ? 24 : 20
        let spacing: CGFloat = foldSafe ? 32 : 18
        let usable = max(0, availableWidth - 2 * padding)
        let automatic = foldSafe
            ? 2
            : max(1, min(4, Int(floor((usable + spacing) / (minimumColumnWidth + spacing)))))
        let allowsSingle = !wide

        let columns: Int
        switch viewMode {
        case .automatic: columns = automatic
        case .single: columns = allowsSingle ? 1 : 2
        case .double: columns = 2
        }

        let width = (usable - CGFloat(columns - 1) * spacing) / CGFloat(columns)
        // 0.48 reproduces the existing 170pt cover on a 402pt iPhone.
        let coverHeight = min(240, max(120, width * 0.48))
        let compact = height < compactHeight

        return LibraryLayout(
            columnCount: columns,
            spacing: spacing,
            rowSpacing: compact ? 14 : 16,
            columnWidth: width,
            coverHeight: coverHeight,
            horizontalPadding: padding,
            isCompact: compact,
            isNarrow: width < 230,
            allowsSingleColumn: allowsSingle,
            isFoldSafe: foldSafe
        )
    }
}
