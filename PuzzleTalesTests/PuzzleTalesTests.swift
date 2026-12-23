//
//  PuzzleTalesTests.swift
//  PuzzleTalesTests
//
//  Created by 颜松柏 on 2026/8/11.
//

import Foundation
import Testing
@testable import PuzzleTales

struct PuzzleTalesTests {

    @Test func example() async throws {
        // Write your test here and use APIs like `#expect(...)` to check expected conditions.
        // Swift Testing Documentation
        // https://developer.apple.com/documentation/testing
    }

    @MainActor
    @Test func libraryViewModelSupportsDefaultAndInjectedRepositories() {
        let defaultViewModel = LibraryViewModel()
        let injectedViewModel = LibraryViewModel(repository: StoryRepository())

        #expect(defaultViewModel.stories.isEmpty)
        #expect(defaultViewModel.loadError == nil)
        #expect(injectedViewModel.stories.isEmpty)
        #expect(injectedViewModel.loadError == nil)
    }

    @MainActor
    @Test func puzzleViewModelSupportsDefaultAndInjectedHaptics() {
        let level = PuzzleLevel(
            id: "test-level",
            imageName: "missing-image.jpg",
            maxColumns: 4,
            maxRows: 4,
            caption: "Test level",
            hotspot: nil
        )
        let story = Story(
            id: "test-story",
            title: "Test story",
            subtitle: "Test subtitle",
            coverImage: "missing-cover.jpg",
            pages: [level]
        )
        let imageStore = StoryImageStore(repository: StoryRepository())
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let progressStore = ProgressStore(defaults: defaults, storageKey: "test-progress")

        let defaultViewModel = PuzzleViewModel(
            story: story,
            level: level,
            imageStore: imageStore,
            progressStore: progressStore,
            hapticsEnabled: { false }
        )
        let injectedViewModel = PuzzleViewModel(
            story: story,
            level: level,
            imageStore: imageStore,
            progressStore: progressStore,
            hapticsService: HapticsService(),
            hapticsEnabled: { false }
        )

        #expect(defaultViewModel.slots.isEmpty)
        #expect(injectedViewModel.slots.isEmpty)
    }

}