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

    @Test func nonoLeafBoatHasAllTwelveApprovedHotspots() throws {
        let stories = try StoryRepository().loadStories()
        let story = try #require(stories.first { $0.id == "snail" })
        let approved: [(x: Double, y: Double, radius: Double)] = [
            (0.795, 0.382, 0.130),
            (0.760, 0.545, 0.105),
            (0.708, 0.422, 0.140),
            (0.780, 0.653, 0.105),
            (0.720, 0.735, 0.105),
            (0.714, 0.090, 0.110),
            (0.800, 0.487, 0.110),
            (0.756, 0.562, 0.105),
            (0.798, 0.393, 0.135),
            (0.850, 0.264, 0.100),
            (0.857, 0.197, 0.090),
            (0.567, 0.303, 0.125)
        ]
        try #require(story.pages.count == approved.count)
        #expect(story.coverImage == "GameContent/Images/snail/p01.webp")
        for (index, page) in story.pages.enumerated() {
            let coordinates = approved[index]
            let hotspot = try #require(page.hotspot, "Missing hotspot: \(page.id)")
            #expect(hotspot.x == coordinates.x)
            #expect(hotspot.y == coordinates.y)
            #expect(hotspot.radius == coordinates.radius)
            #expect(hotspot.targetPage == (index == approved.count - 1 ? -1 : index + 1))
            #expect(hotspot.hint?.isEmpty == false)
            #expect(page.id == String(format: "snail-%02d", index + 1))
        }
    }

    @Test func levelIDsAreStableAndUnique() throws {
        let ids = try StoryRepository().loadStories().flatMap { $0.pages.map(\.id) }
        #expect(Set(ids).count == ids.count)
        // Existing progress keys must survive the migration.
        #expect(ids.contains("mail-01"))
    }
}
