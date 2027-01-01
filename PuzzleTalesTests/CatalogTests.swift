import UIKit
import Foundation
import Testing
@testable import PuzzleTales

struct CatalogTests {
    @Test func bundledCatalogHasEveryStoryAndNoGallery() throws {
        let stories = try StoryRepository().loadStories()
        #expect(stories.count == 46)
        #expect(!stories.contains { $0.id == "classic" })
        #expect(stories.reduce(0) { $0 + $1.pages.count } == 546)
    }

    @Test func everyCoverAndLevelImageDecodes() throws {
        let repository = StoryRepository()
        let stories = try repository.loadStories()
        for story in stories {
            for path in [story.coverImage] + story.pages.map(\.imageName) {
                let url = try #require(repository.resourceURL(for: path))
                #expect(FileManager.default.fileExists(atPath: url.path), "missing \(path)")
                #expect(UIImage(contentsOfFile: url.path) != nil, "unreadable \(path)")
            }
        }
    }

    @Test func hotspotTargetsFollowStoryProgression() throws {
        let stories = try StoryRepository().loadStories()
        for story in stories {
            for (index, page) in story.pages.enumerated() {
                guard let hotspot = page.hotspot else { continue }
                // A terminal hotspot opens the reader; earlier hotspots
                // advance to the next scene (zero-based index).
                let expected = index == story.pages.count - 1 ? -1 : index + 1
                #expect(hotspot.targetPage == expected, "Invalid hotspot target for \(page.id)")
            }
        }
    }

    @Test func levelIDsAreStableAndUnique() throws {
        let ids = try StoryRepository().loadStories().flatMap { $0.pages.map(\.id) }
        #expect(Set(ids).count == ids.count)
        // Existing progress keys must survive the migration.
        #expect(ids.contains("mail-01"))
    }
}
